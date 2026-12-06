import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:scrabble_companion/features/score_keeper/domain/game_models.dart';
import 'package:scrabble_companion/features/score_keeper/domain/tiles.dart';
import 'package:scrabble_companion/features/score_keeper/presentation/end_game_sheet.dart';

import '../support/pump_app.dart';

void main() {
  const players = [
    GamePlayer(seatIndex: 0, name: 'Ada', score: 120),
    GamePlayer(seatIndex: 1, name: 'Ben', score: 98),
    GamePlayer(seatIndex: 2, name: 'Cy', score: 87),
  ];

  /// The "who went out" choice (the name also labels a rack row).
  Finder chip(String name) => find.widgetWithText(InkWell, name);

  late EndGameSettlement? result;
  late bool closed;

  Future<void> openSheet(WidgetTester tester, {Size? size}) async {
    result = null;
    closed = false;
    await pumpSizedApp(
      tester,
      size: size ?? const Size(390, 844),
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () async {
                result = await showEndGameSheet(context, players: players);
                closed = true;
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  testWidgets('player who went out collects the other racks', (tester) async {
    await openSheet(tester);
    expect(find.text('End game'), findsNWidgets(2)); // Title and button.

    await tester.tap(chip('Ada'));
    await tester.pump();

    // Ada's rack row is replaced by her bonus, leaving Ben and Cy.
    final racks = find.byType(TextField);
    expect(racks, findsNWidgets(2));
    await tester.enterText(racks.at(0), 'qe');
    await tester.enterText(racks.at(1), '?a');
    await tester.pump();

    expect(find.text('-11'), findsOneWidget);
    expect(find.text('-1'), findsOneWidget);
    expect(find.text('Ada went out'), findsOneWidget);
    expect(find.text('+12'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'End game'));
    await tester.pumpAndSettle();

    expect(closed, isTrue);
    expect(result?.wentOutSeat, 0);
    expect(result?.racks, {1: 'QE', 2: '?A'});
    expect(result?.adjustments, {1: -11, 2: -1, 0: 12});
  });

  testWidgets('nobody went out: everyone with tiles subtracts', (tester) async {
    await openSheet(tester);

    final racks = find.byType(TextField);
    expect(racks, findsNWidgets(3), reason: '"No one" is the default');
    await tester.enterText(racks.at(2), 'Z');
    await tester.pump();

    await tester.tap(find.widgetWithText(FilledButton, 'End game'));
    await tester.pumpAndSettle();
    expect(result?.adjustments, {2: -10});
  });

  testWidgets('skip finishes with no changes', (tester) async {
    await openSheet(tester);
    await tester.enterText(find.byType(TextField).first, 'QQ');
    await tester.pump();

    await tester.tap(find.text('Skip, end without rack changes'));
    await tester.pumpAndSettle();
    expect(closed, isTrue);
    expect(result, isNotNull);
    expect(result!.adjustments, isEmpty);
  });

  testWidgets('taps on labels and whitespace keep the typed racks', (
    tester,
  ) async {
    await openSheet(tester);
    await tester.enterText(find.byType(TextField).first, 'QZ');
    await tester.pump();

    await tester.tap(find.text('TILES LEFT ON RACKS'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Type the letters, ? for a blank.'));
    await tester.pumpAndSettle();
    final title = tester.getRect(find.text('End game').first);
    await tester.tapAt(Offset(title.right + 40, title.center.dy));
    await tester.pumpAndSettle();

    expect(closed, isFalse);
    expect(find.text('QZ'), findsOneWidget);
    expect(find.text('-20'), findsOneWidget);
  });

  testWidgets('dismissing the sheet cancels ending the game', (tester) async {
    await openSheet(tester);
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(closed, isTrue);
    expect(result, isNull);
  });

  testWidgets('six players fit a short screen without overflow', (
    tester,
  ) async {
    final overflowed = await captureOverflows(tester, () async {
      result = null;
      await pumpSizedApp(
        tester,
        size: const Size(360, 640),
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () => showEndGameSheet(
                  context,
                  players: [
                    for (var i = 0; i < 6; i++)
                      GamePlayer(seatIndex: i, name: 'Player ${i + 1}'),
                  ],
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
    });
    expect(overflowed, isFalse);
    expect(find.text('Skip, end without rack changes'), findsOneWidget);
  });
}
