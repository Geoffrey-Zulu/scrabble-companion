import 'package:drift/drift.dart';

import '../../features/score_keeper/domain/game_models.dart';
import '../../features/score_keeper/domain/recent_game_summary.dart';
import '../../features/score_keeper/domain/tiles.dart';
import '../local/app_database.dart';

/// Reads and writes score-keeper games.
///
/// Every mutation runs in one transaction that re-reads what it needs, and
/// player totals are recomputed from `SUM(turns.points)` rather than
/// read-modify-written, so overlapping calls can't lose updates and any drift
/// between turns and totals heals itself on the next write.
class GameRepository {
  GameRepository(this._db);

  final AppDatabase _db;

  static const recentCap = 12;

  /// Largest points a single turn may record (either sign).
  static const maxTurnPoints = 999;

  /// Largest total a player may reach (either sign).
  static const maxTotal = 999999;

  Future<ActiveGame?> loadActive() async {
    final row =
        await (_db.select(_db.games)
              ..where((g) => g.finished.equals(false))
              ..orderBy([(g) => OrderingTerm.desc(g.startedAt)])
              ..limit(1))
            .getSingleOrNull();
    if (row == null) {
      return null;
    }
    return _hydrate(row);
  }

  Future<ActiveGame> createGame(List<String> names) {
    final id = 'g-${DateTime.now().microsecondsSinceEpoch}';
    final started = DateTime.now();
    return _db.transaction(() async {
      await _db
          .into(_db.games)
          .insert(GamesCompanion.insert(id: id, startedAt: started));
      for (var i = 0; i < names.length; i++) {
        await _db
            .into(_db.players)
            .insert(
              PlayersCompanion.insert(gameId: id, name: names[i], seatIndex: i),
            );
      }
      return _hydrate((await _gameRow(id))!);
    });
  }

  Future<ActiveGame?> loadById(String id) async {
    final row = await _gameRow(id);
    if (row == null) {
      return null;
    }
    return _hydrate(row);
  }

  /// Throws [StateError] if the game is missing or already finished.
  Future<ActiveGame> addTurn({
    required String gameId,
    required int playerSeat,
    required int points,
    String? word,
    String? tileMarks,
  }) {
    return _db.transaction(() async {
      final row = await _requireOpenGame(gameId);
      final players = await _playersOf(gameId);
      final playerId = players
          .where((p) => p.seatIndex == playerSeat)
          .firstOrNull
          ?.id;
      if (playerId == null) {
        throw StateError('No player in seat $playerSeat');
      }
      await _db
          .into(_db.turns)
          .insert(
            TurnsCompanion.insert(
              gameId: gameId,
              playerId: playerId,
              round: await _currentRound(gameId, players.length),
              points: points.clamp(-maxTurnPoints, maxTurnPoints),
              word: Value(word),
              tileMarks: Value(word == null ? null : tileMarks),
            ),
          );
      await _recomputeTotals(gameId);
      return _hydrate(row);
    });
  }

  /// Removes the most recent turn. Throws [StateError] if the game is
  /// missing, finished, or has no turns.
  Future<ActiveGame> undoLastTurn(String gameId) {
    return _db.transaction(() async {
      final row = await _requireOpenGame(gameId);
      final last =
          await (_db.select(_db.turns)
                ..where((t) => t.gameId.equals(gameId))
                ..orderBy([(t) => OrderingTerm.desc(t.id)])
                ..limit(1))
              .getSingleOrNull();
      if (last == null) {
        throw StateError('Nothing to undo');
      }
      await (_db.delete(_db.turns)..where((t) => t.id.equals(last.id))).go();
      await _recomputeTotals(gameId);
      return _hydrate(row);
    });
  }

