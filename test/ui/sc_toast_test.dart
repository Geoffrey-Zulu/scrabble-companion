import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:scrabble_companion/core/design/design.dart';
import 'package:scrabble_companion/core/widgets/sc_toast.dart';
import 'package:scrabble_companion/core/widgets/toast_controller.dart';

void main() {
  Future<ToastNotifier> pumpHost(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const Scaffold(
            body: Stack(children: [SizedBox.expand(), ScToastHost()]),
          ),
        ),
      ),
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(ScToastHost)),
    );
    return container.read(toastProvider.notifier);
  }

  testWidgets('a plain toast is announced and hides itself', (tester) async {
    final toasts = await pumpHost(tester);

    toasts.show('Settings reset');
    await tester.pump();

    expect(find.text('Settings reset'), findsOneWidget);
    expect(
      tester.takeAnnouncements().map((a) => a.message),
      contains('Settings reset'),
    );

    await tester.pump(AppMotion.toast);
    await tester.pumpAndSettle();
    expect(find.text('Settings reset'), findsNothing);
  });

  testWidgets('Undo runs the action and skips onExpired', (tester) async {
    final toasts = await pumpHost(tester);
    var undone = 0;
    var expired = 0;

    toasts.show(
      'Game deleted',
      action: ToastAction(label: 'Undo', onPressed: () => undone++),
      onExpired: () => expired++,
    );
    await tester.pump();
    expect(
      tester.takeAnnouncements().map((a) => a.message),
      contains('Game deleted. Undo available'),
    );

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();

    expect(undone, 1);
    expect(find.text('Game deleted'), findsNothing);
    await tester.pump(const Duration(seconds: 5));
    expect(expired, 0);
  });

  testWidgets('an action toast stays about four seconds, then expires', (
    tester,
  ) async {
    final toasts = await pumpHost(tester);
    var expired = 0;

    toasts.show(
      'Game deleted',
      action: ToastAction(label: 'Undo', onPressed: () {}),
      onExpired: () => expired++,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 3900));
    expect(find.text('Undo'), findsOneWidget);
    expect(expired, 0);

    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(find.text('Undo'), findsNothing);
    expect(expired, 1);
  });

  testWidgets('a replaced toast counts as expired', (tester) async {
    final toasts = await pumpHost(tester);
    final expired = <String>[];

    toasts.show(
      'Game deleted',
      action: ToastAction(label: 'Undo', onPressed: () {}),
      onExpired: () => expired.add('first'),
    );
    await tester.pump();
    toasts.show('Settings reset');
    await tester.pump();

    expect(expired, ['first']);
    await tester.pumpAndSettle();
    expect(find.text('Settings reset'), findsOneWidget);
    expect(find.text('Undo'), findsNothing);
    await tester.pump(AppMotion.toast);
    await tester.pumpAndSettle();
  });
}
