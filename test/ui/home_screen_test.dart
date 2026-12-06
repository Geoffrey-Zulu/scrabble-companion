import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:scrabble_companion/data/local/app_database.dart';
import 'package:scrabble_companion/data/repositories/game_repository.dart';
import 'package:scrabble_companion/features/home/presentation/home_screen.dart';
import 'package:scrabble_companion/features/home/presentation/recent_games_list.dart';

import '../support/app_harness.dart';
import '../support/pump_app.dart';

// Labels, one place to update if the copy changes.
const kStartNewGame = 'Start new game';
const kStartGame = 'Start game';
const kDeleteGame = 'Delete game';

void main() {
  testWidgets('home shows brand, greeting, and feature cards', (tester) async {
    await pumpSizedApp(tester, home: const HomeScreen());

    expect(find.text('SCRABBLE COMPANION'), findsOneWidget);
    expect(find.textContaining('Good'), findsOneWidget);
    expect(find.text('Timer'), findsOneWidget);
    expect(find.text('Dictionary'), findsOneWidget);
    expect(find.text('Score Keeper'), findsOneWidget);
    expect(find.text('RECENT GAMES'), findsOneWidget);
    expect(find.text('No games yet'), findsOneWidget);
    expect(find.text('Maya'), findsNothing);
  });

  testWidgets('home does not overflow on short viewports', (tester) async {
    final overflowed = await captureOverflows(tester, () async {
      await pumpSizedApp(
        tester,
        home: const HomeScreen(),
        size: const Size(320, 568),
      );
      await tester.pumpAndSettle();
    });
    expect(overflowed, isFalse);
  });

  group('with a real database', () {
    late AppDatabase db;
    late GameRepository repo;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      repo = GameRepository(db);
    });
    tearDown(() => db.close());

    Future<String> seedInProgress({bool scored = true}) async {
      final game = await repo.createGame(['Ada', 'Ben']);
      if (scored) {
        await repo.addTurn(gameId: game.id, playerSeat: 0, points: 24);
      }
      return game.id;
    }

    Future<String> seedFinished() async {
      final game = await repo.createGame(['Ada', 'Ben']);
      await repo.addTurn(gameId: game.id, playerSeat: 0, points: 24);
      await repo.endGame(game.id);
      return game.id;
    }

    Finder inRecent(String text) => find.descendant(
      of: find.byType(RecentGamesList),
      matching: find.text(text),
    );

    group('Start new game with a game in progress', () {
      testWidgets('asks first, and Cancel changes nothing', (tester) async {
        final id = await seedInProgress();
        await pumpRealApp(tester, db);
        expect(find.text('In progress'), findsOneWidget);

        await tapText(tester, kStartNewGame);

        expect(find.text('Start a new game?'), findsOneWidget);
        expect(
          find.textContaining(
            'Your game with Ada and Ben is still in progress.',
          ),
          findsOneWidget,
        );
        expect(find.textContaining('saved to Recent games'), findsOneWidget);

        await tapText(tester, 'Cancel');

        expect(find.text('Start a new game?'), findsNothing);
        expect(find.text(kStartGame), findsNothing);
        expect((await repo.loadActive())!.id, id);
      });

      testWidgets('Resume game returns to the score sheet', (tester) async {
        await seedInProgress();
        await pumpRealApp(tester, db);

        await tapText(tester, kStartNewGame);
        await tapText(tester, 'Resume game');

        expect(find.text('Round 1'), findsOneWidget);
        expect(find.text('+24'), findsOneWidget);
      });

      testWidgets('Start new opens the sheet; the old game ends on start', (
        tester,
      ) async {
        final oldId = await seedInProgress();
        await pumpRealApp(tester, db);

        await tapText(tester, kStartNewGame);
        await tapText(tester, 'Start new');

        expect(find.text(kStartGame), findsOneWidget);
        expect(
          (await repo.loadActive())!.id,
          oldId,
          reason: 'nothing changes until the new game actually starts',
        );

        await tester.enterText(
          find.byKey(const ValueKey('player-field-0')),
          'Cy',
        );
        await tester.enterText(
          find.byKey(const ValueKey('player-field-1')),
          'Di',
        );
        await tapText(tester, kStartGame);

        expect(find.text('Round 1'), findsOneWidget);
        expect((await repo.loadById(oldId))!.finished, isTrue);
        final recent = await repo.recentFinished();
        expect(recent.single.id, oldId);
      });

      testWidgets('says an unscored game will be discarded', (tester) async {
        await seedInProgress(scored: false);
        await pumpRealApp(tester, db);

        await tapText(tester, kStartNewGame);

        expect(find.textContaining('will be discarded'), findsOneWidget);
      });
    });

    group('deleting a recent game', () {
      void deleteViaScreenReader(WidgetTester tester) {
        tester.semantics.customAction(
          find.semantics.byPredicate(
            (node) =>
                node.getSemanticsData().customSemanticsActionIds?.isNotEmpty ??
                false,
          ),
          const CustomSemanticsAction(label: kDeleteGame),
        );
      }

      testWidgets('hides the row at once and Undo brings it back', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        final id = await seedFinished();
        await pumpRealApp(tester, db);
        expect(inRecent('Ada'), findsOneWidget);

        deleteViaScreenReader(tester);
        await tester.pump();

        expect(inRecent('Ada'), findsNothing);
        expect(find.text('Game deleted'), findsOneWidget);

        await tester.tap(find.text('Undo'));
        await tester.pumpAndSettle();
        expect(inRecent('Ada'), findsOneWidget);

        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        expect(await repo.loadById(id), isNotNull);
        expect(inRecent('Ada'), findsOneWidget);
        semantics.dispose();
      });

      testWidgets('deletes from the database once the toast expires', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        final id = await seedFinished();
        await pumpRealApp(tester, db);

        deleteViaScreenReader(tester);
        await tester.pump();
        await tester.pump(const Duration(seconds: 3));
        expect(await repo.loadById(id), isNotNull, reason: 'still undoable');

        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();

        expect(await repo.loadById(id), isNull);
        expect(inRecent('Ada'), findsNothing);
        expect(find.text('No games yet'), findsOneWidget);
        semantics.dispose();
      });

      testWidgets('the revealed delete button is labelled', (tester) async {
        final semantics = tester.ensureSemantics();
        await seedFinished();
        await pumpRealApp(tester, db);
        expect(find.bySemanticsLabel(kDeleteGame), findsNothing);

        await tester.timedDrag(
          inRecent('Ada'),
          const Offset(70, 0),
          const Duration(milliseconds: 600),
        );
        await tester.pumpAndSettle();

        expect(find.bySemanticsLabel(kDeleteGame), findsOneWidget);
        await tester.tap(find.bySemanticsLabel(kDeleteGame));
        await tester.pump();
        expect(inRecent('Ada'), findsNothing);
        expect(find.text('Game deleted'), findsOneWidget);

        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        semantics.dispose();
      });
    });
  });
}
