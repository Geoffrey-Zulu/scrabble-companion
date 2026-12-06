import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:scrabble_companion/features/score_keeper/domain/game_models.dart';
import 'package:scrabble_companion/features/score_keeper/presentation/new_game_sheet.dart';

import '../support/pump_app.dart';

class _RecordingGameNotifier extends TestGameNotifier {
  List<String>? lastNames;

  @override
  Future<ActiveGame> startGame(List<String> rawNames) async {
    lastNames = rawNames;
    final names = <String>[];
    for (var i = 0; i < rawNames.length; i++) {
      final trimmed = rawNames[i].trim();
      names.add(trimmed.isEmpty ? 'Player ${i + 1}' : trimmed);
    }
    final game = ActiveGame(
      id: 'test-game',
      startedAt: DateTime(2026),
      players: [
        for (var i = 0; i < names.length; i++)
          GamePlayer(seatIndex: i, name: names[i]),
      ],
    );
    state = AsyncData(game);
    return game;
  }
}

void main() {
  bool? started;

  /// Opens the sheet the way the app does, through showNewGameSheet (and so
  /// showScBottomSheet).
  Future<_RecordingGameNotifier> pumpSheet(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    double keyboardInset = 0,
  }) async {
    started = null;
    final notifier = _RecordingGameNotifier();
    await pumpSizedApp(
      tester,
      size: size,
      viewInsets: EdgeInsets.only(bottom: keyboardInset),
      createGameNotifier: () => notifier,
      home: Scaffold(
        body: Consumer(
          builder: (context, ref, _) {
            return Center(
              child: TextButton(
                onPressed: () async {
                  started = await showNewGameSheet(context, ref);
                },
                child: const Text('Open'),
              ),
            );
          },
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    return notifier;
  }

  testWidgets('new game sheet starts with two player fields', (tester) async {
    await pumpSheet(tester);
    expect(find.text('New game'), findsOneWidget);
    expect(find.text('2 players · 2–6'), findsOneWidget);
    expect(find.byType(TextField), findsNWidgets(2));
  });

  testWidgets('adding players up to 6 does not overflow short screens', (
    tester,
  ) async {
    final overflowed = await captureOverflows(tester, () async {
      await pumpSheet(tester, size: const Size(320, 568));

      for (var i = 0; i < 4; i++) {
        await tester.tap(find.byKey(const Key('add-player')));
        await tester.pumpAndSettle();
      }

      expect(find.text('6 players · 2–6'), findsOneWidget);
      // Off-stage list children are fine — proves the list scrolls instead of overflowing.
      expect(find.byType(TextField, skipOffstage: false), findsNWidgets(6));
      expect(find.byKey(const Key('add-player')), findsNothing);

      // Scroll the player list — still no overflow.
      await tester.drag(find.byType(ListView).first, const Offset(0, -120));
      await tester.pumpAndSettle();
    });

    expect(overflowed, isFalse);
  });

  testWidgets('add player focuses the new text field', (tester) async {
    await pumpSheet(tester);

    await tester.tap(find.byKey(const Key('add-player')));
    await tester.pumpAndSettle();

    expect(find.byType(TextField), findsNWidgets(3));
    final third = tester.widget<TextField>(
      find.byKey(const ValueKey('player-field-2')),
    );
    expect(third.focusNode?.hasFocus, isTrue);
  });

  testWidgets('remove player keeps at least two fields', (tester) async {
    await pumpSheet(tester);

    await tester.tap(find.byKey(const Key('add-player')));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNWidgets(3));
    expect(find.byTooltip('Remove player'), findsNWidgets(3));

    await tester.tap(find.byTooltip('Remove player').first);
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNWidgets(2));
    // At minimum 2, remove buttons hidden.
    expect(find.byTooltip('Remove player'), findsNothing);
  });

  testWidgets('start game uses blank defaults as Player N', (tester) async {
    final notifier = await pumpSheet(tester);

    await tester.tap(find.text('Start game'));
    await tester.pumpAndSettle();

    expect(notifier.lastNames, ['', '']);
    // Sheet dismissed after start, reporting the game started.
    expect(find.text('New game'), findsNothing);
    expect(started, isTrue);
  });

  testWidgets('dismissing the sheet reports no game started', (tester) async {
    final notifier = await pumpSheet(tester);
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(find.text('New game'), findsNothing);
    expect(started, isFalse);
    expect(notifier.lastNames, isNull);
  });

  testWidgets('six players fit a small phone with the keyboard open', (
    tester,
  ) async {
    final overflowed = await captureOverflows(tester, () async {
      await pumpSheet(tester, size: const Size(360, 640), keyboardInset: 280);
      for (var i = 0; i < 4; i++) {
        await tester.tap(find.byKey(const Key('add-player')));
        await tester.pumpAndSettle();
      }
    });
    expect(overflowed, isFalse);
    // The sheet sits above the keyboard.
    expect(
      tester.getRect(find.text('Start game')).bottom,
      lessThanOrEqualTo(640 - 280),
    );
  });
}
