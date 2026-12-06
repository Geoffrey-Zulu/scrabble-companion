import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:scrabble_companion/data/local/app_database.dart';
import 'package:scrabble_companion/features/home/presentation/recent_games_list.dart';

import '../support/app_harness.dart';

// Button labels, one place to update if the copy changes.
const kStartNewGame = 'Start new game';
const kStartGame = 'Start game';
const kAddOnPlayerTile = 'Add';
const kAddScore = 'Add score';
const kEndGame = 'End game';
const kFinishWithoutChanges = 'Skip, end without rack changes';
const kFinishGame = 'End game';
const kDone = 'Done';

/// Opens the add-score sheet for [seat], keys in [digits], and saves.
Future<void> addScore(WidgetTester tester, int seat, String digits) async {
  await tester.tap(find.text(kAddOnPlayerTile).at(seat));
  await tester.pumpAndSettle();
  for (final digit in digits.split('')) {
    // The sheet's keypad is built after (on top of) the score screen.
    await tester.tap(find.text(digit).last);
    await tester.pump();
  }
  await tapText(tester, kAddScore);
}

void main() {
  late AppDatabase db;

  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  testWidgets(
    'new game → turns → end → winner → done → listed in recent games',
    (tester) async {
      await pumpRealApp(tester, db);
      expect(find.text('No games yet'), findsOneWidget);

      await tapText(tester, kStartNewGame);
      await tester.enterText(
        find.byKey(const ValueKey('player-field-0')),
        'Ada',
      );
      await tester.enterText(
        find.byKey(const ValueKey('player-field-1')),
        'Ben',
      );
      await tapText(tester, kStartGame);

      expect(find.text('Round 1'), findsOneWidget);

      await addScore(tester, 0, '24');
      await addScore(tester, 1, '13');
      await addScore(tester, 0, '8');

      expect(find.text('+24'), findsOneWidget);
      expect(find.text('+13'), findsOneWidget);
      expect(find.text('32'), findsOneWidget, reason: "Ada's total");

      await tapText(tester, kEndGame);
      await tapText(tester, kFinishWithoutChanges);

      expect(find.text('WINNER'), findsOneWidget);
      expect(find.text('Ada'), findsOneWidget);
      expect(find.text('32 points'), findsOneWidget);

      await tapText(tester, kDone);

      final recent = find.byType(RecentGamesList);
      expect(recent, findsOneWidget);
      expect(
        find.descendant(of: recent, matching: find.text('Ada')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: recent, matching: find.text('32')),
        findsOneWidget,
      );
      expect(find.text('No active game'), findsOneWidget);

      final games = await db.select(db.games).get();
      expect(games.single.finished, isTrue);
    },
  );

  testWidgets(
    'a tied game shows as a tie on the winner screen and in recents',
    (tester) async {
      await pumpRealApp(tester, db);

      await tapText(tester, kStartNewGame);
      await tester.enterText(
        find.byKey(const ValueKey('player-field-0')),
        'Ada',
      );
      await tester.enterText(
        find.byKey(const ValueKey('player-field-1')),
        'Ben',
      );
      await tapText(tester, kStartGame);

      await addScore(tester, 0, '15');
      await addScore(tester, 1, '15');

      await tapText(tester, kEndGame);
      await tapText(tester, kFinishGame);

      expect(find.text('IT’S A TIE'), findsOneWidget);
      expect(find.text('Ada & Ben'), findsOneWidget);

      await tapText(tester, kDone);

      final recent = find.byType(RecentGamesList);
      expect(
        find.descendant(of: recent, matching: find.text('Ada & Ben')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: recent, matching: find.textContaining('Tie · ')),
        findsOneWidget,
      );
    },
  );
}
