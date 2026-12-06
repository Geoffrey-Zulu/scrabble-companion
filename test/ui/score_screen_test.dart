import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:scrabble_companion/features/score_keeper/application/game_notifier.dart';
import 'package:scrabble_companion/features/score_keeper/domain/game_models.dart';
import 'package:scrabble_companion/features/score_keeper/domain/tiles.dart';
import 'package:scrabble_companion/features/score_keeper/presentation/score_screen.dart';

import '../support/pump_app.dart';

/// Serves a fixed game and records end-game calls instead of touching the
/// database.
class FixedGameNotifier extends GameNotifier {
  FixedGameNotifier(this.game);

  final ActiveGame game;
  EndGameSettlement? endedWith;

  @override
  Future<ActiveGame?> build() async => game;

  @override
  Future<ActiveGame?> endGame({EndGameSettlement? settlement}) async {
    endedWith = settlement;
    return null; // Stay on the screen; navigation is covered elsewhere.
  }
}

class _BrokenGameNotifier extends GameNotifier {
  @override
  Future<ActiveGame?> build() async => throw StateError('disk on fire');
}

void main() {
  final game = ActiveGame(
    id: 'g-1',
    startedAt: DateTime(2026, 12, 6),
    players: const [
      GamePlayer(seatIndex: 0, name: 'Ada', score: 22, dbId: 1),
      GamePlayer(seatIndex: 1, name: 'Ben', score: 14, dbId: 2),
    ],
    history: const [
      GameTurn(
        playerSeat: 0,
        playerName: 'Ada',
        round: 1,
        points: 22,
        word: 'QUIZ',
        dbId: 1,
      ),
      GameTurn(
        playerSeat: 1,
        playerName: 'Ben',
        round: 1,
        points: 14,
        word: 'QUEEN',
        tileMarks: '__..?',
        dbId: 2,
      ),
    ],
  );

  late FixedGameNotifier notifier;

  Future<void> pumpScore(
    WidgetTester tester, {
    Size? size,
    double textScale = 1,
  }) async {
    notifier = FixedGameNotifier(game);
    await pumpSizedApp(
      tester,
      size: size ?? const Size(390, 844),
      textScale: textScale,
      home: const ScoreScreen(),
      createGameNotifier: () => notifier,
    );
    await tester.pumpAndSettle();
  }

  testWidgets('shows the blanks and tiles left in the bag', (tester) async {
    await pumpScore(tester);

    expect(find.text('BLANKS'), findsOneWidget);
    expect(find.text('N'), findsOneWidget, reason: 'played blank shows N');
    expect(find.text('?'), findsOneWidget, reason: 'one blank still unplayed');
    // 100 tiles - 4 (QUIZ) - 3 (E, E, blank) - 14 on racks.
    expect(find.text('79 in bag'), findsOneWidget);
    expect(find.text('Ben · QUEEN'), findsOneWidget);
  });

  testWidgets('tiles card opens the tracker', (tester) async {
    await pumpScore(tester);

    await tester.tap(find.text('79 in bag'));
    await tester.pumpAndSettle();

    expect(find.text('NOT ON THE BOARD'), findsOneWidget);
    expect(find.text('Not played yet'), findsOneWidget);
    expect(find.text('Ben · QUEEN'), findsNWidgets(2));
  });

  /// The confirm button inside the open end-game sheet (the screen's own
  /// "End game" button sits under the barrier).
  Finder sheetEndGameButton() => find.descendant(
    of: find.byType(BottomSheet),
    matching: find.widgetWithText(FilledButton, 'End game'),
  );

  testWidgets('End game asks about racks before finishing', (tester) async {
    await pumpScore(tester);

    await tester.tap(find.text('End game'));
    await tester.pumpAndSettle();
    expect(find.text('WHO WENT OUT?'), findsOneWidget);
    // Button, sheet title and confirm all use the same name.
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('End game'),
      ),
      findsNWidgets(2),
    );

    // The "who went out" chip (the name also labels a tile and a rack row).
    await tester.tap(find.widgetWithText(InkWell, 'Ada'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'VK');
    await tester.pump();
    await tester.tap(sheetEndGameButton());
    await tester.pumpAndSettle();

    expect(notifier.endedWith?.adjustments, {1: -9, 0: 9});
  });

  testWidgets('closing the finish sheet keeps the game going', (tester) async {
    await pumpScore(tester);

    await tester.tap(find.text('End game'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();

    expect(notifier.endedWith, isNull);
    expect(find.text('End game'), findsOneWidget);
  });

  testWidgets('the leader trophy is announced', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpScore(tester);
    expect(find.bySemanticsLabel(RegExp('Leader')), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('editing a turn names whose turn it is', (tester) async {
    await pumpScore(tester);
    await tester.tap(find.text('Ben · QUEEN'));
    await tester.pumpAndSettle();
    expect(find.text("Edit Ben's turn"), findsOneWidget);
    expect(find.text('Save'), findsOneWidget);
  });

  testWidgets('player Add buttons are at least 44 px tall', (tester) async {
    await pumpScore(tester, size: const Size(360, 640));
    final buttons = find.ancestor(
      of: find.text('Add'),
      matching: find.byType(InkWell),
    );
    expect(buttons, findsNWidgets(2));
    for (final element in buttons.evaluate()) {
      final size = (element.renderObject! as RenderBox).size;
      expect(size.height, greaterThanOrEqualTo(44));
    }
  });

  testWidgets('a load error explains itself and offers a way home', (
    tester,
  ) async {
    await pumpSizedApp(
      tester,
      home: const ScoreScreen(),
      createGameNotifier: _BrokenGameNotifier.new,
    );
    await tester.pumpAndSettle();

    expect(find.text('Couldn’t load this game'), findsOneWidget);
    expect(find.text('Back to Home'), findsOneWidget);
    expect(find.textContaining('disk on fire'), findsNothing);
  });

  testWidgets('score screen fits a short phone without overflow', (
    tester,
  ) async {
    final overflowed = await captureOverflows(
      tester,
      () => pumpScore(tester, size: const Size(360, 640)),
    );
    expect(overflowed, isFalse);
  });

  testWidgets('score screen survives the largest text size', (tester) async {
    final overflowed = await captureOverflows(
      tester,
      () => pumpScore(tester, size: const Size(360, 640), textScale: 1.3),
    );
    expect(overflowed, isFalse);
  });

  ActiveGame gameWithPlayers(int count) => ActiveGame(
    id: 'g-$count',
    startedAt: DateTime(2026, 12, 6),
    players: [
      for (var i = 0; i < count; i++)
        // Three-digit scores are the widest a tile normally has to show.
        GamePlayer(
          seatIndex: i,
          name: 'Player ${i + 1}',
          score: 388 - i,
          dbId: i + 1,
        ),
    ],
  );

  for (final players in [2, 6]) {
    for (final scale in [1.0, 1.15, 1.495]) {
      testWidgets('$players player tiles fit 360x640 at text scale $scale', (
        tester,
      ) async {
        final overflowed = await captureOverflows(tester, () async {
          notifier = FixedGameNotifier(gameWithPlayers(players));
          await pumpSizedApp(
            tester,
            size: const Size(360, 640),
            textScale: scale,
            home: const ScoreScreen(),
            createGameNotifier: () => notifier,
          );
          await tester.pumpAndSettle();
        });
        expect(overflowed, isFalse);

        // Scores stay on one line, inside their tile.
        for (var i = 0; i < players; i++) {
          final score = find.text('${388 - i}');
          final tile = find
              .ancestor(of: score, matching: find.byType(DecoratedBox))
              .first;
          final scoreRect = tester.getRect(score);
          final tileRect = tester.getRect(tile);
          expect(scoreRect.left, greaterThanOrEqualTo(tileRect.left));
          expect(scoreRect.right, lessThanOrEqualTo(tileRect.right));
          final paragraph = tester.renderObject<RenderParagraph>(score);
          final lineHeight = paragraph.getFullHeightForCaret(
            const TextPosition(offset: 0),
          );
          expect(
            paragraph.size.height,
            lessThan(lineHeight * 1.5),
            reason: 'score ${388 - i} wrapped',
          );
        }
      });
    }
  }
}
