import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:scrabble_companion/data/local/app_database.dart';
import 'package:scrabble_companion/data/repositories/game_repository.dart';
import 'package:scrabble_companion/features/score_keeper/domain/tiles.dart';

/// Counts SELECT statements so tests can pin query counts.
class _SelectCounter extends QueryInterceptor {
  final statements = <String>[];

  @override
  Future<List<Map<String, Object?>>> runSelect(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) {
    statements.add(statement);
    return super.runSelect(executor, statement, args);
  }
}

void main() {
  late AppDatabase db;
  late GameRepository repo;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    repo = GameRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  /// Reopens [db] / [repo] on a fresh database whose SELECTs are recorded.
  Future<_SelectCounter> useSpyDatabase() async {
    await db.close();
    final spy = _SelectCounter();
    db = AppDatabase(NativeDatabase.memory().interceptWith(spy));
    repo = GameRepository(db);
    return spy;
  }

  test('addTurn, editTurn, and undo keep player totals consistent', () async {
    var game = await repo.createGame(['Ada', 'Ben']);
    expect(game.players.map((p) => p.score), [0, 0]);

    game = await repo.addTurn(
      gameId: game.id,
      playerSeat: 0,
      points: 24,
      word: 'QUIZ',
    );
    expect(game.history, hasLength(1));
    expect(game.players[0].score, 24);
    expect(game.history.single.word, 'QUIZ');
    final turnId = game.history.single.dbId!;

    game = await repo.updateTurn(
      gameId: game.id,
      turnId: turnId,
      points: 30,
      word: 'QUIZZED',
    );
    expect(game.players[0].score, 30);
    expect(game.history.single.points, 30);
    expect(game.history.single.word, 'QUIZZED');

    game = await repo.addTurn(gameId: game.id, playerSeat: 1, points: 12);
    expect(game.players.map((p) => p.score), [30, 12]);
    expect(game.round, greaterThan(1));

    game = await repo.undoLastTurn(game.id);
    expect(game.players.map((p) => p.score), [30, 0]);
    expect(game.history, hasLength(1));
  });

  test('negative points subtract from player totals', () async {
    var game = await repo.createGame(['Ada', 'Ben']);
    game = await repo.addTurn(gameId: game.id, playerSeat: 0, points: 40);
    game = await repo.addTurn(gameId: game.id, playerSeat: 0, points: -12);
    expect(game.players[0].score, 28);
    expect(game.history.last.points, -12);

    final turnId = game.history.last.dbId!;
    game = await repo.updateTurn(gameId: game.id, turnId: turnId, points: -5);
    expect(game.players[0].score, 35);
    expect(game.history.last.points, -5);
  });

  test('tile marks are saved, edited, and cleared with the word', () async {
    var game = await repo.createGame(['Ada', 'Ben']);
    game = await repo.addTurn(
      gameId: game.id,
      playerSeat: 0,
      points: 14,
      word: 'QUEEN',
      tileMarks: '._..?',
    );
    expect(game.history.single.tileMarks, '._..?');
    final turnId = game.history.single.dbId!;

    game = await repo.updateTurn(
      gameId: game.id,
      turnId: turnId,
      points: 14,
      word: 'QUEEN',
      tileMarks: '....?',
    );
    expect(game.history.single.tileMarks, '....?');

    // Marks without a word make no sense and are dropped.
    game = await repo.updateTurn(
      gameId: game.id,
      turnId: turnId,
      points: 14,
      tileMarks: '?',
    );
    expect(game.history.single.word, isNull);
    expect(game.history.single.tileMarks, isNull);
  });

  test('turns saved within the same second keep their order', () async {
    var game = await repo.createGame(['Ada', 'Ben']);
    for (var i = 1; i <= 6; i++) {
      game = await repo.addTurn(
        gameId: game.id,
        playerSeat: i.isOdd ? 0 : 1,
        points: i,
      );
    }
    expect(game.history.map((t) => t.points), [1, 2, 3, 4, 5, 6]);

    game = await repo.undoLastTurn(game.id);
    expect(game.history.map((t) => t.points), [1, 2, 3, 4, 5]);
    expect(game.players.map((p) => p.score), [1 + 3 + 5, 2 + 4]);
  });

  test('endGame applies the leftover-tile settlement atomically', () async {
    var game = await repo.createGame(['Ada', 'Ben', 'Cy']);
    game = await repo.addTurn(gameId: game.id, playerSeat: 0, points: 30);
    game = await repo.addTurn(gameId: game.id, playerSeat: 1, points: 40);
    game = await repo.addTurn(gameId: game.id, playerSeat: 2, points: 20);

    game = await repo.endGame(
      game.id,
      settlement: const EndGameSettlement(
        wentOutSeat: 0,
        racks: {1: 'QE', 2: ''},
      ),
    );

    expect(game.finished, isTrue);
    expect(game.players.map((p) => p.score), [30 + 11, 40 - 11, 20]);
    final leftovers = game.history.where((t) => !t.isPlay).toList();
    expect(leftovers.map((t) => t.points), [-11, 11]);
    expect(leftovers.first.word, 'QE');
    expect(leftovers.last.word, isNull, reason: 'went-out row has no rack');
    expect(game.plays, hasLength(3));

    final recent = await repo.recentFinished();
    expect(recent.single.winners, ['Ada']);
    expect(recent.single.score, 41);

    // Ending an already-finished game never applies adjustments twice.
    game = await repo.endGame(
      game.id,
      settlement: const EndGameSettlement(wentOutSeat: 0, racks: {1: 'Z'}),
    );
    expect(game.players.map((p) => p.score), [41, 29, 20]);
  });

  test('endGame without a settlement just finishes', () async {
    var game = await repo.createGame(['Ada', 'Ben']);
    game = await repo.addTurn(gameId: game.id, playerSeat: 1, points: 9);
    game = await repo.endGame(
      game.id,
      settlement: const EndGameSettlement(wentOutSeat: null, racks: {}),
    );
    expect(game.finished, isTrue);
    expect(game.history, hasLength(1));
    expect(game.players.map((p) => p.score), [0, 9]);
  });

  test('endGame marks finished and appears in recent list', () async {
    var game = await repo.createGame(['Ada', 'Ben']);
    game = await repo.addTurn(gameId: game.id, playerSeat: 0, points: 40);
    game = await repo.endGame(game.id);

    expect(game.finished, isTrue);
    expect(await repo.loadActive(), isNull);

    final recent = await repo.recentFinished();
    expect(recent, hasLength(1));
    expect(recent.single.winners, ['Ada']);
    expect(recent.single.score, 40);
  });

  group('concurrency and integrity', () {
    test('overlapping addTurn calls never lose points', () async {
      final game = await repo.createGame(['Ada', 'Ben']);
      await Future.wait([
        for (var i = 1; i <= 10; i++)
          repo.addTurn(gameId: game.id, playerSeat: i % 2, points: i),
      ]);

      final loaded = (await repo.loadById(game.id))!;
      expect(loaded.history, hasLength(10));
      expect(loaded.players.map((p) => p.score), [
        2 + 4 + 6 + 8 + 10,
        1 + 3 + 5 + 7 + 9,
      ]);
    });

    test('overlapping edits and undos keep totals equal to turns', () async {
      var game = await repo.createGame(['Ada', 'Ben']);
      for (var i = 0; i < 4; i++) {
        game = await repo.addTurn(gameId: game.id, playerSeat: 0, points: 10);
      }
      final ids = [for (final t in game.history) t.dbId!];
      await Future.wait([
        repo.updateTurn(gameId: game.id, turnId: ids[0], points: 30),
        repo.updateTurn(gameId: game.id, turnId: ids[1], points: 5),
        repo.undoLastTurn(game.id),
        repo.addTurn(gameId: game.id, playerSeat: 1, points: 7),
      ]);

      final loaded = (await repo.loadById(game.id))!;
      for (final player in loaded.players) {
        final sum = loaded.history
            .where((t) => t.playerSeat == player.seatIndex)
            .fold<int>(0, (total, t) => total + t.points);
        expect(player.score, sum, reason: player.name);
      }
    });

    test('a wrong stored total heals on the next write', () async {
      var game = await repo.createGame(['Ada', 'Ben']);
      game = await repo.addTurn(gameId: game.id, playerSeat: 0, points: 20);
      await (db.update(db.players)..where((p) => p.gameId.equals(game.id)))
          .write(const PlayersCompanion(finalScore: Value(999)));

      game = await repo.addTurn(gameId: game.id, playerSeat: 1, points: 3);
      expect(game.players.map((p) => p.score), [20, 3]);
    });

    test('finished games reject add, edit, and undo', () async {
      var game = await repo.createGame(['Ada', 'Ben']);
      game = await repo.addTurn(gameId: game.id, playerSeat: 0, points: 12);
      final turnId = game.history.single.dbId!;
      await repo.endGame(game.id);

      await expectLater(
        repo.addTurn(gameId: game.id, playerSeat: 1, points: 5),
        throwsStateError,
      );
      await expectLater(
        repo.updateTurn(gameId: game.id, turnId: turnId, points: 50),
        throwsStateError,
      );
      await expectLater(repo.undoLastTurn(game.id), throwsStateError);

      final loaded = (await repo.loadById(game.id))!;
      expect(loaded.history.single.points, 12);
      expect(loaded.players.map((p) => p.score), [12, 0]);
    });

    test('updateTurn rejects a turn from another game', () async {
      var a = await repo.createGame(['Ada', 'Ben']);
      a = await repo.addTurn(gameId: a.id, playerSeat: 0, points: 12);
      final b = await repo.createGame(['Cy', 'Di']);

      await expectLater(
        repo.updateTurn(
          gameId: b.id,
          turnId: a.history.single.dbId!,
          points: 1,
        ),
        throwsStateError,
      );
      expect((await repo.loadById(a.id))!.history.single.points, 12);
    });

    test('ending a finished game keeps its end time', () async {
      var game = await repo.createGame(['Ada', 'Ben']);
      game = await repo.addTurn(gameId: game.id, playerSeat: 0, points: 12);
      await repo.endGame(game.id);
      final pinned = DateTime(2026, 1, 2, 3, 4, 5);
      await (db.update(db.games)..where((g) => g.id.equals(game.id))).write(
        GamesCompanion(endedAt: Value(pinned), durationMs: const Value(1234)),
      );

      game = await repo.endGame(
        game.id,
        settlement: const EndGameSettlement(wentOutSeat: 0, racks: {1: 'Q'}),
      );

      expect(game.endedAt, pinned);
      expect(game.history, hasLength(1));
      final row = await (db.select(
        db.games,
      )..where((g) => g.id.equals(game.id))).getSingle();
      expect(row.durationMs, 1234);
    });
  });

  group('results and recent games', () {
    test('a final-score tie goes to the higher pre-adjustment score', () async {
      var game = await repo.createGame(['Ada', 'Ben']);
      game = await repo.addTurn(gameId: game.id, playerSeat: 0, points: 30);
      game = await repo.addTurn(gameId: game.id, playerSeat: 1, points: 40);
      // Ada goes out; Ben's K (5) moves 5 points across: 35 all, but Ben led
      // 40-30 before the adjustment.
      game = await repo.endGame(
        game.id,
        settlement: const EndGameSettlement(wentOutSeat: 0, racks: {1: 'K'}),
      );

      expect(game.players.map((p) => p.score), [35, 35]);
      expect(game.isTie, isFalse);
      expect(game.winners.single.name, 'Ben');
      expect(game.outcome.decidedByTiebreak, isTrue);

      final recent = await repo.recentFinished();
      expect(recent.single.winners, ['Ben']);
      expect(recent.single.isTie, isFalse);
      expect(recent.single.score, 35);
    });

    test('a full tie lists every tied player', () async {
      var game = await repo.createGame(['Ada', 'Ben', 'Cy']);
      game = await repo.addTurn(gameId: game.id, playerSeat: 0, points: 20);
      game = await repo.addTurn(gameId: game.id, playerSeat: 1, points: 8);
      game = await repo.addTurn(gameId: game.id, playerSeat: 2, points: 20);
      game = await repo.endGame(game.id);

      expect(game.isTie, isTrue);
      expect(game.winners.map((p) => p.name), ['Ada', 'Cy']);

      final recent = await repo.recentFinished();
      expect(recent.single.winners, ['Ada', 'Cy']);
      expect(recent.single.isTie, isTrue);
      expect(recent.single.score, 20);
    });

    test('recentFinished loads any number of games in three queries', () async {
      final spy = await useSpyDatabase();
      for (var i = 0; i < 5; i++) {
        var game = await repo.createGame(['Ada', 'Ben']);
        game = await repo.addTurn(
          gameId: game.id,
          playerSeat: i % 2,
          points: i + 1,
        );
        await repo.endGame(
          game.id,
          settlement: const EndGameSettlement(wentOutSeat: 0, racks: {1: 'E'}),
        );
      }
      spy.statements.clear();

      final recent = await repo.recentFinished();

      expect(recent, hasLength(5));
      expect(spy.statements, hasLength(3), reason: spy.statements.join('\n'));
    });

    test('addTurn reads the turn list once', () async {
      final spy = await useSpyDatabase();
      var game = await repo.createGame(['Ada', 'Ben']);
      game = await repo.addTurn(gameId: game.id, playerSeat: 0, points: 4);
      spy.statements.clear();

      await repo.addTurn(gameId: game.id, playerSeat: 1, points: 6);

      final fullTurnLoads = spy.statements.where(
        (s) => s.startsWith('SELECT * FROM "turns"'),
      );
      expect(fullTurnLoads, hasLength(1), reason: spy.statements.join('\n'));
    });
  });
}
