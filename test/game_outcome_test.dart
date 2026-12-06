import 'package:flutter_test/flutter_test.dart';

import 'package:scrabble_companion/features/score_keeper/domain/game_models.dart';

void main() {
  SeatStanding seat(int index, int finalScore, [int? before]) => SeatStanding(
    seatIndex: index,
    finalScore: finalScore,
    scoreBeforeAdjustments: before ?? finalScore,
  );

  GamePlayer player(int seat, String name, int score) =>
      GamePlayer(seatIndex: seat, name: name, score: score);

  GameTurn leftover(int seat, String name, int points) => GameTurn(
    playerSeat: seat,
    playerName: name,
    round: 3,
    points: points,
    kind: TurnKind.leftover,
  );

  group('GameOutcome.decide', () {
    test('the higher final score wins', () {
      final outcome = GameOutcome.decide([seat(0, 120), seat(1, 140)]);
      expect(outcome.winnerSeats, [1]);
      expect(outcome.isTie, isFalse);
      expect(outcome.decidedByTiebreak, isFalse);
    });

    test('a final tie goes to the higher score before adjustments', () {
      final outcome = GameOutcome.decide([
        seat(0, 150, 140),
        seat(1, 150, 158),
        seat(2, 90),
      ]);
      expect(outcome.winnerSeats, [1]);
      expect(outcome.isTie, isFalse);
      expect(outcome.decidedByTiebreak, isTrue);
    });

    test('still tied after the tie-break is a tie, in seat order', () {
      final outcome = GameOutcome.decide([
        seat(2, 150, 150),
        seat(0, 150, 150),
        seat(1, 149, 160),
      ]);
      expect(outcome.winnerSeats, [0, 2]);
      expect(outcome.isTie, isTrue);
      expect(outcome.decidedByTiebreak, isFalse);
    });

    test('players behind on final score never win on the tie-break', () {
      final outcome = GameOutcome.decide([seat(0, 100, 200), seat(1, 101)]);
      expect(outcome.winnerSeats, [1]);
    });

    test('no players means no winners', () {
      final outcome = GameOutcome.decide(const []);
      expect(outcome.winnerSeats, isEmpty);
      expect(outcome.isTie, isFalse);
    });
  });

  group('ActiveGame result', () {
    final started = DateTime(2026, 12, 6, 19);

    test('the first seat no longer wins a tie by default', () {
      final game = ActiveGame(
        id: 'g',
        startedAt: started,
        finished: true,
        players: [player(0, 'Ada', 50), player(1, 'Ben', 50)],
      );
      expect(game.isTie, isTrue);
      expect(game.winners.map((p) => p.name), ['Ada', 'Ben']);
      // leaderSeat stays an int for callers that highlight one leader.
      expect(game.leaderSeat, 0);
    });

    test('leftover adjustments decide a final-score tie', () {
      // Ada went out and gained Ben's 6 leftover points: 50 all, but Ben led
      // 56-44 before the adjustment.
      final game = ActiveGame(
        id: 'g',
        startedAt: started,
        finished: true,
        players: [player(0, 'Ada', 50), player(1, 'Ben', 50)],
        history: [leftover(1, 'Ben', -6), leftover(0, 'Ada', 6)],
      );
      expect(game.scoreBeforeAdjustments(game.players[0]), 44);
      expect(game.scoreBeforeAdjustments(game.players[1]), 56);
      expect(game.isTie, isFalse);
      expect(game.winner.name, 'Ben');
      expect(game.leaderSeat, 1);
      expect(game.outcome.decidedByTiebreak, isTrue);
    });

    test('roundAfter counts full rounds of plays', () {
      expect(ActiveGame.roundAfter(plays: 0, players: 2), 1);
      expect(ActiveGame.roundAfter(plays: 3, players: 2), 2);
      expect(ActiveGame.roundAfter(plays: 4, players: 2), 3);
      expect(ActiveGame.roundAfter(plays: 5, players: 0), 1);
    });

    test('GameStats reports the raw duration', () {
      final game = ActiveGame(
        id: 'g',
        startedAt: started,
        endedAt: started.add(const Duration(minutes: 47)),
        finished: true,
        players: [player(0, 'Ada', 0), player(1, 'Ben', 0)],
      );
      expect(GameStats.fromGame(game).duration, const Duration(minutes: 47));
    });
  });
}
