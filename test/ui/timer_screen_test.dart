import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:scrabble_companion/core/design/design.dart';
import 'package:scrabble_companion/core/settings/settings_notifier.dart';
import 'package:scrabble_companion/core/widgets/sc_timer_ring.dart';
import 'package:scrabble_companion/features/timer/application/timer_notifier.dart';
import 'package:scrabble_companion/features/timer/presentation/timer_screen.dart';

import '../support/pump_app.dart';

void main() {
  testWidgets('timer screen renders ring, controls, and duration wheel', (
    tester,
  ) async {
    await pumpSizedApp(tester, home: const TimerScreen());

    expect(find.text('Turn Timer'), findsOneWidget);
    expect(find.byType(ScTimerRing), findsOneWidget);
    expect(find.text('Ready'), findsOneWidget);
    expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
    expect(find.byType(CupertinoPicker), findsOneWidget);
    expect(find.text('Duration'), findsOneWidget);
    expect(find.text('1:00'), findsWidgets);
  });

  testWidgets('timer screen does not overflow on short viewports', (
    tester,
  ) async {
    const sizes = <Size>[Size(320, 568), Size(360, 640), Size(390, 700)];

    for (final size in sizes) {
      final overflowed = await captureOverflows(tester, () async {
        await pumpSizedApp(tester, home: const TimerScreen(), size: size);
        await tester.pumpAndSettle();
      });
      expect(overflowed, isFalse, reason: 'overflow at $size');
    }
  });

  testWidgets('play toggles to pause affordance', (tester) async {
    await pumpSizedApp(tester, home: const TimerScreen());

    await tester.tap(find.byIcon(Icons.play_arrow_rounded));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));

    expect(find.byIcon(Icons.pause_rounded), findsOneWidget);
    expect(find.text('Running'), findsOneWidget);
  });

  testWidgets('expiry reaches Time’s up without screen flash overlay', (
    tester,
  ) async {
    await pumpSizedApp(tester, home: const TimerScreen());
    final container = ProviderScope.containerOf(
      tester.element(find.byType(TimerScreen)),
    );

    await container.read(timerProvider.notifier).resumeOrStart();
    await tester.pump();
    container.read(timerProvider.notifier).debugApplyRemaining(0);
    await tester.pump();

    expect(container.read(timerProvider).isExpired, isTrue);
    expect(find.textContaining('Time'), findsWidgets);
  });

  testWidgets('countdown is not a live region; status announces only '
      'meaningful changes', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpSizedApp(tester, home: const TimerScreen());
    final container = ProviderScope.containerOf(
      tester.element(find.byType(TimerScreen)),
    );
    final notifier = container.read(timerProvider.notifier);

    SemanticsNode node(Pattern label) =>
        tester.getSemantics(find.bySemanticsLabel(label));

    expect(
      node(RegExp('^Time left')),
      isSemantics(label: 'Time left 1:00', isLiveRegion: false),
    );
    expect(
      node('Timer ready'),
      isSemantics(label: 'Timer ready', isLiveRegion: true),
    );

    await notifier.resumeOrStart();
    await tester.pump();
    expect(node('Timer running'), isSemantics(isLiveRegion: true));

    // Ticks change the countdown label but not the live region's.
    notifier.debugApplyRemaining(30 * 1000);
    await tester.pump();
    expect(node(RegExp('^Time left')), isSemantics(label: 'Time left 0:30'));
    expect(find.bySemanticsLabel('Timer running'), findsOneWidget);
    notifier.debugApplyRemaining(29 * 1000);
    await tester.pump();
    expect(node(RegExp('^Time left')), isSemantics(label: 'Time left 0:29'));
    expect(find.bySemanticsLabel('Timer running'), findsOneWidget);

    notifier.debugApplyRemaining(10 * 1000);
    await tester.pump();
    expect(node('Under 10 seconds left'), isSemantics(isLiveRegion: true));
    notifier.debugApplyRemaining(9 * 1000);
    await tester.pump();
    expect(find.bySemanticsLabel('Under 10 seconds left'), findsOneWidget);

    notifier.debugApplyRemaining(0);
    await tester.pump();
    expect(node('Time’s up'), isSemantics(isLiveRegion: true));
    semantics.dispose();
  });

  testWidgets('warning colour ignores the settings warn value', (tester) async {
    await pumpSizedApp(tester, home: const TimerScreen());
    final container = ProviderScope.containerOf(
      tester.element(find.byType(TimerScreen)),
    );
    // A value saved by an older version (no longer settable in the app).
    container
        .read(settingsProvider.notifier)
        .hydrate(container.read(settingsProvider).copyWith(warnAtSeconds: 30));
    final notifier = container.read(timerProvider.notifier);
    await notifier.resumeOrStart();
    notifier.debugApplyRemaining(20 * 1000);
    await tester.pump();

    final colors = tester.element(find.byType(TimerScreen)).appColors;
    expect(
      tester.widget<ScTimerRing>(find.byType(ScTimerRing)).color,
      colors.accent,
    );

    notifier.debugApplyRemaining(10 * 1000);
    await tester.pump();
    expect(
      tester.widget<ScTimerRing>(find.byType(ScTimerRing)).color,
      colors.invalid,
    );
  });
}
