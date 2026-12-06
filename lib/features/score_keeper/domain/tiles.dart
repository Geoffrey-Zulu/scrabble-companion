import 'dart:math' as math;

import '../../../core/content/tile_set.dart';
import 'game_models.dart';

/// How one letter of an entered word got onto the board.
enum TileMark {
  /// A tile from the player's rack (the default).
  placed,

  /// A blank tile standing in for this letter (scores 0).
  blank,

  /// Already on the board before this turn, so no tile was used.
  onBoard,
}

/// Compact storage for per-letter marks: one character per letter of the word.
abstract final class TileMarks {
  /// Returns null when every letter is a plain placed tile (the common case),
  /// so turns without marks store nothing extra.
  static String? encode(List<TileMark> marks) {
    if (marks.every((m) => m == TileMark.placed)) {
      return null;
    }
    return marks
        .map(
          (m) => switch (m) {
            TileMark.placed => '.',
            TileMark.blank => '?',
            TileMark.onBoard => '_',
          },
        )
        .join();
  }

  /// Always returns exactly [length] marks; missing or unknown codes read as
  /// [TileMark.placed] so a stale or truncated value can never crash the UI.
  static List<TileMark> decode(String? raw, int length) {
    return List.generate(length, (i) {
      if (raw == null || i >= raw.length) {
        return TileMark.placed;
      }
      return switch (raw[i]) {
        '?' => TileMark.blank,
        '_' => TileMark.onBoard,
        _ => TileMark.placed,
      };
    });
  }

  static int blankCount(String? raw) =>
      raw == null ? 0 : '?'.allMatches(raw).length;
}

/// A blank tile on the board and the letter the table agreed it stands for.
class PlayedBlank {
  const PlayedBlank({
    required this.letter,
    required this.playerName,
    required this.word,
  });

  final String letter;
  final String playerName;
  final String word;
}

/// Tiles that haven't reached the board yet, worked out from entered words.
///
/// Only as accurate as the words players type: turns without a word are
/// skipped, and letters marked [TileMark.onBoard] don't use a tile.
class TileTracker {
  const TileTracker._({
    required this.unseen,
    required this.unseenBlanks,
    required this.blanksPlayed,
    required this.wordsEntered,
    required this.playerCount,
  });

  factory TileTracker.fromGame(ActiveGame game) {
    final placed = <String, int>{};
    final blanks = <PlayedBlank>[];
    var wordsEntered = 0;
    for (final turn in game.plays) {
      final word = turn.word;
      if (word == null || word.isEmpty) {
        continue;
      }
      wordsEntered++;
      final marks = TileMarks.decode(turn.tileMarks, word.length);
      for (var i = 0; i < word.length; i++) {
        switch (marks[i]) {
          case TileMark.onBoard:
            break;
          case TileMark.blank:
            blanks.add(
              PlayedBlank(
                letter: word[i],
                playerName: turn.playerName,
                word: word,
              ),
            );
          case TileMark.placed:
            placed.update(word[i], (n) => n + 1, ifAbsent: () => 1);
        }
      }
    }
    return TileTracker._(
      unseen: {
        for (final entry in TileSet.distribution.entries)
          entry.key: math.max(0, entry.value - (placed[entry.key] ?? 0)),
      },
      unseenBlanks: math.max(0, TileSet.blankCount - blanks.length),
      blanksPlayed: blanks,
      wordsEntered: wordsEntered,
      playerCount: game.players.length,
    );
  }

  /// Letter → tiles of that letter not on the board yet.
  final Map<String, int> unseen;
  final int unseenBlanks;
  final List<PlayedBlank> blanksPlayed;
  final int wordsEntered;
  final int playerCount;

  bool get hasData => wordsEntered > 0;

  /// Tiles not on the board yet: the bag plus everyone's racks.
  int get unplayed => unseen.values.fold(0, (a, b) => a + b) + unseenBlanks;

  /// Tiles still in the bag, assuming every rack is full.
  int get inBag => math.max(0, unplayed - playerCount * TileSet.rackSize);
}

/// The official end-of-game rack adjustment.
///
/// Every player with tiles left subtracts their face value. If someone went
/// out (used their last tile), that player also gains the total of everyone
/// else's leftover tiles.
class EndGameSettlement {
  const EndGameSettlement({required this.wentOutSeat, required this.racks});

  /// Seat of the player who went out, or null when the game ended another
  /// way (for example, six scoreless turns in a row).
  final int? wentOutSeat;

  /// Seat → letters left on that rack, `?` for a blank.
  final Map<int, String> racks;

  /// Seat → points to apply (negative subtracts). Seats with no change are
  /// left out.
  Map<int, int> get adjustments {
    final out = <int, int>{};
    var bonus = 0;
    racks.forEach((seat, letters) {
      if (seat == wentOutSeat) {
        return;
      }
      final value = TileSet.valueOf(letters);
      if (value == 0) {
        return;
      }
      out[seat] = -value;
      bonus += value;
    });
    final wentOut = wentOutSeat;
    if (wentOut != null && bonus > 0) {
      out[wentOut] = bonus;
    }
    return out;
  }

  /// Normalizes typed rack letters: uppercase A–Z plus `?` for blanks, at
  /// most a full rack.
  static String cleanRack(String raw) {
    final kept = raw.toUpperCase().replaceAll(RegExp('[^A-Z?]'), '');
    return kept.length <= TileSet.rackSize
        ? kept
        : kept.substring(0, TileSet.rackSize);
  }
}