  /// Throws [StateError] if the game is missing or finished, or the turn
  /// isn't part of it.
  Future<ActiveGame> updateTurn({
    required String gameId,
    required int turnId,
    required int points,
    String? word,
    String? tileMarks,
  }) {
    final cleaned = word?.trim().toUpperCase();
    final nextWord = (cleaned == null || cleaned.isEmpty) ? null : cleaned;
    return _db.transaction(() async {
      final row = await _requireOpenGame(gameId);
      final changed =
          await (_db.update(
            _db.turns,
          )..where((t) => t.id.equals(turnId) & t.gameId.equals(gameId))).write(
            TurnsCompanion(
              points: Value(points.clamp(-maxTurnPoints, maxTurnPoints)),
              word: Value(nextWord),
              tileMarks: Value(nextWord == null ? null : tileMarks),
            ),
          );
      if (changed == 0) {
        throw StateError('Turn not found');
      }
      await _recomputeTotals(gameId);
      return _hydrate(row);
    });
  }

  /// Ends the game, first applying the end-of-game rack adjustment when a
  /// [settlement] is given. Everything happens in one transaction, so a crash
  /// can't leave half the adjustments applied.
  ///
  /// Ending a game that is already finished changes nothing: no adjustments
  /// are re-applied and its end time is kept.
  Future<ActiveGame> endGame(String gameId, {EndGameSettlement? settlement}) {
    return _db.transaction(() async {
      final row = await _gameRow(gameId);
      if (row == null) {
        throw StateError('Missing game');
      }
      if (row.finished) {
        return _hydrate(row);
      }
      final adjustments = settlement?.adjustments ?? const <int, int>{};
      if (adjustments.isNotEmpty) {
        final players = await _playersOf(gameId);
        final round = await _currentRound(gameId, players.length);
        for (final MapEntry(key: seat, value: delta) in adjustments.entries) {
          final playerId = players
              .where((p) => p.seatIndex == seat)
              .firstOrNull
              ?.id;
          if (playerId == null) {
            continue;
          }
          final rack = settlement?.racks[seat];
          await _db
              .into(_db.turns)
              .insert(
                TurnsCompanion.insert(
                  gameId: gameId,
                  playerId: playerId,
                  round: round,
                  points: delta.clamp(-maxTurnPoints, maxTurnPoints),
                  word: Value(
                    seat == settlement?.wentOutSeat ||
                            rack == null ||
                            rack.isEmpty
                        ? null
                        : rack,
                  ),
                  kind: Value(TurnKind.leftover.name),
                ),
              );
        }
      }
      await _recomputeTotals(gameId);
      final ended = DateTime.now();
      await (_db.update(_db.games)..where((g) => g.id.equals(gameId))).write(
        GamesCompanion(
          finished: const Value(true),
          endedAt: Value(ended),
          durationMs: Value(ended.difference(row.startedAt).inMilliseconds),
        ),
      );
      return _hydrate((await _gameRow(gameId))!);
    });
  }

  /// The latest finished games, newest first, with each game's result
  /// decided by the official tie-break rules. Three queries, however many
  /// games there are.
  Future<List<RecentGameSummary>> recentFinished() async {
    final rows =
        await (_db.select(_db.games)
              ..where((g) => g.finished.equals(true))
              ..orderBy([(g) => OrderingTerm.desc(g.endedAt)])
              ..limit(recentCap))
            .get();
    if (rows.isEmpty) {
      return const [];
    }
    final ids = [for (final row in rows) row.id];
    final players =
        await (_db.select(_db.players)
              ..where((p) => p.gameId.isIn(ids))
              ..orderBy([(p) => OrderingTerm.asc(p.seatIndex)]))
            .get();
    final leftover = _db.turns.points.sum();
    final leftoverRows =
        await (_db.selectOnly(_db.turns)
              ..addColumns([_db.turns.playerId, leftover])
              ..where(
                _db.turns.gameId.isIn(ids) &
                    _db.turns.kind.equals(TurnKind.leftover.name),
              )
              ..groupBy([_db.turns.playerId]))
            .get();
    final leftoverByPlayer = {
      for (final r in leftoverRows)
        r.read(_db.turns.playerId)!: r.read(leftover) ?? 0,
    };
    final playersByGame = <String, List<Player>>{};
    for (final p in players) {
      (playersByGame[p.gameId] ??= []).add(p);
    }

    final out = <RecentGameSummary>[];
    for (final row in rows) {
      final seats = playersByGame[row.id];
      if (seats == null || seats.isEmpty) {
        continue;
      }
      final outcome = GameOutcome.decide([
        for (final p in seats)
          SeatStanding(
            seatIndex: p.seatIndex,
            finalScore: p.finalScore,
            scoreBeforeAdjustments:
                p.finalScore - (leftoverByPlayer[p.id] ?? 0),
          ),
      ]);
      final winners = [
        for (final p in seats)
          if (outcome.winnerSeats.contains(p.seatIndex)) p,
      ];
      final ended = row.endedAt ?? row.startedAt;
      out.add(
        RecentGameSummary(
          id: row.id,
          winners: [for (final p in winners) p.name],
          score: winners.first.finalScore,
          endedAt: ended,
          duration: row.durationMs == null
              ? ended.difference(row.startedAt)
              : Duration(milliseconds: row.durationMs!),
        ),
      );
    }
    return out;
  }

