import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:scrabble_companion/core/widgets/toast_controller.dart';
import 'package:scrabble_companion/features/home/application/recent_game_deletions.dart';
import 'package:scrabble_companion/features/score_keeper/application/game_notifier.dart';
import 'package:scrabble_companion/features/score_keeper/domain/game_models.dart';
import 'package:scrabble_companion/features/score_keeper/domain/recent_game_summary.dart';

class _FakeGames extends GameNotifier {
  _FakeGames({this.fail = false});

  final bool fail;
  final deleted = <String>[];

  @override
  Future<ActiveGame?> build() async => null;

  @override
  Future<void> deleteRecent(String id) async {
    if (fail) {
      throw StateError('disk full');
    }
    deleted.add(id);
  }
}

void main() {
  late _FakeGames games;
  late ProviderContainer container;

  ProviderContainer makeContainer({bool fail = false}) {
    games = _FakeGames(fail: fail);
    final c = ProviderContainer(
      overrides: [
        gameProvider.overrideWith(() => games),
        recentGamesProvider.overrideWith(
          (ref) async => const <RecentGameSummary>[],
        ),
      ],
    )..listen(recentGameDeletionsProvider, (_, _) {});
    addTearDown(c.dispose);
    return c;
  }

  Set<String> pending() => container.read(recentGameDeletionsProvider);
  RecentGameDeletions deletions() =>
      container.read(recentGameDeletionsProvider.notifier);

  test('Undo keeps the game', () async {
    container = makeContainer();
    deletions().delete('g-1');
    expect(pending(), {'g-1'});

    container.read(toastProvider.notifier).runAction();
    await pumpEventQueue();

    expect(pending(), isEmpty);
    expect(games.deleted, isEmpty);
  });

  test('the game is deleted once the toast expires', () async {
    container = makeContainer();
    deletions().delete('g-1');

    container.read(toastProvider.notifier).clear();
    await pumpEventQueue();

    expect(games.deleted, ['g-1']);
    expect(pending(), isEmpty);
  });

  test('a second delete commits the first one', () async {
    container = makeContainer();
    deletions()
      ..delete('g-1')
      ..delete('g-2');
    await pumpEventQueue();

    expect(games.deleted, ['g-1']);
    expect(pending(), {'g-2'});
  });

  test('a failed delete restores the row and says so', () async {
    final reported = <FlutterErrorDetails>[];
    final previous = FlutterError.onError;
    FlutterError.onError = reported.add;
    addTearDown(() => FlutterError.onError = previous);
    container = makeContainer(fail: true);

    deletions().delete('g-1');
    container.read(toastProvider.notifier).clear();
    await pumpEventQueue();

    expect(pending(), isEmpty);
    expect(container.read(toastProvider)?.text, 'Couldn’t delete game');
    expect(reported.single.exception, isStateError);
  });
}
