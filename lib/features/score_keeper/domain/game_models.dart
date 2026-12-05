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

  int get round {
    if (players.isEmpty) {
      return 1;
    }
    return (plays.length ~/ players.length) + 1;
  }

  int get leaderSeat {
    if (players.isEmpty) {
      return 0;
    }
    var best = players.first;
    for (final p in players.skip(1)) {
      if (p.score > best.score) {
        best = p;
      }
    }
    return best.seatIndex;
  }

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

class GameStats {
  const GameStats({
    required this.highestTurn,
    required this.averageTurn,
    required this.totalRounds,
    required this.durationLabel,
  });

  factory GameStats.fromGame(ActiveGame game) {
    // Rack adjustments at the end aren't "turns" for highest / average stats.
    final turns = game.plays.toList();
    final highest = turns.isEmpty
        ? 0
        : turns.map((t) => t.points).reduce((a, b) => a > b ? a : b);
    final avg = turns.isEmpty
        ? 0.0
        : turns.map((t) => t.points).reduce((a, b) => a + b) / turns.length;
    final end = game.endedAt ?? DateTime.now();
    final minutes = (end.difference(game.startedAt).inSeconds / 60)
        .round()
        .clamp(1, 9999);
    final durationLabel = minutes >= 60
        ? '${minutes ~/ 60} hr ${minutes % 60} min'
        : '$minutes min';
    final rounds = game.players.isEmpty
        ? 0
        : ((turns.length + game.players.length - 1) ~/ game.players.length);
    return GameStats(
      highestTurn: highest,
      averageTurn: avg,
      totalRounds: rounds,
      durationLabel: durationLabel,
    );
  }

  final int highestTurn;
  final double averageTurn;
  final int totalRounds;
  final String durationLabel;
}
