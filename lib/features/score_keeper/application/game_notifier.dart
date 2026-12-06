import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers.dart';
import '../../../data/repositories/game_repository.dart';
import '../domain/game_models.dart';
import '../domain/recent_game_summary.dart';
import '../domain/tiles.dart';

final gameRepositoryProvider = Provider<GameRepository>((ref) {
  return GameRepository(ref.watch(appDatabaseProvider));
});

final recentGamesProvider = FutureProvider<List<RecentGameSummary>>((
  ref,
) async {
  return ref.watch(gameRepositoryProvider).recentFinished();
});

final gameProvider = AsyncNotifierProvider<GameNotifier, ActiveGame?>(
  GameNotifier.new,
);

class GameNotifier extends AsyncNotifier<ActiveGame?> {
  GameRepository get _repo => ref.read(gameRepositoryProvider);

  /// Tail of the mutation queue. Every mutation waits for the one before it,
  /// so rapid taps are applied in order, each against the latest state, and
  /// never interleave.
  Future<void> _queue = Future<void>.value();

  Future<T> _serialized<T>(Future<T> Function() action) {
    final run = _queue.then((_) => action());
    // A failed mutation must not block the ones queued after it.
    _queue = run.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return run;
  }

  @override
  Future<ActiveGame?> build() {
    return _repo.loadActive();
  }

  /// Starts a new game. A game still in progress is ended first (and saved
  /// to recent games), or discarded if nothing was scored in it yet.
  Future<ActiveGame> startGame(List<String> rawNames) async {
    final names = <String>[];
    for (var i = 0; i < rawNames.length; i++) {
      final trimmed = rawNames[i].trim();
      names.add(trimmed.isEmpty ? 'Player ${i + 1}' : trimmed);
    }
    if (names.length < 2 || names.length > 6) {
      throw ArgumentError('Need 2–6 players');
    }
    return _serialized(() async {
      // Ask the database, not memory: state may still be loading, or hold a
      // finished game the winner screen is showing.
      final existing = await _repo.loadActive();
      if (existing != null) {
        if (existing.history.isEmpty) {
          await _repo.deleteGame(existing.id);
        } else {
          await _repo.endGame(existing.id);
        }
      }
      final game = await _repo.createGame(names);
      state = AsyncData(game);
      ref.invalidate(recentGamesProvider);
      return game;
    });
  }

  Future<void> addScore({
    required int playerSeat,
    required int points,
    String? word,
    String? tileMarks,
  }) {
    return _serialized(() async {
      final current = state.value;
      if (current == null || current.finished) {
        return;
      }
      final cleaned = word?.trim().toUpperCase();
      final game = await _repo.addTurn(
        gameId: current.id,
        playerSeat: playerSeat,
        points: points.clamp(
          -GameRepository.maxTurnPoints,
          GameRepository.maxTurnPoints,
        ),
        word: (cleaned == null || cleaned.isEmpty) ? null : cleaned,
        tileMarks: tileMarks,
      );
      state = AsyncData(game);
    });
  }

  Future<void> undo() {
    return _serialized(() async {
      final current = state.value;
      if (current == null || current.finished || current.history.isEmpty) {
        return;
      }
      final game = await _repo.undoLastTurn(current.id);
      state = AsyncData(game);
    });
  }

  Future<void> editTurn({
    required int turnId,
    required int points,
    String? word,
    String? tileMarks,
  }) {
    return _serialized(() async {
      final current = state.value;
      if (current == null || current.finished) {
        return;
      }
      final cleaned = word?.trim().toUpperCase();
      final game = await _repo.updateTurn(
        gameId: current.id,
        turnId: turnId,
        points: points.clamp(
          -GameRepository.maxTurnPoints,
          GameRepository.maxTurnPoints,
        ),
        word: (cleaned == null || cleaned.isEmpty) ? null : cleaned,
        tileMarks: tileMarks,
      );
      state = AsyncData(game);
    });
  }

  /// Ends the game, applying the leftover-tile [settlement] when given.
  Future<ActiveGame?> endGame({EndGameSettlement? settlement}) {
    return _serialized(() async {
      final current = state.value;
      if (current == null) {
        return null;
      }
      final game = await _repo.endGame(current.id, settlement: settlement);
      // Keep the finished game in memory so ScoreScreen doesn't race-redirect
      // home while we navigate to the winner page.
      state = AsyncData(game);
      ref.invalidate(recentGamesProvider);
      return game;
    });
  }

  Future<void> deleteRecent(String id) {
    return _serialized(() async {
      await _repo.deleteGame(id);
      ref.invalidate(recentGamesProvider);
      if (state.value?.id == id) {
        state = const AsyncData(null);
      }
    });
  }

  Future<void> clearActiveFromMemory() {
    return _serialized(() async {
      state = const AsyncData(null);
    });
  }
}
