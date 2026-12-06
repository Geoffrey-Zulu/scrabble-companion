import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import 'package:scrabble_companion/core/providers.dart';
import 'package:scrabble_companion/core/services/haptics_service.dart';
import 'package:scrabble_companion/core/settings/app_settings.dart';
import 'package:scrabble_companion/core/settings/settings_notifier.dart';
import 'package:scrabble_companion/data/dictionary/lexicon.dart';
import 'package:scrabble_companion/data/dictionary/lexicon_loader.dart';
import 'package:scrabble_companion/data/dictionary/word_list_parser.dart';
import 'package:scrabble_companion/data/local/app_database.dart';
import 'package:scrabble_companion/features/dictionary/application/dictionary_controller.dart';

const _nwl = Lexicon(
  locale: DictionaryLocale.northAmerican,
  words: {'QI', 'QUIT', 'QUITE'},
  entries: {
    'QI': WordEntry(word: 'QI', definition: 'life force', partOfSpeech: 'n'),
  },
  sortedWords: ['QI', 'QUIT', 'QUITE'],
);

const _csw = Lexicon(
  locale: DictionaryLocale.british,
  words: {'QI', 'QIN', 'QUIT', 'QUITE'},
  entries: {
    'QIN': WordEntry(word: 'QIN', definition: 'a zither', partOfSpeech: 'n'),
  },
  sortedWords: ['QI', 'QIN', 'QUIT', 'QUITE'],
);

/// Serves fixture lexicons by locale, the way the real loader serves assets.
class _FixtureLoader extends LexiconLoader {
  @override
  Future<Lexicon> load(DictionaryLocale locale) async =>
      locale == DictionaryLocale.british ? _csw : _nwl;
}

void main() {
  ProviderContainer makeContainer(List<Override> overrides) {
    final db = AppDatabase(NativeDatabase.memory());
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        hapticsServiceProvider.overrideWithValue(
          HapticsService(isEnabled: () => false),
        ),
        ...overrides,
      ],
    );
    addTearDown(() async {
      container.dispose();
      await db.close();
    });
    container.listen(dictionaryControllerProvider, (_, _) {});
    return container;
  }

  test('check waits for a word list that is still loading', () async {
    final lexicon = Completer<Lexicon>();
    final container = makeContainer([
      lexiconProvider.overrideWith((ref) => lexicon.future),
    ]);
    final notifier = container.read(dictionaryControllerProvider.notifier);

    final pending = notifier.check('qi');
    await pumpEventQueue();
    expect(container.read(dictionaryControllerProvider).result, isNull);

    lexicon.complete(_nwl);
    await pending;

    final result = container.read(dictionaryControllerProvider).result!;
    expect(result.word, 'QI');
    expect(result.valid, isTrue);
    expect(result.senses.single.definition, 'life force');
    expect(result.senses.single.partOfSpeech, 'n');
  });

  test('suggestions typed during loading appear once it finishes', () async {
    final lexicon = Completer<Lexicon>();
    final container = makeContainer([
      lexiconProvider.overrideWith((ref) => lexicon.future),
    ]);

    container.read(dictionaryControllerProvider.notifier).setQuery('qu');
    await Future<void>.delayed(const Duration(milliseconds: 120));
    expect(container.read(dictionaryControllerProvider).suggestions, isEmpty);

    lexicon.complete(_nwl);
    await pumpEventQueue();

    expect(container.read(dictionaryControllerProvider).suggestions, [
      'QUIT',
      'QUITE',
    ]);
  });

  test('switching lexicon re-checks the shown word', () async {
    final container = makeContainer([
      lexiconLoaderProvider.overrideWithValue(_FixtureLoader()),
    ]);
    final notifier = container.read(dictionaryControllerProvider.notifier);

    await notifier.check('QIN');
    expect(container.read(dictionaryControllerProvider).result!.valid, isFalse);

    container
        .read(settingsProvider.notifier)
        .setDictionaryLocale(DictionaryLocale.british);
    await container.read(lexiconProvider.future);
    await pumpEventQueue();

    final result = container.read(dictionaryControllerProvider).result!;
    expect(result.word, 'QIN');
    expect(result.valid, isTrue);
    expect(result.senses.single.definition, 'a zither');
  });

  test('switching lexicon refreshes pending suggestions', () async {
    final container = makeContainer([
      lexiconLoaderProvider.overrideWithValue(_FixtureLoader()),
    ]);
    final notifier = container.read(dictionaryControllerProvider.notifier);
    await container.read(lexiconProvider.future);

    notifier.setQuery('QI');
    await Future<void>.delayed(const Duration(milliseconds: 120));
    expect(container.read(dictionaryControllerProvider).suggestions, isEmpty);

    container
        .read(settingsProvider.notifier)
        .setDictionaryLocale(DictionaryLocale.british);
    await container.read(lexiconProvider.future);
    await pumpEventQueue();

    expect(container.read(dictionaryControllerProvider).suggestions, ['QIN']);
  });
}
