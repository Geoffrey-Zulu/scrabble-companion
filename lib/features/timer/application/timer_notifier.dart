import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/haptics_service.dart';
import '../../../core/services/sound_service.dart';
import '../../../core/services/timer_wake_lock.dart';

enum TimerPhase { idle, running, paused, expired }

class TurnTimerState {
  const TurnTimerState({
    this.durationSeconds = 60,
    this.remainingMs = 60 * 1000,
    this.phase = TimerPhase.idle,
    this.playerIndex = 0,
    this.warned = false,
  });

  final int durationSeconds;
  final int remainingMs;
  final TimerPhase phase;
  final int playerIndex;
  final bool warned;

  bool get isRunning => phase == TimerPhase.running;
  bool get isPaused => phase == TimerPhase.paused;
  bool get isExpired => phase == TimerPhase.expired;
  bool get hasStarted => phase != TimerPhase.idle;

  double get progress {
    if (durationSeconds <= 0) {
      return 0;
    }
    return (remainingMs / (durationSeconds * 1000)).clamp(0, 1);
  }

  int get remainingSeconds => math.max(0, (remainingMs / 1000).ceil());

  /// True inside the final [TimerNotifier.warnAtSeconds] of a started turn.
  bool get isInWarning {
    return hasStarted &&
        remainingSeconds > 0 &&
        remainingSeconds <= TimerNotifier.warnAtSeconds;
  }

  String get formattedRemaining {
    final total = remainingSeconds;
    final m = total ~/ 60;
    final s = total % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  String get statusLabel => switch (phase) {
    TimerPhase.idle => 'Ready',
    TimerPhase.running => 'Running',
    TimerPhase.paused => 'Paused',
    TimerPhase.expired => 'Time’s up',
  };

  /// Screen-reader status for a live region. It changes only when the phase
  /// changes or a running clock enters the warning window, never per tick.
  String get spokenStatus => switch (phase) {
    TimerPhase.idle => 'Timer ready',
    TimerPhase.running =>
      isInWarning
          ? 'Under ${TimerNotifier.warnAtSeconds} seconds left'
          : 'Timer running',
    TimerPhase.paused => 'Timer paused',
    TimerPhase.expired => 'Time’s up',
  };

  TurnTimerState copyWith({
    int? durationSeconds,
    int? remainingMs,
    TimerPhase? phase,
    int? playerIndex,
    bool? warned,
  }) {
    return TurnTimerState(
      durationSeconds: durationSeconds ?? this.durationSeconds,
      remainingMs: remainingMs ?? this.remainingMs,
      phase: phase ?? this.phase,
      playerIndex: playerIndex ?? this.playerIndex,
      warned: warned ?? this.warned,
    );
  }
}

/// Makes the turn clock's stopwatches. Tests override it to control time.
final timerStopwatchProvider = Provider<Stopwatch Function()>(
  (ref) => Stopwatch.new,
);

/// Kept alive for the app's lifetime (not auto-dispose), so the background
/// pause below works whichever screen is showing.
final timerProvider = NotifierProvider<TimerNotifier, TurnTimerState>(
  TimerNotifier.new,
);

class TimerNotifier extends Notifier<TurnTimerState> {
  /// Preset turn lengths: 30s, 1m, 1m30s, 2m, 3m.
  static const durations = [30, 60, 90, 120, 180];

  /// Warning threshold. Product-fixed at 10 s ("Warning hard-coded at 10s");
  /// every timer surface uses this, never the settings value.
  static const int warnAtSeconds = 10;

  Timer? _ticker;
  Stopwatch? _stopwatch;
  int _baselineMs = 60 * 1000;

  @override
  TurnTimerState build() {
    // Fairness policy: freeze the clock when the app leaves the screen. Owned
    // here rather than by TimerScreen so it also works from the mini bar.
    final lifecycle = AppLifecycleListener(onStateChange: _onLifecycleChange);
    ref
      // Create the sound service now so the clip is loaded before the first
      // warning, and rebuilt straight away if the sound mode changes.
      ..listen(soundServiceProvider, (_, _) {})
      ..onDispose(() {
        lifecycle.dispose();
        _cancelTicker();
      });
    // Keep the screen awake while the clock runs.
    listenSelf((previous, next) {
      final wasRunning = previous?.isRunning ?? false;
      if (wasRunning == next.isRunning) {
        return;
      }
      final keepScreenOn = ref.read(keepScreenOnProvider.notifier);
      if (next.isRunning) {
        keepScreenOn.hold();
      } else {
        keepScreenOn.release();
      }
    });
    return const TurnTimerState();
  }

  void _onLifecycleChange(AppLifecycleState lifecycle) {
    if (lifecycle == AppLifecycleState.hidden ||
        lifecycle == AppLifecycleState.paused) {
      unawaited(pauseForBackground());
    }
  }

  /// Snaps to the nearest preset and starts the current player's turn over at
  /// that length (Ready). A paused turn is discarded rather than mixing two
  /// lengths. Whose turn it is never changes, and re-picking the current
  /// length does nothing, so it can't wipe a paused turn by accident.
  void setDuration(int seconds) {
    final nearest = durations.contains(seconds)
        ? seconds
        : durations.reduce(
            (a, b) => (a - seconds).abs() <= (b - seconds).abs() ? a : b,
          );
    if (nearest == state.durationSeconds) {
      return;
    }
    _cancelTicker();
    _stopwatch = null;
    unawaited(ref.read(soundServiceProvider).stop());
    state = TurnTimerState(
      durationSeconds: nearest,
      remainingMs: nearest * 1000,
      playerIndex: state.playerIndex,
    );
  }

