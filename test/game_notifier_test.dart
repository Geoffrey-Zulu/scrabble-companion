import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:scrabble_companion/core/providers.dart';
import 'package:scrabble_companion/data/local/app_database.dart';
import 'package:scrabble_companion/features/score_keeper/application/game_notifier.dart';
import 'package:scrabble_companion/features/score_keeper/domain/tiles.dart';

void main() {
  late AppDatabase db;
  late ProviderContainer container;

  GameNotifier notifier() => container.read(gameProvider.notifier);

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    container = ProviderContainer(
      overrides: [appDatabaseProvider.overrideWithValue(db)],
    )..listen(gameProvider, (_, _) {});
    await container.read(gameProvider.future);
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  test('rapid taps are all applied, in order', () async {
    await notifier().startGame(['Ada', 'Ben']);

    await Future.wait([
      for (var i = 1; i <= 8; i++)
        notifier().addScore(playerSeat: i % 2, points: i),
    ]);

    final game = container.read(gameProvider).value!;
    expect(game.history.map((t) => t.points), [1, 2, 3, 4, 5, 6, 7, 8]);
    expect(game.players.map((p) => p.score), [2 + 4 + 6 + 8, 1 + 3 + 5 + 7]);
  });

  test('a score queued behind End game is dropped, not thrown', () async {
    await notifier().startGame(['Ada', 'Ben']);

    final results = await Future.wait([
      notifier().addScore(playerSeat: 0, points: 10),
      notifier().endGame(),
      notifier().addScore(playerSeat: 1, points: 99),
      notifier().undo(),
    ]);

    final game = container.read(gameProvider).value!;
    expect(results, hasLength(4));
    expect(game.finished, isTrue);
    expect(game.history.single.points, 10);
    expect(game.players.map((p) => p.score), [10, 0]);
  });

  test('ending twice does not re-apply the settlement', () async {
    await notifier().startGame(['Ada', 'Ben']);
    await notifier().addScore(playerSeat: 0, points: 20);
    const settlement = EndGameSettlement(wentOutSeat: 0, racks: {1: 'Q'});

    final first = await notifier().endGame(settlement: settlement);
    final second = await notifier().endGame(settlement: settlement);

    expect(first!.players.map((p) => p.score), [30, -10]);
    expect(second!.players.map((p) => p.score), [30, -10]);
    expect(second.endedAt, first.endedAt);
  });

  test('a failed mutation does not block the ones after it', () async {
    await notifier().startGame(['Ada', 'Ben']);

    await expectLater(
      notifier().editTurn(turnId: 12345, points: 5),
      throwsStateError,
    );
    await notifier().addScore(playerSeat: 1, points: 7);

    expect(container.read(gameProvider).value!.players[1].score, 7);
  });

  group('startGame with a game in progress', () {
    test('ends a scored game and saves it to recent games', () async {
      await notifier().startGame(['Ada', 'Ben']);
      await notifier().addScore(playerSeat: 0, points: 10);
      final oldId = container.read(gameProvider).value!.id;

      final next = await notifier().startGame(['Cy', 'Di']);

      expect(next.id, isNot(oldId));
      final recent = await container.read(recentGamesProvider.future);
      expect(recent.single.id, oldId);
      expect(recent.single.winners, ['Ada']);
      expect(recent.single.score, 10);
    });

    test('discards a game with nothing scored', () async {
      await notifier().startGame(['Ada', 'Ben']);
      final oldId = container.read(gameProvider).value!.id;

      await notifier().startGame(['Cy', 'Di']);

      final repo = container.read(gameRepositoryProvider);
      expect(await repo.loadById(oldId), isNull);
      expect(await container.read(recentGamesProvider.future), isEmpty);
    });

    test('finds the open game even when memory was cleared', () async {
      await notifier().startGame(['Ada', 'Ben']);
      await notifier().addScore(playerSeat: 0, points: 10);
      await notifier().clearActiveFromMemory();

      await notifier().startGame(['Cy', 'Di']);

      final unfinished = await (db.select(
        db.games,
      )..where((g) => g.finished.equals(false))).get();
      expect(unfinished, hasLength(1));
      final active = await container.read(gameRepositoryProvider).loadActive();
      expect(active!.players.map((p) => p.name), ['Cy', 'Di']);
    });
  });
}
