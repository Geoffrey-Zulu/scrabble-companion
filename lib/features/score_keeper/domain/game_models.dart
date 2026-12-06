import 'dart:math' as math;

/// In-memory / UI models for an active Scrabble score session.
class GamePlayer {
  const GamePlayer({
    required this.seatIndex,
    required this.name,
    this.dbId,
    this.score = 0,
  });

  final int? dbId;
  final int seatIndex;
  final String name;
  final int score;

  GamePlayer copyWith({int? dbId, String? name, int? score}) {
    return GamePlayer(
      seatIndex: seatIndex,
      name: name ?? this.name,
      dbId: dbId ?? this.dbId,
      score: score ?? this.score,
    );
  }
}

/// A normal play, or the end-of-game adjustment for tiles left on racks.
enum TurnKind {
  play,
  leftover;

  static TurnKind parse(String? raw) => raw == leftover.name ? leftover : play;
}

class GameTurn {
  const GameTurn({
    required this.playerSeat,
    required this.playerName,
    required this.round,
    required this.points,
    this.dbId,
    this.word,
    this.tileMarks,
    this.kind = TurnKind.play,
  });

  final int? dbId;
  final int playerSeat;
  final String playerName;
  final int round;
  final int points;

  /// Main word for a play; the leftover rack letters for a [TurnKind.leftover].
  final String? word;

  /// Encoded per-letter marks for [word] (see `TileMarks`); null = every
  /// letter is a newly placed tile.
  final String? tileMarks;
  final TurnKind kind;

  bool get isPlay => kind == TurnKind.play;
}

class ActiveGame {
  const ActiveGame({
    required this.id,
    required this.startedAt,
    required this.players,
    this.history = const [],
    this.finished = false,
    this.endedAt,
  });

  final String id;
  final DateTime startedAt;
  final DateTime? endedAt;
  final List<GamePlayer> players;
  final List<GameTurn> history;
  final bool finished;

  /// Turns that were actual plays (excludes end-of-game rack adjustments).
  Iterable<GameTurn> get plays => history.where((t) => t.isPlay);

  int get round => roundAfter(plays: plays.length, players: players.length);

  /// The round in progress once [plays] turns have been played by [players]
  /// players. Shared with the repository so both agree on round numbers.
  static int roundAfter({required int plays, required int players}) {
    if (players <= 0) {
      return 1;
    }
    return (plays ~/ players) + 1;
  }

  /// [player]'s score before the end-of-game leftover-tile adjustments.
  int scoreBeforeAdjustments(GamePlayer player) {
    var leftover = 0;
    for (final turn in history) {
      if (!turn.isPlay && turn.playerSeat == player.seatIndex) {
        leftover += turn.points;
      }
    }
    return player.score - leftover;
  }

  /// Who is winning (or won), under the official tie-break rules.
  GameOutcome get outcome => GameOutcome.decide([
    for (final p in players)
      SeatStanding(
        seatIndex: p.seatIndex,
        finalScore: p.score,
        scoreBeforeAdjustments: scoreBeforeAdjustments(p),
      ),
  ]);

  /// The winner, or every tied player, in seat order.
  List<GamePlayer> get winners {
    final seats = outcome.winnerSeats;
    return [
      for (final p in players)
        if (seats.contains(p.seatIndex)) p,
    ];
  }

  bool get isTie => outcome.isTie;

  /// Seat of the leader. On an unbroken tie this is the lowest tied seat; use
  /// [winners] / [isTie] to show ties.
  int get leaderSeat {
    final seats = outcome.winnerSeats;
    return seats.isEmpty ? 0 : seats.first;
  }

  /// The leader (see [leaderSeat]). Prefer [winners] when a tie matters.
  GamePlayer get winner {
    final seat = leaderSeat;
    return players.firstWhere((p) => p.seatIndex == seat);
  }

  ActiveGame copyWith({
    List<GamePlayer>? players,
    List<GameTurn>? history,
    bool? finished,
    DateTime? endedAt,
  }) {
    return ActiveGame(
      id: id,
      startedAt: startedAt,
      players: players ?? this.players,
      history: history ?? this.history,
      finished: finished ?? this.finished,
      endedAt: endedAt ?? this.endedAt,
    );
  }
}

/// One player's scores, as needed to decide the result of a game.
class SeatStanding {
  const SeatStanding({
    required this.seatIndex,
    required this.finalScore,
    required this.scoreBeforeAdjustments,
  });

  final int seatIndex;
  final int finalScore;

  /// [finalScore] without the end-of-game leftover-tile adjustments.
  final int scoreBeforeAdjustments;
}

/// The official Scrabble result: the highest final score wins. If final
/// scores tie, the higher score before the leftover-tile adjustments wins. If
/// that also ties, the game is a tie.
class GameOutcome {
  const GameOutcome({
    required this.winnerSeats,
    this.decidedByTiebreak = false,
  });

  factory GameOutcome.decide(Iterable<SeatStanding> standings) {
    final all = standings.toList();
    if (all.isEmpty) {
      return const GameOutcome(winnerSeats: []);
    }
    final topFinal = all.map((s) => s.finalScore).reduce(math.max);
    final level = all.where((s) => s.finalScore == topFinal).toList();
    final topBefore = level
        .map((s) => s.scoreBeforeAdjustments)
        .reduce(math.max);
    final winners =
        level
            .where((s) => s.scoreBeforeAdjustments == topBefore)
            .map((s) => s.seatIndex)
            .toList()
          ..sort();
    return GameOutcome(
      winnerSeats: winners,
      decidedByTiebreak: level.length > 1 && winners.length == 1,
    );
  }

  /// The winner's seat, or every tied seat, in seat order. Empty only when
  /// there are no players.
  final List<int> winnerSeats;

  /// True when final scores tied and the pre-adjustment score broke the tie.
  final bool decidedByTiebreak;

  bool get isTie => winnerSeats.length > 1;
}

class GameStats {
  const GameStats({
    required this.highestTurn,
    required this.averageTurn,
    required this.totalRounds,
    required this.duration,
  });

  factory GameStats.fromGame(ActiveGame game) {
    // Rack adjustments at the end aren't "turns" for highest / average stats.
    final turns = game.plays.toList();
    final highest = turns.isEmpty
        ? 0
        : turns.map((t) => t.points).reduce(math.max);
    final avg = turns.isEmpty
        ? 0.0
        : turns.map((t) => t.points).reduce((a, b) => a + b) / turns.length;
    final end = game.endedAt ?? DateTime.now();
    final rounds = game.players.isEmpty
        ? 0
        : ((turns.length + game.players.length - 1) ~/ game.players.length);
    return GameStats(
      highestTurn: highest,
      averageTurn: avg,
      totalRounds: rounds,
      duration: end.difference(game.startedAt),
    );
  }

  final int highestTurn;
  final double averageTurn;
  final int totalRounds;

  /// Wall-clock length of the game; format it with `GameFormat.duration`.
  final Duration duration;
}
