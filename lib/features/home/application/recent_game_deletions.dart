import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/toast_controller.dart';
import '../../score_keeper/application/game_notifier.dart';

/// Ids of recent games deleted on screen but still waiting out their Undo
/// window. Home hides them; the database row goes only when the "Game
/// deleted" toast expires without Undo.
final recentGameDeletionsProvider =
    NotifierProvider<RecentGameDeletions, Set<String>>(RecentGameDeletions.new);

class RecentGameDeletions extends Notifier<Set<String>> {
  static const undoWindow = ToastNotifier.actionDuration;

  @override
  Set<String> build() => const <String>{};

  /// Hides game [id] now and offers Undo; deletes it for real when the toast
  /// expires (times out or is replaced) without Undo being pressed.
  void delete(String id) {
    if (state.contains(id)) {
      return;
    }
    state = {...state, id};
    ref
        .read(toastProvider.notifier)
        .show(
          'Game deleted',
          duration: undoWindow,
          action: ToastAction(label: 'Undo', onPressed: () => undo(id)),
          onExpired: () => unawaited(_commit(id)),
        );
  }

  /// Brings game [id] back if its deletion hasn't been committed yet.
  void undo(String id) {
    if (!ref.mounted || !state.contains(id)) {
      return;
    }
    state = {...state}..remove(id);
  }

  Future<void> _commit(String id) async {
    if (!ref.mounted || !state.contains(id)) {
      return;
    }
    try {
      await ref.read(gameProvider.notifier).deleteRecent(id);
    } on Object catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'recent games',
          context: ErrorDescription('while deleting game $id'),
        ),
      );
      if (ref.mounted) {
        ref.read(toastProvider.notifier).show('Couldn’t delete game');
        // Un-hide it: the game is still there.
        state = {...state}..remove(id);
      }
      return;
    }
    // Keep it hidden until the refreshed list (without it) has loaded, so the
    // row doesn't flash back in between.
    try {
      await ref.read(recentGamesProvider.future);
    } on Object {
      // The list shows its own error state; nothing more to do here.
    }
    if (ref.mounted) {
      state = {...state}..remove(id);
    }
  }
}
