import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:scrabble_companion/features/score_keeper/domain/game_models.dart';
import 'package:scrabble_companion/features/score_keeper/presentation/winner_screen.dart';

import '../support/pump_app.dart';

void main() {
  final started = DateTime(2026, 12, 6, 19);

  Future<void> pumpWinner(
    WidgetTester tester,
    ActiveGame game, {
    Size size = const Size(390, 844),
  }) async {
    await pumpSizedApp(
      tester,
      home: WinnerScreen(game: game),
      size: size,
    );
    await tester.pumpAndSettle();
  }

  GameTurn play(int seat, String name, int points, {int round = 1}) => GameTurn(
    playerSeat: seat,
    playerName: name,
    round: round,
    points: points,
  );

  GameTurn leftover(int seat, String name, int points) => GameTurn(
    playerSeat: seat,
    playerName: name,
    round: 2,
    points: points,
    kind: TurnKind.leftover,
  );

  ActiveGame finished({
    required List<GamePlayer> players,
    required List<GameTurn> history,
  }) {
    return ActiveGame(
      id: 'g-1',
      startedAt: started,
      endedAt: started.add(const Duration(minutes: 47)),
      finished: true,
      players: players,
      history: history,
    );
  }

  testWidgets('shows the winner, score, and stats', (tester) async {
    final game = finished(
      players: const [
        GamePlayer(seatIndex: 0, name: 'Ada', score: 30),
        GamePlayer(seatIndex: 1, name: 'Ben', score: 52),
      ],
      history: [play(0, 'Ada', 30), play(1, 'Ben', 52)],
    );

    await pumpWinner(tester, game);

    expect(find.text('WINNER'), findsOneWidget);
    expect(find.text('Ben'), findsOneWidget);
    expect(find.text('52 points'), findsOneWidget);
    expect(find.text('Highest turn'), findsOneWidget);
    expect(find.text('47 min'), findsOneWidget);
    expect(find.textContaining('TIE'), findsNothing);
  });

  testWidgets('shows a tie with every tied name', (tester) async {
    final game = finished(
      players: const [
        GamePlayer(seatIndex: 0, name: 'Ada', score: 40),
        GamePlayer(seatIndex: 1, name: 'Ben', score: 12),
        GamePlayer(seatIndex: 2, name: 'Cy', score: 40),
      ],
      history: [play(0, 'Ada', 40), play(1, 'Ben', 12), play(2, 'Cy', 40)],
    );

    await pumpWinner(tester, game);

    expect(find.text('IT’S A TIE'), findsOneWidget);
    expect(find.text('Ada & Cy'), findsOneWidget);
    expect(find.text('40 points each'), findsOneWidget);
    expect(find.text('WINNER'), findsNothing);
  });

  testWidgets('a final-score tie is won on the pre-adjustment score', (
    tester,
  ) async {
    // Ada went out and took Ben's 6 leftover points: 50 all, but Ben led
    // 56-44 before the adjustment, so Ben wins.
    final game = finished(
      players: const [
        GamePlayer(seatIndex: 0, name: 'Ada', score: 50),
        GamePlayer(seatIndex: 1, name: 'Ben', score: 50),
      ],
      history: [
        play(0, 'Ada', 44),
        play(1, 'Ben', 56),
        leftover(1, 'Ben', -6),
        leftover(0, 'Ada', 6),
      ],
    );

    await pumpWinner(tester, game);

    expect(find.text('WINNER'), findsOneWidget);
    expect(find.text('Ben'), findsOneWidget);
    expect(find.text('50 points'), findsOneWidget);
    expect(find.textContaining('before leftover tiles'), findsOneWidget);
  });

  testWidgets('a three-way tie lists everyone', (tester) async {
    final game = finished(
      players: const [
        GamePlayer(seatIndex: 0, name: 'Alexandria', score: 100),
        GamePlayer(seatIndex: 1, name: 'Bartholomew', score: 100),
        GamePlayer(seatIndex: 2, name: 'Constantine', score: 100),
      ],
      history: [
        play(0, 'Alexandria', 100),
        play(1, 'Bartholomew', 100),
        play(2, 'Constantine', 100),
      ],
    );

    await pumpWinner(tester, game);

    expect(find.text('IT’S A TIE'), findsOneWidget);
    expect(find.text('Alexandria, Bartholomew & Constantine'), findsOneWidget);
    expect(find.text('100 points each'), findsOneWidget);
  });

  testWidgets('buttons fit the narrowest phones', (tester) async {
    final game = finished(
      players: const [
        GamePlayer(seatIndex: 0, name: 'Ada', score: 30),
        GamePlayer(seatIndex: 1, name: 'Ben', score: 52),
      ],
      history: [play(0, 'Ada', 30), play(1, 'Ben', 52)],
    );
    final overflowed = await captureOverflows(
      tester,
      () => pumpWinner(tester, game, size: const Size(320, 640)),
    );
    expect(overflowed, isFalse);
    expect(find.text('New game'), findsOneWidget);
  });
}
