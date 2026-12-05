import 'package:flutter_test/flutter_test.dart';

import 'package:scrabble_companion/core/content/tile_set.dart';
import 'package:scrabble_companion/features/score_keeper/domain/game_models.dart';
import 'package:scrabble_companion/features/score_keeper/domain/tiles.dart';

GameTurn play(
  String word, {
  String? marks,
  int seat = 0,
  TurnKind kind = TurnKind.play,
}) {
  return GameTurn(
    playerSeat: seat,
    playerName: seat == 0 ? 'Ada' : 'Ben',
    round: 1,
    points: 10,
    word: word,
    tileMarks: marks,
    kind: kind,
  );
}

ActiveGame gameWith(List<GameTurn> turns, {int players = 2}) {
  return ActiveGame(
    id: 'g',
    startedAt: DateTime(2026),
    players: [
      for (var i = 0; i < players; i++)
        GamePlayer(seatIndex: i, name: i == 0 ? 'Ada' : 'Ben'),
    ],
    history: turns,
  );
}

void main() {
  group('TileSet', () {
    test('has the standard 100 tiles', () {
      expect(TileSet.total, 100);
      expect(TileSet.distribution['E'], 12);
      expect(TileSet.valueOf('QUIZ'), 22);
      expect(TileSet.valueOf('qe?'), 11, reason: 'blanks score 0');
    });
  });

  group('TileMarks', () {
    test('round-trips marks and stores nothing for plain words', () {
      expect(TileMarks.encode(List.filled(4, TileMark.placed)), isNull);
      const marks = [TileMark.placed, TileMark.onBoard, TileMark.blank];
      final encoded = TileMarks.encode(marks);
      expect(encoded, '._?');
      expect(TileMarks.decode(encoded, 3), marks);
    });

    test('decode tolerates missing, short, and unknown values', () {
      expect(TileMarks.decode(null, 2), [TileMark.placed, TileMark.placed]);
      expect(TileMarks.decode('?', 3), [
        TileMark.blank,
        TileMark.placed,
        TileMark.placed,
      ]);
      expect(TileMarks.decode('x?_zz', 3), [
        TileMark.placed,
        TileMark.blank,
        TileMark.onBoard,
      ]);
      expect(TileMarks.blankCount('?.?'), 2);
      expect(TileMarks.blankCount(null), 0);
    });
  });

  group('TileTracker', () {
    test('a fresh game has every tile unseen', () {
      final tracker = TileTracker.fromGame(gameWith(const []));
      expect(tracker.hasData, isFalse);
      expect(tracker.unplayed, 100);
      expect(tracker.inBag, 100 - 14);
      expect(tracker.unseenBlanks, 2);
    });

    test('counts placed tiles, skips board letters, records blanks', () {
      final tracker = TileTracker.fromGame(
        gameWith([
          play('QUIZ'),
          // Ben plays QUEEN through Ada's Q and U, with a blank as the N.
          play('QUEEN', marks: '__..?', seat: 1),
        ]),
      );

      expect(tracker.unseen['Q'], 0);
      expect(tracker.unseen['U'], 3, reason: 'board U is not a new tile');
      expect(tracker.unseen['E'], 10);
      expect(tracker.unseen['N'], 6, reason: 'blank N is not an N tile');
      expect(tracker.unseenBlanks, 1);
      expect(tracker.blanksPlayed.single.letter, 'N');
      expect(tracker.blanksPlayed.single.playerName, 'Ben');
      // 4 tiles (QUIZ) + 3 tiles (E, E, blank).
      expect(tracker.unplayed, 93);
      expect(tracker.inBag, 93 - 14);
    });

    test('ignores turns without words and end-of-game adjustments', () {
      final tracker = TileTracker.fromGame(
        gameWith([
          const GameTurn(playerSeat: 0, playerName: 'Ada', round: 1, points: 0),
          play('QZ', kind: TurnKind.leftover),
        ]),
      );
      expect(tracker.hasData, isFalse);
      expect(tracker.unplayed, 100);
    });

    test('never goes below zero when too many letters are entered', () {
      final tracker = TileTracker.fromGame(gameWith([play('ZZZ')]));
      expect(tracker.unseen['Z'], 0);
      expect(tracker.inBag, greaterThanOrEqualTo(0));
    });

    test('bag is empty once racks hold everything left', () {
      final everyTile = TileSet.distribution.entries
          .expand((e) => List.filled(e.value, e.key))
          .join();
      // 90 tiles on the board leaves 10, fewer than four full racks.
      final tracker = TileTracker.fromGame(
        gameWith([play(everyTile.substring(0, 90))], players: 4),
      );
      expect(tracker.unplayed, 10);
      expect(tracker.inBag, 0);
    });
  });

  group('EndGameSettlement', () {
    test('player who went out gains everyone else’s leftovers', () {
      const settlement = EndGameSettlement(
        wentOutSeat: 0,
        racks: {1: 'QE', 2: '?A'},
      );
      expect(settlement.adjustments, {1: -11, 2: -1, 0: 12});
    });

    test('nobody went out: everyone just subtracts their own rack', () {
      const settlement = EndGameSettlement(
        wentOutSeat: null,
        racks: {0: 'Z', 1: 'AE', 2: ''},
      );
      expect(settlement.adjustments, {0: -10, 1: -2});
    });

    test('a rack listed for the player who went out is ignored', () {
      const settlement = EndGameSettlement(
        wentOutSeat: 1,
        racks: {0: 'K', 1: 'ZZZ'},
      );
      expect(settlement.adjustments, {0: -5, 1: 5});
    });

    test('empty settlement changes nothing', () {
      const settlement = EndGameSettlement(wentOutSeat: null, racks: {});
      expect(settlement.adjustments, isEmpty);
    });

    test('cleanRack keeps letters and blanks, up to a full rack', () {
      expect(EndGameSettlement.cleanRack(' q-e?1 '), 'QE?');
      expect(EndGameSettlement.cleanRack('ABCDEFGHIJ'), 'ABCDEFG');
    });
  });

  test('stats and round ignore end-of-game adjustments', () {
    final game = gameWith([
      play('CAT'),
      play('DOG', seat: 1),
      const GameTurn(
        playerSeat: 1,
        playerName: 'Ben',
        round: 2,
        points: -40,
        kind: TurnKind.leftover,
      ),
    ]);
    expect(game.round, 2);
    final stats = GameStats.fromGame(game);
    expect(stats.highestTurn, 10);
    expect(stats.averageTurn, 10);
    expect(stats.totalRounds, 1);
  });
}
