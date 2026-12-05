import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:scrabble_companion/data/local/app_database.dart';
import 'package:scrabble_companion/data/repositories/game_repository.dart';
import 'package:scrabble_companion/features/score_keeper/domain/tiles.dart';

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
    expect(recent.single.winner, 'Ada');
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
    expect(recent.single.winner, 'Ada');
    expect(recent.single.score, 40);
  });
}
