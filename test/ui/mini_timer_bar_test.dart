import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:scrabble_companion/core/design/design.dart';
import 'package:scrabble_companion/features/timer/application/timer_notifier.dart';
import 'package:scrabble_companion/features/timer/presentation/mini_timer_bar.dart';
import 'package:scrabble_companion/features/timer/presentation/timer_screen.dart';

import '../support/pump_app.dart';

void main() {
  testWidgets('forceVisible shows idle controls on score-style screens', (
    tester,
  ) async {
    await pumpSizedApp(
      tester,
      home: const Scaffold(
        body: Column(
          children: [
            MiniTimerBar(forceVisible: true, showOpenLink: false),
            Expanded(child: SizedBox()),
          ],
        ),
      ),
    );

    expect(find.text('1:00'), findsOneWidget);
    expect(find.text('Ready'), findsOneWidget);
    expect(find.byTooltip('Play'), findsOneWidget);
    expect(find.byTooltip('Reset'), findsOneWidget);
  });

  testWidgets('hidden when idle unless forceVisible', (tester) async {
    await pumpSizedApp(tester, home: const Scaffold(body: MiniTimerBar()));
    expect(find.byType(MiniTimerBar), findsOneWidget);
    expect(find.text('1:00'), findsNothing);
  });

  testWidgets('play then pause updates status label', (tester) async {
    await pumpSizedApp(
      tester,
      home: const Scaffold(
        body: MiniTimerBar(forceVisible: true, showOpenLink: false),
      ),
    );

    await tester.tap(find.byTooltip('Play'));
    await tester.pump();
    expect(find.text('Running'), findsOneWidget);

    await tester.tap(find.byTooltip('Pause'));
    await tester.pump();
    expect(find.text('Paused'), findsOneWidget);
  });

  testWidgets('open link navigates to timer route when enabled', (
    tester,
  ) async {
    final router = GoRouter(
      initialLocation: '/home',
      routes: [
        GoRoute(
          path: '/home',
          builder: (context, state) =>
              const Scaffold(body: MiniTimerBar(forceVisible: true)),
        ),
        GoRoute(
          path: '/timer',
          builder: (context, state) => const Scaffold(body: Text('Full timer')),
        ),
      ],
    );

    await tester.pumpWidget(ProviderScopeApp(router: router));
    await tester.pump();

    await tester.tap(find.text('1:00'));
    await tester.pumpAndSettle();
    expect(find.text('Full timer'), findsOneWidget);
  });

  testWidgets('pause and reset are separate 44 px targets with a gap', (
    tester,
  ) async {
    await pumpSizedApp(
      tester,
      size: const Size(360, 640),
      home: const Scaffold(
        body: MiniTimerBar(forceVisible: true, showOpenLink: false),
      ),
    );
    await tester.tap(find.byTooltip('Play'));
    await tester.pump();

    final pause = tester.getRect(find.byTooltip('Pause'));
    final reset = tester.getRect(find.byTooltip('Reset'));
    for (final rect in [pause, reset]) {
      expect(rect.width, greaterThanOrEqualTo(44));
      expect(rect.height, greaterThanOrEqualTo(44));
    }
    expect(reset.left - pause.right, greaterThanOrEqualTo(8));
  });

  testWidgets('mini bar fits 360 px wide without overflow', (tester) async {
    for (final textScale in [1.0, 1.3]) {
      final overflowed = await captureOverflows(tester, () async {
        await pumpSizedApp(
          tester,
          size: const Size(360, 640),
          textScale: textScale,
          home: const Scaffold(
            body: MiniTimerBar(forceVisible: true, showOpenLink: false),
          ),
        );
        final container = ProviderScope.containerOf(
          tester.element(find.byType(MiniTimerBar)),
        );
        // Longest status label.
        await container.read(timerProvider.notifier).resumeOrStart();
        container.read(timerProvider.notifier).debugApplyRemaining(0);
        await tester.pump();
      });
      expect(overflowed, isFalse, reason: 'overflow at text scale $textScale');
    }
  });

  testWidgets('backgrounding pauses the timer with no TimerScreen mounted', (
    tester,
  ) async {
    void moveLifecycle(List<AppLifecycleState> states) {
      for (final state in states) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
    }

    /// Returns to the foreground one step at a time from wherever we are.
    void returnToForeground() {
      const order = [
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ];
      final current = tester.binding.lifecycleState;
      final start = current == null ? order.length - 1 : order.indexOf(current);
      moveLifecycle(order.sublist(start < 0 ? order.length - 1 : start + 1));
    }

    moveLifecycle([AppLifecycleState.resumed]);
    addTearDown(returnToForeground);

    await pumpSizedApp(
      tester,
      home: const Scaffold(
        body: MiniTimerBar(forceVisible: true, showOpenLink: false),
      ),
    );
    expect(find.byType(TimerScreen), findsNothing);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(MiniTimerBar)),
    );

    await tester.tap(find.byTooltip('Play'));
    await tester.pump();
    expect(find.text('Running'), findsOneWidget);

    moveLifecycle([
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]);
    expect(container.read(timerProvider).isPaused, isTrue);

    // Frames only resume in the foreground; the bar then shows Paused.
    returnToForeground();
    await tester.pump();
    expect(find.text('Paused'), findsOneWidget);
  });
}

/// Minimal router host using the same service overrides as [pumpSizedApp].
class ProviderScopeApp extends StatelessWidget {
  const ProviderScopeApp({required this.router, super.key});

  final GoRouter router;

  @override
  Widget build(BuildContext context) {
    return ProviderScope(
      overrides: testServiceOverrides(),
      child: MaterialApp.router(theme: AppTheme.light(), routerConfig: router),
    );
  }
}