  Future<void> toggle() async {
    if (state.isRunning) {
      await pause();
    } else {
      await resumeOrStart();
    }
  }

  Future<void> resumeOrStart() async {
    if (state.isRunning) {
      return;
    }
    if (state.isExpired) {
      await reset();
    }
    _baselineMs = state.remainingMs;
    _stopwatch = _newStopwatch()..start();
    state = state.copyWith(phase: TimerPhase.running);
    _startTicker();
    // Continue a mid-warn chime that was paused with the clock.
    if (state.warned && state.isInWarning) {
      unawaited(ref.read(soundServiceProvider).resumePlayback());
    }
    await ref.read(hapticsServiceProvider).medium();
  }

  Future<void> pause() async {
    if (!state.isRunning) {
      return;
    }
    final remaining = _sampleRemainingMs();
    _cancelTicker();
    _stopwatch?.stop();
    // Same path as a tick, so a clock that already hit zero expires instead
    // of showing "0:00 Paused". A warning crossed in this last sample waits
    // for resume, so the chime never starts on a paused clock.
    _applyRemaining(remaining, warnCues: false);
    if (!state.isRunning) {
      return;
    }
    // Set synchronously so a second lifecycle event (hidden, then paused)
    // sees the clock already paused.
    state = state.copyWith(phase: TimerPhase.paused);
    await ref.read(soundServiceProvider).pausePlayback();
    await ref.read(hapticsServiceProvider).light();
  }

  /// Fairness policy: freeze the clock when the app backgrounds.
  Future<void> pauseForBackground() async {
    if (!state.isRunning) {
      return;
    }
    await pause();
  }

  Future<void> reset() async {
    _cancelTicker();
    _stopwatch = null;
    await ref.read(soundServiceProvider).stop();
    state = TurnTimerState(
      durationSeconds: state.durationSeconds,
      remainingMs: state.durationSeconds * 1000,
      playerIndex: state.playerIndex,
    );
    await ref.read(hapticsServiceProvider).light();
  }

  Future<void> switchPlayer({int? playerCount}) async {
    final count = math.max(1, playerCount ?? 1);
    final next = (state.playerIndex + 1) % count;
    final wasRunning = state.isRunning;

    _cancelTicker();
    _stopwatch = null;
    unawaited(ref.read(soundServiceProvider).stop());

    state = TurnTimerState(
      durationSeconds: state.durationSeconds,
      remainingMs: state.durationSeconds * 1000,
      playerIndex: next,
      phase: wasRunning ? TimerPhase.running : TimerPhase.idle,
    );

    if (wasRunning) {
      _baselineMs = state.remainingMs;
      _stopwatch = _newStopwatch()..start();
      _startTicker();
    }

    await ref.read(hapticsServiceProvider).selection();
  }

  void selectPlayer(int index) {
    _cancelTicker();
    _stopwatch = null;
    unawaited(ref.read(soundServiceProvider).stop());
    state = TurnTimerState(
      durationSeconds: state.durationSeconds,
      remainingMs: state.durationSeconds * 1000,
      playerIndex: index,
    );
  }

  void _startTicker() {
    _cancelTicker();
    _ticker = Timer.periodic(const Duration(milliseconds: 50), (_) {
      _onTick();
    });
  }

  void _onTick() {
    if (!state.isRunning || _stopwatch == null) {
      return;
    }
    _applyRemaining(_sampleRemainingMs());
  }

  /// Applies a remaining-ms sample. Exposed for tests so we can assert warn /
  /// expiry side effects without waiting on a real wall clock.
  @visibleForTesting
  void debugApplyRemaining(int remainingMs) => _applyRemaining(remainingMs);

  /// Single place that moves the clock: updates remaining time, fires the
  /// warning once on entering the window, and expires at zero.
  ///
  /// With [warnCues] false (pausing) the warning is left for the next running
  /// tick: no chime or haptics, and [TurnTimerState.warned] stays unset.
  void _applyRemaining(int remaining, {bool warnCues = true}) {
    if (remaining <= 0) {
      _expire();
      return;
    }

    final previousSeconds = state.remainingSeconds;
    final next = state.copyWith(remainingMs: remaining);

    // Fire once when crossing into the warn window - never loop the clip.
    // Asset is longer than [warnAtSeconds]; we stop on reset instead of trimming.
    final enteredWarn =
        warnCues && !state.warned && next.remainingSeconds <= warnAtSeconds;
    state = next.copyWith(warned: state.warned || enteredWarn);

    if (!warnCues) {
      return;
    }
    if (enteredWarn) {
      unawaited(ref.read(soundServiceProvider).playWarning());
      unawaited(ref.read(hapticsServiceProvider).medium());
    } else if (state.isInWarning && next.remainingSeconds != previousSeconds) {
      unawaited(ref.read(hapticsServiceProvider).selection());
    }
  }

  void _expire() {
    _cancelTicker();
    _stopwatch?.stop();
    state = state.copyWith(
      remainingMs: 0,
      phase: TimerPhase.expired,
      warned: true,
    );
    // Warning already started at 10s — do not restart the clip at zero.
    // Stop playback and pulse haptics only.
    unawaited(ref.read(soundServiceProvider).stop());
    unawaited(ref.read(hapticsServiceProvider).expiryPulse());
  }

  Stopwatch _newStopwatch() => ref.read(timerStopwatchProvider)();

  int _sampleRemainingMs() {
    final stopwatch = _stopwatch;
    if (stopwatch == null) {
      return state.remainingMs;
    }
    return math.max(0, _baselineMs - stopwatch.elapsedMilliseconds);
  }

  void _cancelTicker() {
    _ticker?.cancel();
    _ticker = null;
  }
}
