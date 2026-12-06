import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:scrabble_companion/core/settings/app_settings.dart';
import 'package:scrabble_companion/data/dictionary/lexicon.dart';
import 'package:scrabble_companion/data/dictionary/lexicon_loader.dart';
import 'package:scrabble_companion/data/dictionary/word_list_parser.dart';

/// Serves in-memory text as assets and counts how often each is read.
class _FakeBundle extends CachingAssetBundle {
  _FakeBundle(this.files);

  final Map<String, String> files;
  final loads = <String, int>{};

  @override
  Future<ByteData> load(String key) async {
    loads[key] = (loads[key] ?? 0) + 1;
    final text = files[key];
    if (text == null) {
      throw Exception('missing $key');
    }
    return ByteData.sublistView(utf8.encode(text));
  }

  @override
  Future<String> loadString(String key, {bool cache = true}) {
    throw StateError('word lists must not go through the string cache');
  }
}

void main() {
  group('WordListParser', () {
    test('parses NWL primary lines', () {
      final entry = WordListParser.parsePrimaryLine(
        'QI The circulating life force [n QIS]',
      );
      expect(entry, isNotNull);
      expect(entry!.word, 'QI');
      expect(entry.definition, contains('circulating'));
      expect(entry.partOfSpeech, 'n');
    });

    test('skips comments and blanks', () {
      expect(WordListParser.parsePrimaryLine('# license'), isNull);
      expect(WordListParser.parsePrimaryLine(''), isNull);
      expect(WordListParser.parsePrimaryLine('\r'), isNull);
    });

    test('humanizes cross references', () {
      final entry = WordListParser.parsePrimaryLine(
        'AD an {advertisement=n} [n ADS]',
      );
      expect(entry!.definition, 'an advertisement');
    });

    test('splits multi-sense lines, each with its own part of speech', () {
      final entry = WordListParser.parsePrimaryLine(
        'DO the first tone of the diatonic musical scale [n DOS] / to begin '
        'and carry through to completion [v DID, DIDST, DOES, DOING]\r',
      )!;
      expect(entry.senses.map((s) => s.partOfSpeech), ['n', 'v']);
      expect(entry.senses.map((s) => s.definition), [
        'the first tone of the diatonic musical scale',
        'to begin and carry through to completion',
      ]);
      expect(entry.partOfSpeech, 'n');
    });

    test('drops run-on derived words after the bracket', () {
      final entry = WordListParser.parsePrimaryLine(
        'ABASE to lower in rank [v ABASED, ABASES, ABASING] : ABASEDLY [adv], '
        'ABASER [n]',
      )!;
      final sense = entry.senses.single;
      expect(sense.partOfSpeech, 'v');
      expect(sense.definition, 'to lower in rank');
    });

    test('reads bare and inline cross-references', () {
      final bare = WordListParser.parsePrimaryLine('AAHED <aah=v> [v]')!;
      expect(bare.senses.single.formOf, 'AAH');
      expect(bare.senses.single.rootPartOfSpeech, 'v');
      expect(bare.senses.single.hasDefinition, isFalse);

      final inline = WordListParser.parsePrimaryLine(
        'DID < DO, to begin and carry through to completion [v]',
      )!;
      expect(inline.senses.single.formOf, 'DO');
      expect(
        inline.senses.single.definition,
        'to begin and carry through to completion',
      );
      expect(inline.senses.single.formLabel, 'form of DO');
    });

    test('replaces the mdash placeholder', () {
      final entry = WordListParser.parsePrimaryLine(
        'TOOTS a woman {mdash} usually as address [n TOOTSES]',
      )!;
      expect(entry.definition, 'a woman — usually as address');
    });

    test('parses ospd-defs lines', () {
      final entry = WordListParser.parseOspdLine(
        'AA n pl. -S rough, cindery lava ',
      );
      expect(entry, isNotNull);
      expect(entry!.word, 'AA');
      expect(entry.partOfSpeech, 'n');
      expect(entry.definition, 'rough, cindery lava');
    });

    test('only treats real parts of speech as the OSPD tag', () {
      final abasing = WordListParser.parseOspdLine(
        'ABASING present participle of abase ',
      )!;
      expect(abasing.partOfSpeech, isEmpty);
      expect(abasing.definition, 'present participle of abase');

      final am = WordListParser.parseOspdLine(
        'AM present 1st person sing. of be',
      )!;
      expect(am.partOfSpeech, isEmpty);
      expect(am.definition, 'present 1st person sing. of be');

      final axes = WordListParser.parseOspdLine('AXES pl. of axis')!;
      expect(axes.partOfSpeech, isEmpty);
      expect(axes.definition, 'pl. of axis');

      final pecs = WordListParser.parseOspdLine('PECS n/pl pectoral muscles')!;
      expect(pecs.partOfSpeech, 'n');
      expect(pecs.definition, 'pectoral muscles');
    });

    test('strips every OSPD inflection token', () {
      String definitionOf(String line) =>
          WordListParser.parseOspdLine(line)!.definition;

      expect(definitionOf('BOUND v -ED, -ING, -S to leap'), 'to leap');
      expect(
        definitionOf('ABACUS n pl. -CI or -CUSES a calculating device'),
        'a calculating device',
      );
      expect(
        definitionOf(
          'ABASE v ABASED, ABASING, ABASES to lower in rank, prestige, or '
          'esteem ABASEDLY adv ',
        ),
        'to lower in rank, prestige, or esteem',
      );
      expect(definitionOf('PAS n pl. PAS a dance step'), 'a dance step');
      expect(
        definitionOf('AARGH interj -- used to express disgust'),
        'used to express disgust',
      );
      expect(definitionOf('BENIGN adj kind  BENIGNLY adv '), 'kind');
    });
  });

  group('Lexicon', () {
    test('suggests by prefix and scores tiles', () {
      const lexicon = Lexicon(
        locale: DictionaryLocale.northAmerican,
        words: {'QI', 'QUIT', 'QUITE', 'ZA'},
        entries: {'QI': WordEntry(word: 'QI', definition: 'life force')},
        sortedWords: ['QI', 'QUIT', 'QUITE', 'ZA'],
      );

      expect(lexicon.isValid('qi'), isTrue);
      expect(lexicon.suggest('QU'), ['QUIT', 'QUITE']);
      expect(Lexicon.points('QI'), 11);
      expect(lexicon.entry('qi')!.senses.single.definition, 'life force');
    });

    test('suggests the shortest words across the whole prefix range', () {
      final words = [
        'CAT',
        'CATACOMB',
        'CATALOG',
        'CATALOGS',
        'CATAPULT',
        'CATARACT',
        'CATCH',
        'CATCHER',
        'CATE',
        'CATER',
        'CATS',
        'CAVE',
      ];
      final lexicon = Lexicon(
        locale: DictionaryLocale.northAmerican,
        words: words.toSet(),
        entries: const {},
        sortedWords: words,
      );

      expect(lexicon.suggest('cat'), [
        'CATE',
        'CATS',
        'CATCH',
        'CATER',
        'CATALOG',
      ]);
      expect(lexicon.suggest('CAT', limit: 2), ['CATE', 'CATS']);
      expect(lexicon.suggest('CATS'), isEmpty);
      expect(lexicon.suggest('Z'), isEmpty);
    });

    Lexicon raw(Map<String, String> definitions, [String ospd = '']) {
      final primary = [
        for (final MapEntry(:key, :value) in definitions.entries) '$key $value',
      ].join('\r\n');
      return buildLexicon(DictionaryLocale.northAmerican, primary, ospd);
    }

    test('resolves a cross-reference to the root definition', () {
      final lexicon = raw({
        'AAH': 'to exclaim in amazement [v AAHED, AAHING, AAHS]',
        'AAHED': '<aah=v> [v]',
      });

      final sense = lexicon.entry('aahed')!.senses.single;
      expect(sense.partOfSpeech, 'v');
      expect(sense.formLabel, 'form of AAH');
      expect(sense.definition, 'to exclaim in amazement');
    });

    test('prefers the root sense with the matching part of speech', () {
      final lexicon = raw({
        'DO': 'a musical tone [n DOS] / to perform [v DID, DOES]',
        'DOES': '<doe=n> [n] / <do=v> [v]',
        'DOE': 'a female deer [n DOES]',
      });

      final senses = lexicon.entry('DOES')!.senses;
      expect(senses.map((s) => s.definition), ['a female deer', 'to perform']);
    });

    test('stops on cross-reference cycles', () {
      final lexicon = raw({'AB': '<ba=v> [v]', 'BA': '<ab=v> [v]'});

      final sense = lexicon.entry('AB')!.senses.single;
      expect(sense.formOf, 'BA');
      expect(sense.hasDefinition, isFalse);
      expect(sense.formLabel, 'form of BA');
    });

    test('merges OSPD only into a lone cross-reference', () {
      final lexicon = raw(
        {
          'ABASE': 'to lower in rank [v ABASED, ABASES, ABASING]',
          'ABASING': '<abase=v> [v]',
          'BEAR': 'to carry [v BORE, BORN]',
          'BORN': '<bear=v> [v]',
          'BIND': 'to tie [v BOUND]',
          'BOUND': '<bind=v> [v] / to {leap=v} [v BOUNDED]',
        },
        [
          'ABASING present participle of abase ',
          'BORN adj having particular qualities from birth ',
          'BOUND v -ED, -ING, -S to leap ',
          'NOTAWORD n pl. -S ignored ',
        ].join('\r\n'),
      );

      final abasing = lexicon.entry('ABASING')!.senses.single;
      expect(abasing.partOfSpeech, 'v');
      expect(abasing.formLabel, 'present participle of ABASE');
      expect(abasing.definition, 'to lower in rank');

      final born = lexicon.entry('BORN')!.senses.single;
      expect(born.partOfSpeech, 'adj');
      expect(born.definition, 'having particular qualities from birth');

      final bound = lexicon.entry('BOUND')!.senses;
      expect(bound.map((s) => s.definition), ['to tie', 'to leap']);
      expect(bound.first.formLabel, 'form of BIND');

      expect(lexicon.isValid('NOTAWORD'), isFalse);
    });

    test('indexes words without parsing them and sorts by code unit', () {
      final lexicon = raw({
        'ZA': 'a pizza [n ZAS]',
        'AA': 'rough lava [n AAS]',
        'AAH': 'to exclaim [v]',
      });
      expect(lexicon.sortedWords, ['AA', 'AAH', 'ZA']);
      expect(lexicon.wordCount, 3);
      expect(lexicon.entry('QI'), isNull);
    });
  });

  group('LexiconLoader', () {
    _FakeBundle bundle() => _FakeBundle({
      LexiconLoader.primaryAsset(DictionaryLocale.northAmerican):
          'QI the vital force [n QIS]\r\n',
      LexiconLoader.primaryAsset(
        DictionaryLocale.british,
      ): '# Collins notice\r\nQI a life force [n -S]\r\nQIN a zither [n -S]\r\n',
      LexiconLoader.supplementAsset: 'QI n pl. -S vital force\r\n',
    });

    test(
      'loads bytes off the string cache and shares in-flight loads',
      () async {
        final assets = bundle();
        final loader = LexiconLoader(bundle: assets);

        final first = loader.load(DictionaryLocale.british);
        final second = loader.load(DictionaryLocale.british);
        expect(identical(first, second), isTrue);

        final lexicon = await first;
        expect(lexicon.locale, DictionaryLocale.british);
        expect(lexicon.isValid('QIN'), isTrue);
        expect(lexicon.entry('QIN')!.senses.single.definition, 'a zither');
        expect(
          assets.loads[LexiconLoader.primaryAsset(DictionaryLocale.british)],
          1,
        );
      },
    );

    test('keeps one active lexicon and reloads after a switch', () async {
      final assets = bundle();
      final loader = LexiconLoader(bundle: assets);

      final nwl = await loader.load(DictionaryLocale.northAmerican);
      expect(nwl.isValid('QIN'), isFalse);
      expect(await loader.load(DictionaryLocale.northAmerican), same(nwl));

      final csw = await loader.load(DictionaryLocale.british);
      expect(csw.isValid('QIN'), isTrue);
    });

    test('retries after a failed load', () async {
      final assets = _FakeBundle({});
      final loader = LexiconLoader(bundle: assets);

      await expectLater(
        loader.load(DictionaryLocale.northAmerican),
        throwsException,
      );
      assets.files.addAll(bundle().files);

      final lexicon = await loader.load(DictionaryLocale.northAmerican);
      expect(lexicon.isValid('QI'), isTrue);
    });
  });
}
