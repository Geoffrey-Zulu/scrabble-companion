import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:scrabble_companion/core/providers.dart';
import 'package:scrabble_companion/core/settings/app_settings.dart';
import 'package:scrabble_companion/core/widgets/toast_controller.dart';
import 'package:scrabble_companion/data/dictionary/lexicon.dart';
import 'package:scrabble_companion/data/dictionary/word_list_parser.dart';
import 'package:scrabble_companion/features/dictionary/application/dictionary_controller.dart';
import 'package:scrabble_companion/features/dictionary/presentation/dictionary_screen.dart';

import '../support/pump_app.dart';

class _UiOnlyDictionaryController extends DictionaryController {
  _UiOnlyDictionaryController([this.seed = const DictionaryUiState()]);

  final DictionaryUiState seed;

  @override
  DictionaryUiState build() => seed;
}

void main() {
  const emptyLexicon = Lexicon(
    locale: DictionaryLocale.northAmerican,
    words: {'QI'},
    entries: {},
    sortedWords: ['QI'],
  );

  Future<void> pumpDictionary(
    WidgetTester tester, {
    DictionaryUiState seed = const DictionaryUiState(),
    Size size = const Size(390, 844),
  }) async {
    await pumpSizedApp(
      tester,
      home: const DictionaryScreen(),
      size: size,
      overrides: [
        dictionaryControllerProvider.overrideWith(
          () => _UiOnlyDictionaryController(seed),
        ),
        lexiconProvider.overrideWith((ref) async => emptyLexicon),
      ],
    );
    await tester.pump();
  }

  const boundResult = WordLookupResult(
    word: 'BOUND',
    valid: true,
    points: 8,
    senses: [
      WordSense(partOfSpeech: 'v', definition: 'to tie', formOf: 'BIND'),
      WordSense(partOfSpeech: 'v', definition: 'to leap'),
    ],
  );

  testWidgets('dictionary shows checker chrome', (tester) async {
    await pumpDictionary(tester);

    expect(find.text('Word Checker'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('1 words · NWL2023'), findsOneWidget);
  });

  testWidgets('dictionary does not overflow on short viewport', (tester) async {
    final overflowed = await captureOverflows(tester, () async {
      await pumpDictionary(tester, size: const Size(320, 568));
    });
    expect(overflowed, isFalse);
  });

  testWidgets('result card lists each sense with its part of speech', (
    tester,
  ) async {
    await pumpDictionary(
      tester,
      seed: const DictionaryUiState(query: 'BOUND', result: boundResult),
    );

    expect(find.text('8 points'), findsOneWidget);
    expect(find.text('form of BIND'), findsOneWidget);
    expect(find.text('verb  to tie'), findsOneWidget);
    expect(find.text('verb  to leap'), findsOneWidget);
  });

  testWidgets('copy word puts it on the clipboard and shows a toast', (
    tester,
  ) async {
    final clipboard = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboard.add((call.arguments as Map<Object?, Object?>)['text']);
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );

    await pumpDictionary(
      tester,
      seed: const DictionaryUiState(query: 'BOUND', result: boundResult),
    );
    expect(find.byIcon(Icons.ios_share_outlined), findsNothing);

    await tester.tap(find.byIcon(Icons.content_copy_outlined));
    await tester.pump();

    expect(clipboard, ['BOUND']);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(DictionaryScreen)),
    );
    expect(container.read(toastProvider)?.text, 'Copied BOUND');
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('recent words announce whether they are valid', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpDictionary(
      tester,
      seed: const DictionaryUiState(
        recent: [
          RecentWord(word: 'QI', valid: true),
          RecentWord(word: 'QIN', valid: false),
        ],
      ),
    );

    expect(find.bySemanticsLabel(RegExp('Not valid')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Valid')), findsOneWidget);
    semantics.dispose();
  });
}
