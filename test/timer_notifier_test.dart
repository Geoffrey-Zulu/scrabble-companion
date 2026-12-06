import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import 'package:scrabble_companion/core/services/haptics_service.dart';
import 'package:scrabble_companion/core/services/sound_service.dart';
import 'package:scrabble_companion/core/services/timer_wake_lock.dart';
import 'package:scrabble_companion/core/settings/settings_notifier.dart';
import 'package:scrabble_companion/features/timer/application/timer_notifier.dart';

/// Stopwatch whose elapsed time the test sets by hand.
class FakeStopwatch implements Stopwatch {
  int elapsedMs = 0;
  var _running = false;

  @override
  int get elapsedMilliseconds => elapsedMs;

  @override
  bool get isRunning => _running;

  @override
  void start() => _running = true;

  @override
  void stop() => _running = false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  // TimerNotifier listens to the app lifecycle, which needs a binding.
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  ProviderContainer makeContainer({
    SoundService? sound,
    List<Override> overrides = const [],
  }) {
    final container = ProviderContainer(
      overrides: [
        hapticsServiceProvider.overrideWithValue(
          HapticsService(isEnabled: () => false),
        ),
        soundServiceProvider.overrideWithValue(sound ?? SilentSoundService()),
        settingsProvider.overrideWith(SettingsNotifier.new),
        ...overrides,
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  late FakeStopwatch stopwatch;

  /// Each start/resume gets a fresh [FakeStopwatch], exposed as [stopwatch].
  List<Override> fakeClock() => [
    timerStopwatchProvider.overrideWithValue(() => stopwatch = FakeStopwatch()),
  ];

  /// Steps through the lifecycle states Flutter reports one at a time.
  void moveLifecycle(List<AppLifecycleState> states) {
    for (final state in states) {
      binding.handleAppLifecycleStateChanged(state);
    }
  }

  test('setDuration resets remaining and phase', () {
    final container = makeContainer();
    container.read(timerProvider.notifier).setDuration(120);
    final state = container.read(timerProvider);
    expect(state.durationSeconds, 120);
    expect(state.remainingSeconds, 120);
    expect(state.phase, TimerPhase.idle);
  });

  test('setDuration snaps to nearest preset', () {
    final container = makeContainer();
    container.read(timerProvider.notifier).setDuration(50);
    expect(container.read(timerProvider).durationSeconds, 60);

    container.read(timerProvider.notifier).setDuration(100);
    expect(container.read(timerProvider).durationSeconds, 90);
  });

  test('setDuration keeps whose turn it is', () {
    final container = makeContainer();
    container.read(timerProvider.notifier)
      ..selectPlayer(2)
      ..setDuration(90);
    final state = container.read(timerProvider);
    expect(state.playerIndex, 2);
    expect(state.durationSeconds, 90);
  });

  test('setDuration while paused restarts the same player at the new '
      'length and stops the paused chime', () async {
    final sound = RecordingSoundService();
    final container = makeContainer(sound: sound, overrides: fakeClock());
    final notifier = container.read(timerProvider.notifier)..selectPlayer(1);
    sound.events.clear();

    await notifier.resumeOrStart();
    stopwatch.elapsedMs = 52 * 1000;
    notifier.debugApplyRemaining(8 * 1000);
    await notifier.pause();
    expect(sound.events, ['warning', 'pause']);

    notifier.setDuration(120);
    final state = container.read(timerProvider);
    expect(state.phase, TimerPhase.idle);
    expect(state.playerIndex, 1);
    expect(state.durationSeconds, 120);
    expect(state.remainingSeconds, 120);
    expect(state.warned, isFalse);
    expect(sound.events.last, 'stop');
  });

  test('re-picking the current duration keeps a paused turn', () async {
    final container = makeContainer(overrides: fakeClock());
    final notifier = container.read(timerProvider.notifier);

    await notifier.resumeOrStart();
    stopwatch.elapsedMs = 18 * 1000;
    await notifier.pause();

    notifier.setDuration(60);
    final state = container.read(timerProvider);
    expect(state.isPaused, isTrue);
    expect(state.remainingSeconds, 42);
  });

  test('toggle starts then pauses', () async {
    final container = makeContainer();
    final notifier = container.read(timerProvider.notifier);

    await notifier.toggle();
    expect(container.read(timerProvider).isRunning, isTrue);

    await notifier.toggle();
    expect(container.read(timerProvider).isPaused, isTrue);
    expect(
      container.read(timerProvider).remainingSeconds,
      lessThanOrEqualTo(60),
    );
  });

  test('reset restores full duration', () async {
    final container = makeContainer();
    final notifier = container.read(timerProvider.notifier);

    await notifier.resumeOrStart();
    await Future<void>.delayed(const Duration(milliseconds: 120));
    await notifier.reset();

    final state = container.read(timerProvider);
    expect(state.phase, TimerPhase.idle);
    expect(state.remainingSeconds, 60);
  });

  test('warning detection uses hard-coded 10s threshold', () {
    expect(TimerNotifier.warnAtSeconds, 10);
    const state = TurnTimerState(
      remainingMs: 10 * 1000,
      phase: TimerPhase.running,
    );
    expect(state.isInWarning, isTrue);
    expect(
      const TurnTimerState(
        remainingMs: 11 * 1000,
        phase: TimerPhase.running,
      ).isInWarning,
      isFalse,
    );
  });

  test('warning ignores the settings warn value', () async {
    final sound = RecordingSoundService();
    final container = makeContainer(sound: sound);
    // A value saved by an older version (no longer settable in the app).
    container
        .read(settingsProvider.notifier)
        .hydrate(container.read(settingsProvider).copyWith(warnAtSeconds: 30));
    final notifier = container.read(timerProvider.notifier);

    await notifier.resumeOrStart();
    notifier.debugApplyRemaining(25 * 1000);
    expect(sound.events, isEmpty);
    expect(container.read(timerProvider).isInWarning, isFalse);

    notifier.debugApplyRemaining(10 * 1000);
    expect(sound.events, ['warning']);
  });

  test('formatted remaining uses mm:ss', () {
    const state = TurnTimerState(remainingMs: 65 * 1000);
    expect(state.formattedRemaining, '1:05');
  });

  test('plays warning once at 10s, expiry on zero', () async {
    final sound = RecordingSoundService();
    final container = makeContainer(sound: sound);

    final notifier = container.read(timerProvider.notifier);
    await notifier.resumeOrStart();

    notifier.debugApplyRemaining(20 * 1000);
    expect(sound.events, isEmpty);

    notifier.debugApplyRemaining(10 * 1000);
    expect(sound.events, ['warning']);
    expect(container.read(timerProvider).warned, isTrue);

    notifier
      ..debugApplyRemaining(5 * 1000)
      ..debugApplyRemaining(0);
    expect(sound.events, ['warning', 'stop']);
    expect(container.read(timerProvider).isExpired, isTrue);
  });

  test('pause pauses warning sound; resume continues it', () async {
    final sound = RecordingSoundService();
    final container = makeContainer(sound: sound);

    final notifier = container.read(timerProvider.notifier);
    await notifier.resumeOrStart();
    notifier.debugApplyRemaining(10 * 1000);
    expect(sound.events, ['warning']);

    await notifier.pause();
    expect(sound.events, ['warning', 'pause']);
    expect(container.read(timerProvider).isPaused, isTrue);

    // Re-assert warn window after pause sync (stopwatch would otherwise drift).
    notifier.debugApplyRemaining(10 * 1000);
    await notifier.resumeOrStart();
    expect(sound.events, ['warning', 'pause', 'resume']);
    expect(container.read(timerProvider).isRunning, isTrue);
  });

  test('reset stops warning sound', () async {
    final sound = RecordingSoundService();
    final container = makeContainer(sound: sound);

    final notifier = container.read(timerProvider.notifier);
    await notifier.resumeOrStart();
    notifier.debugApplyRemaining(10 * 1000);
    expect(sound.events, ['warning']);

    await notifier.reset();
    expect(sound.events, ['warning', 'stop']);
    expect(container.read(timerProvider).remainingSeconds, 60);
  });

  group('pause samples through the tick path', () {
    test('pausing after the clock hit zero expires instead of '
        'pausing at 0:00', () async {
      final sound = RecordingSoundService();
      final container = makeContainer(sound: sound, overrides: fakeClock());
      final notifier = container.read(timerProvider.notifier);

      await notifier.resumeOrStart();
      // The clock ran out after the last 50 ms tick.
      stopwatch.elapsedMs = 60 * 1000 + 20;
      await notifier.pause();

      final state = container.read(timerProvider);
      expect(state.isExpired, isTrue);
      expect(state.remainingMs, 0);
      expect(sound.events, ['stop']);
    });

    test('pausing just inside the warning window holds the chime for '
        'resume', () async {
      final sound = RecordingSoundService();
      final container = makeContainer(sound: sound, overrides: fakeClock());
      final notifier = container.read(timerProvider.notifier);

      await notifier.resumeOrStart();
      stopwatch.elapsedMs = 50 * 1000 + 500;
      await notifier.pause();

      var state = container.read(timerProvider);
      expect(state.isPaused, isTrue);
      expect(state.remainingMs, 9500);
      expect(state.warned, isFalse);
      expect(sound.events, ['pause']);

      await notifier.resumeOrStart();
      // First running tick after resume fires the held warning.
      notifier.debugApplyRemaining(9400);
      state = container.read(timerProvider);
      expect(state.warned, isTrue);
      expect(sound.events, ['pause', 'warning']);
    });

    test('pause stores the stopwatch sample', () async {
      final container = makeContainer(overrides: fakeClock());
      final notifier = container.read(timerProvider.notifier);

      await notifier.resumeOrStart();
      stopwatch.elapsedMs = 18 * 1000;
      await notifier.pause();
      expect(container.read(timerProvider).remainingMs, 42 * 1000);

      await notifier.resumeOrStart();
      stopwatch.elapsedMs = 2 * 1000;
      await notifier.pause();
      expect(container.read(timerProvider).remainingMs, 40 * 1000);
    });
  });

  group('background pause', () {
    setUp(() => moveLifecycle([AppLifecycleState.resumed]));
    tearDown(
      () => moveLifecycle([
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]),
    );

    test('hiding the app pauses a running timer with no screen '
        'mounted', () async {
      final container = makeContainer();
      final notifier = container.read(timerProvider.notifier);
      await notifier.resumeOrStart();

      moveLifecycle([AppLifecycleState.inactive, AppLifecycleState.hidden]);
      await pumpEventQueue();
      expect(container.read(timerProvider).isPaused, isTrue);

      // The follow-up `paused` event leaves it paused.
      moveLifecycle([AppLifecycleState.paused]);
      await pumpEventQueue();
      expect(container.read(timerProvider).isPaused, isTrue);
      moveLifecycle([AppLifecycleState.hidden]);
    });

    test('inactive alone (e.g. notification shade) keeps it running', () async {
      final container = makeContainer();
      final notifier = container.read(timerProvider.notifier);
      await notifier.resumeOrStart();

      moveLifecycle([AppLifecycleState.inactive]);
      await pumpEventQueue();
      expect(container.read(timerProvider).isRunning, isTrue);
      moveLifecycle([AppLifecycleState.hidden]);
    });

    test('backgrounding leaves an idle timer idle', () async {
      final container = makeContainer()..read(timerProvider);

      moveLifecycle([AppLifecycleState.inactive, AppLifecycleState.hidden]);
      await pumpEventQueue();
      expect(container.read(timerProvider).phase, TimerPhase.idle);
    });
  });

  test('keeps the screen on only while the clock runs', () async {
    final container = makeContainer();
    final notifier = container.read(timerProvider.notifier);
    expect(container.read(keepScreenOnProvider), isFalse);

    await notifier.resumeOrStart();
    expect(container.read(keepScreenOnProvider), isTrue);

    await notifier.pause();
    expect(container.read(keepScreenOnProvider), isFalse);

    await notifier.resumeOrStart();
    notifier.debugApplyRemaining(0);
    expect(container.read(keepScreenOnProvider), isFalse);
  });

  test('building the timer creates the sound service up front', () {
    var built = 0;
    final container = ProviderContainer(
      overrides: [
        hapticsServiceProvider.overrideWithValue(
          HapticsService(isEnabled: () => false),
        ),
        soundServiceProvider.overrideWith((ref) {
          built++;
          return SilentSoundService();
        }),
        settingsProvider.overrideWith(SettingsNotifier.new),
      ],
    );
    addTearDown(container.dispose);

    container.read(timerProvider);
    expect(built, 1);
  });

  test('spoken status changes on phase and warning, not every tick', () async {
    final container = makeContainer(overrides: fakeClock());
    final notifier = container.read(timerProvider.notifier);
    String spoken() => container.read(timerProvider).spokenStatus;

    expect(spoken(), 'Timer ready');
    await notifier.resumeOrStart();
    expect(spoken(), 'Timer running');
    notifier.debugApplyRemaining(30 * 1000);
    final at30 = spoken();
    notifier.debugApplyRemaining(29 * 1000);
    expect(spoken(), at30);

    notifier.debugApplyRemaining(10 * 1000);
    expect(spoken(), 'Under 10 seconds left');
    notifier.debugApplyRemaining(4 * 1000);
    expect(spoken(), 'Under 10 seconds left');

    stopwatch.elapsedMs = 56 * 1000;
    await notifier.pause();
    expect(spoken(), 'Timer paused');

    await notifier.resumeOrStart();
    notifier.debugApplyRemaining(0);
    expect(spoken(), 'Time’s up');
  });
}
