import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:scrabble_companion/features/score_keeper/domain/game_models.dart';
import 'package:scrabble_companion/features/score_keeper/domain/tiles.dart';
import 'package:scrabble_companion/features/score_keeper/presentation/tile_tracker_sheet.dart';

import '../support/pump_app.dart';

void main() {
  final game = ActiveGame(
    id: 'g-1',
    startedAt: DateTime(2026, 12, 6),
    players: const [
      GamePlayer(seatIndex: 0, name: 'Ada', score: 22),
      GamePlayer(seatIndex: 1, name: 'Ben', score: 14),
    ],
    history: const [
      GameTurn(
        playerSeat: 0,
        playerName: 'Ada',
        round: 1,
        points: 22,
        word: 'QUIZ',
      ),
      GameTurn(
        playerSeat: 1,
        playerName: 'Ben',
        round: 1,
        points: 14,
        word: 'QUEEN',
        tileMarks: '__..?',
      ),
    ],
  );

  Future<void> openTracker(WidgetTester tester, {double textScale = 1}) async {
    await pumpSizedApp(
      tester,
      size: const Size(360, 640),
      textScale: textScale,
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () =>
                  showTileTrackerSheet(context, TileTracker.fromGame(game)),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  for (final scale in [1.0, 1.15, 1.495]) {
    testWidgets('letter counts fit their tiles at text scale $scale', (
      tester,
    ) async {
      final overflowed = await captureOverflows(
        tester,
        () => openTracker(tester, textScale: scale),
      );
      expect(overflowed, isFalse);
      expect(find.text('NOT ON THE BOARD'), findsOneWidget);

      // Each count stays inside its own tile instead of hanging over the
      // next row (Z was played in QUIZ, so it shows 0 left).
      final tile = find
          .ancestor(of: find.text('Z'), matching: find.byType(Container))
          .first;
      final tileRect = tester.getRect(tile);
      final countRect = tester.getRect(
        find.descendant(of: tile, matching: find.text('0')),
      );
      expect(countRect.top, greaterThanOrEqualTo(tileRect.top - 0.01));
      expect(countRect.bottom, lessThanOrEqualTo(tileRect.bottom + 0.01));
    });
  }
}