  Future<void> deleteGame(String id) async {
    await _db.transaction(() async {
      await (_db.delete(_db.turns)..where((t) => t.gameId.equals(id))).go();
      await (_db.delete(_db.players)..where((p) => p.gameId.equals(id))).go();
      await (_db.delete(_db.games)..where((g) => g.id.equals(id))).go();
    });
  }

  Future<Game?> _gameRow(String id) {
    return (_db.select(
      _db.games,
    )..where((g) => g.id.equals(id))).getSingleOrNull();
  }

  Future<Game> _requireOpenGame(String id) async {
    final row = await _gameRow(id);
    if (row == null) {
      throw StateError('Missing game');
    }
    if (row.finished) {
      throw StateError('Game is already finished');
    }
    return row;
  }

  Future<List<Player>> _playersOf(String gameId) {
    return (_db.select(_db.players)
          ..where((p) => p.gameId.equals(gameId))
          ..orderBy([(p) => OrderingTerm.asc(p.seatIndex)]))
        .get();
  }

  Future<int> _currentRound(String gameId, int playerCount) async {
    final count = _db.turns.id.count();
    final plays =
        await (_db.selectOnly(_db.turns)
              ..addColumns([count])
              ..where(
                _db.turns.gameId.equals(gameId) &
                    _db.turns.kind.equals(TurnKind.play.name),
              ))
            .map((r) => r.read(count) ?? 0)
            .getSingle();
    return ActiveGame.roundAfter(plays: plays, players: playerCount);
  }

  /// Sets every player's total in [gameId] to the sum of their turns.
  Future<void> _recomputeTotals(String gameId) {
    return _db.customUpdate(
      'UPDATE players SET final_score = MAX(-$maxTotal, MIN($maxTotal, '
      '(SELECT COALESCE(SUM(t.points), 0) FROM turns t '
      'WHERE t.game_id = players.game_id AND t.player_id = players.id))) '
      'WHERE game_id = ?',
      variables: [Variable.withString(gameId)],
      updates: {_db.players},
      updateKind: UpdateKind.update,
    );
  }

  Future<ActiveGame> _hydrate(Game row) async {
    final players = await _playersOf(row.id);
    // Order by the autoincrement id, not createdAt: createdAt only has
    // one-second resolution, so quick turns (or the end-of-game adjustments,
    // written together) could otherwise come back shuffled and Undo would
    // remove the wrong turn.
    final turns =
        await (_db.select(_db.turns)
              ..where((t) => t.gameId.equals(row.id))
              ..orderBy([(t) => OrderingTerm.asc(t.id)]))
            .get();
    final byId = {for (final p in players) p.id: p};
    return ActiveGame(
      id: row.id,
      startedAt: row.startedAt,
      endedAt: row.endedAt,
      finished: row.finished,
      players: [
        for (final p in players)
          GamePlayer(
            dbId: p.id,
            seatIndex: p.seatIndex,
            name: p.name,
            score: p.finalScore,
          ),
      ],
      history: [
        for (final t in turns)
          GameTurn(
            dbId: t.id,
            playerSeat: byId[t.playerId]?.seatIndex ?? 0,
            playerName: byId[t.playerId]?.name ?? 'Player',
            round: t.round,
            points: t.points,
            word: t.word,
            tileMarks: t.tileMarks,
            kind: TurnKind.parse(t.kind),
          ),
      ],
    );
  }
}
