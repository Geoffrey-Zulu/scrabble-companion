import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:scrabble_companion/core/providers.dart';
import 'package:scrabble_companion/core/settings/app_settings.dart';
import 'package:scrabble_companion/data/dictionary/lexicon.dart';
import 'package:scrabble_companion/data/dictionary/word_list_parser.dart';
import 'package:scrabble_companion/features/score_keeper/domain/game_models.dart';
import 'package:scrabble_companion/features/score_keeper/presentation/add_score_sheet.dart';
import 'package:scrabble_companion/features/score_keeper/presentation/tile_marker.dart';

import '../support/pump_app.dart';

void main() {
  const player = GamePlayer(seatIndex: 0, name: 'Ada', score: 12);

  const testLexicon = Lexicon(
    locale: DictionaryLocale.northAmerican,
    words: {'CAT', 'QUIZ'},
    entries: <String, WordEntry>{},
    sortedWords: ['CAT', 'QUIZ'],
  );

  ScoreEntry? lastEntry;

  Future<void> openSheet(
    WidgetTester tester, {
    Size size = const Size(390, 700),
    double keyboardInset = 0,
    int? initialPoints,
    String? initialWord,
    String? initialTileMarks,
    int blanksAvailable = 2,
    String submitLabel = 'Add score',
    String? titleOverride,
  }) async {
    lastEntry = null;
    await pumpSizedApp(
      tester,
      size: size,
      // Applied above the navigator, so the sheet route really sees it.
      viewInsets: EdgeInsets.only(bottom: keyboardInset),
      overrides: [lexiconProvider.overrideWith((ref) async => testLexicon)],
      home: Scaffold(
        body: Builder(
          builder: (context) {
            return Center(
              child: TextButton(
                onPressed: () async {
                  lastEntry = await showAddScoreSheet(
                    context: context,
                    player: player,
                    round: 2,
                    initialPoints: initialPoints,
                    initialWord: initialWord,
                    initialTileMarks: initialTileMarks,
                    blanksAvailable: blanksAvailable,
                    submitLabel: submitLabel,
                    titleOverride: titleOverride,
                  );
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
  }

  testWidgets('add score sheet does not overflow with keyboard inset', (
    tester,
  ) async {
    final overflowed = await captureOverflows(tester, () async {
      await openSheet(tester, size: const Size(360, 640), keyboardInset: 280);
      await tester.enterText(find.byType(TextField), 'WORD');
      await tester.pumpAndSettle();
    });
    expect(overflowed, isFalse);
    expect(find.text("Ada's turn"), findsOneWidget);
    expect(find.text('Optional word'), findsOneWidget);
    expect(find.text('+ Add'), findsOneWidget);
    expect(find.text('− Subtract'), findsOneWidget);
  });

  testWidgets('edit mode seeds points and word', (tester) async {
    await openSheet(
      tester,
      initialPoints: 18,
      initialWord: 'CAT',
      submitLabel: 'Save',
      titleOverride: "Edit Ada's turn",
    );

    expect(find.text("Edit Ada's turn"), findsOneWidget);
    expect(find.text('18'), findsOneWidget);
    expect(find.text('CAT'), findsOneWidget);
    expect(find.text('Save'), findsOneWidget);
  });

  testWidgets('subtract mode submits negative points', (tester) async {
    ScoreEntry? result;
    await pumpSizedApp(
      tester,
      overrides: [lexiconProvider.overrideWith((ref) async => testLexicon)],
      home: Scaffold(
        body: Builder(
          builder: (context) {
            return Center(
              child: TextButton(
                onPressed: () async {
                  result = await showAddScoreSheet(
                    context: context,
                    player: player,
                    round: 1,
                  );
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

    await tester.tap(find.text('− Subtract'));
    await tester.pump();
    await tester.tap(find.text('1'));
    await tester.pump();
    await tester.tap(find.text('2'));
    await tester.pump();
    expect(find.text('-12'), findsOneWidget);

    await tester.tap(find.text('Add score'));
    await tester.pumpAndSettle();
    expect(result?.points, -12);
  });

  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pump();
    await tester.tap(finder);
    await tester.pump();
  }

  /// The keypad key labelled [label] (its tappable surface).
  Finder keypadKey(String label) =>
      find.ancestor(of: find.text(label), matching: find.byType(InkWell)).first;

  testWidgets('taps on the sheet content never throw the entry away', (
    tester,
  ) async {
    await openSheet(tester);
    await tester.tap(find.text('4'));
    await tester.tap(find.text('7'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'QUEEN');
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text('N')); // Marked as a blank.

    // The big readout.
    await tapVisible(tester, find.text('47'));
    await tester.pumpAndSettle();
    expect(find.text("Ada's turn"), findsOneWidget);

    // The title and the gap between two keypad rows (9 above ⌫).
    await tester.tap(find.text("Ada's turn"));
    await tester.pumpAndSettle();
    await tester.ensureVisible(keypadKey('⌫'));
    await tester.pumpAndSettle();
    final above = tester.getRect(keypadKey('9'));
    final below = tester.getRect(keypadKey('⌫'));
    expect(below.top - above.bottom, greaterThan(4), reason: 'a real gap');
    await tester.tapAt(Offset(below.center.dx, (above.bottom + below.top) / 2));
    await tester.pumpAndSettle();
    expect(find.text("Ada's turn"), findsOneWidget);

    // Nothing was lost.
    expect(find.text('47'), findsOneWidget);
    await tester.tap(find.text('Add score'));
    await tester.pumpAndSettle();
    expect(lastEntry?.points, 47);
    expect(lastEntry?.word, 'QUEEN');
    expect(lastEntry?.tileMarks, '....?');
  });

  testWidgets('the barrier still dismisses the sheet', (tester) async {
    await openSheet(tester);
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(find.text("Ada's turn"), findsNothing);
    expect(lastEntry, isNull);
  });

  testWidgets('static sheet text is not announced as a button', (tester) async {
    final semantics = tester.ensureSemantics();
    await openSheet(tester);
    for (final text in ["Ada's turn", 'Round 2']) {
      expect(
        tester.getSemantics(find.text(text)),
        isNot(isSemantics(hasTapAction: true)),
        reason: text,
      );
    }
    semantics.dispose();
  });

  testWidgets('sign and mark chips are at least 44 px tall', (tester) async {
    await openSheet(tester, size: const Size(360, 640));
    await tester.enterText(find.byType(TextField), 'CAT');
    await tester.pumpAndSettle();
    for (final label in ['+ Add', '− Subtract', 'Blank', 'On board']) {
      final chip = find
          .ancestor(of: find.text(label), matching: find.byType(InkWell))
          .first;
      expect(
        tester.getSize(chip).height,
        greaterThanOrEqualTo(44),
        reason: label,
      );
    }
  });

  /// Hit box of the letter tile announced as [label].
  Size letterHitBox(WidgetTester tester, String label) =>
      tester.getSize(find.bySemanticsLabel(label));

  testWidgets('short words get full 44 px letter targets', (tester) async {
    final semantics = tester.ensureSemantics();
    await openSheet(tester, size: const Size(360, 640));
    await tester.enterText(find.byType(TextField), 'QUIZ');
    await tester.pumpAndSettle();
    final box = letterHitBox(tester, 'Q, tile');
    expect(box.width, greaterThanOrEqualTo(44));
    expect(box.height, greaterThanOrEqualTo(44));

    // A tap in the margin around the drawn tile still marks it.
    final hit = tester.getRect(find.bySemanticsLabel('Q, tile'));
    await tester.tapAt(hit.topLeft + const Offset(1, 1));
    await tester.pump();
    expect(find.bySemanticsLabel('Q, blank'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('a 15-letter word fits two rows on a 360 px phone', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final overflowed = await captureOverflows(tester, () async {
      await openSheet(tester, size: const Size(360, 640));
      await tester.enterText(find.byType(TextField), 'ABCDEFGHIJKLMNO');
      await tester.pumpAndSettle();
    });
    expect(overflowed, isFalse);
    final tops = <double>{
      for (final letter in 'ABCDEFGHIJKLMNO'.split(''))
        tester.getRect(find.bySemanticsLabel('$letter, tile')).top,
    };
    expect(tops, hasLength(2));
    expect(letterHitBox(tester, 'A, tile').height, greaterThanOrEqualTo(44));
    semantics.dispose();
  });

  test('letter hit width balances rows up to 44 px', () {
    // 312 px is the sheet content width on a 360 px phone.
    expect(letterHitWidth(letters: 4, maxWidth: 312), 44);
    expect(letterHitWidth(letters: 7, maxWidth: 312), 44);
    expect(letterHitWidth(letters: 8, maxWidth: 312), 39);
    expect(letterHitWidth(letters: 9, maxWidth: 312), 44);
    expect(letterHitWidth(letters: 15, maxWidth: 312), 39);
  });

  testWidgets('check word shows validity for lexicon entry', (tester) async {
    await openSheet(tester);
    await tester.enterText(find.byType(TextField), 'CAT');
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Check word'));
    await tester.pumpAndSettle();
    expect(find.text('CAT is valid'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'ZZZZ');
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Check word'));
    await tester.pumpAndSettle();
    expect(find.text('ZZZZ is not valid'), findsOneWidget);
  });

  testWidgets('marking a blank and a board letter is returned with the score', (
    tester,
  ) async {
    await openSheet(tester);
    await tester.enterText(find.byType(TextField), 'QUEEN');
    await tester.pumpAndSettle();

    // Blank mode is the default: the N was played with a blank.
    await tapVisible(tester, find.text('N'));
    await tapVisible(tester, find.text('On board'));
    await tapVisible(tester, find.text('U'));
    await tapVisible(tester, find.text('2'));
    await tapVisible(tester, find.text('6'));

    await tester.tap(find.text('Add score'));
    await tester.pumpAndSettle();
    expect(lastEntry?.points, 26);
    expect(lastEntry?.word, 'QUEEN');
    expect(lastEntry?.tileMarks, '._..?');
  });

  testWidgets('tapping a marked letter again clears it', (tester) async {
    await openSheet(tester);
    await tester.enterText(find.byType(TextField), 'CAT');
    await tester.pumpAndSettle();

    await tapVisible(tester, find.text('T'));
    await tapVisible(tester, find.text('T'));

    await tester.tap(find.text('Add score'));
    await tester.pumpAndSettle();
    expect(lastEntry?.word, 'CAT');
    expect(lastEntry?.tileMarks, isNull);
  });

  testWidgets('no blank can be marked once both are on the board', (
    tester,
  ) async {
    await openSheet(tester, blanksAvailable: 0);
    // (Avoid C: the keypad's clear key is also labelled "C".)
    await tester.enterText(find.byType(TextField), 'DOG');
    await tester.pumpAndSettle();
    expect(find.text('Both blanks are already on the board.'), findsOneWidget);

    // A tap on a disabled tile does nothing - and must not close the sheet.
    await tapVisible(tester, find.text('D'));
    expect(find.text("Ada's turn"), findsOneWidget);

    await tester.tap(find.text('Add score'));
    await tester.pumpAndSettle();
    expect(lastEntry?.tileMarks, isNull);
  });

  testWidgets('editing restores saved marks', (tester) async {
    final semantics = tester.ensureSemantics();
    await openSheet(
      tester,
      initialPoints: 5,
      initialWord: 'CAT',
      initialTileMarks: '_.?',
      submitLabel: 'Save',
    );

    expect(find.bySemanticsLabel('C, already on board'), findsOneWidget);
    expect(find.bySemanticsLabel('A, tile'), findsOneWidget);
    expect(find.bySemanticsLabel('T, blank'), findsOneWidget);

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(lastEntry?.tileMarks, '_.?');
    semantics.dispose();
  });

  testWidgets('changing the word keeps marks on unchanged letters', (
    tester,
  ) async {
    await openSheet(tester, initialWord: 'CAT', initialTileMarks: '..?');
    await tester.enterText(find.byType(TextField), 'CATS');
    await tester.pumpAndSettle();

    await tester.tap(find.text('Add score'));
    await tester.pumpAndSettle();
    expect(lastEntry?.word, 'CATS');
    expect(lastEntry?.tileMarks, '..?.');
  });
}
