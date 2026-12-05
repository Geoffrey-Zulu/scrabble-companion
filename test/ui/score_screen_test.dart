import 'package:flutter/material.dart';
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

  testWidgets('End Game asks about racks before finishing', (tester) async {
    await pumpScore(tester);

    await tester.tap(find.text('End Game'));
    await tester.pumpAndSettle();
    expect(find.text('WHO WENT OUT?'), findsOneWidget);

    // The "who went out" chip (the name also labels a tile and a rack row).
    await tester.tap(find.widgetWithText(InkWell, 'Ada'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'VK');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Finish game'));
    await tester.pumpAndSettle();

    expect(notifier.endedWith?.adjustments, {1: -9, 0: 9});
  });

  testWidgets('closing the finish sheet keeps the game going', (tester) async {
    await pumpScore(tester);

    await tester.tap(find.text('End Game'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();

    expect(notifier.endedWith, isNull);
    expect(find.text('End Game'), findsOneWidget);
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
}
