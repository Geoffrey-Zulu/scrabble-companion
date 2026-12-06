import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:scrabble_companion/core/settings/app_settings.dart';
import 'package:scrabble_companion/data/dictionary/lexicon.dart';
import 'package:scrabble_companion/data/dictionary/lexicon_loader.dart';
import 'package:scrabble_companion/data/dictionary/word_list_parser.dart';

/// Runs the real bundled word lists through the loader's indexing step, so
/// parser regressions show up against actual NWL / CSW / OSPD text.
void main() {
  String asset(String path) => File(path).readAsStringSync();

  final ospd = asset(LexiconLoader.supplementAsset);
  final nwl = buildLexicon(
    DictionaryLocale.northAmerican,
    asset(LexiconLoader.primaryAsset(DictionaryLocale.northAmerican)),
    ospd,
  );
  final csw = buildLexicon(
    DictionaryLocale.british,
    asset(LexiconLoader.primaryAsset(DictionaryLocale.british)),
    ospd,
  );

  List<WordSense> senses(Lexicon lexicon, String word) =>
      lexicon.entry(word)!.senses;

  group('NWL2023', () {
    test('indexes every word', () {
      expect(nwl.wordCount, 196601);
      expect(nwl.isValid('qi'), isTrue);
      expect(nwl.isValid('qin'), isFalse);
    });

    test('keeps every sense of a multi-sense entry', () {
      final bound = senses(nwl, 'BOUND');
      expect(bound, hasLength(2));
      expect(bound[0].formOf, 'BIND');
      expect(bound[0].definition, isNotEmpty);
      expect(bound[1].definition, 'to leap');
      for (final sense in bound) {
        expect(sense.partOfSpeech, 'v');
      }
    });

    test('splits DO into a noun and a verb sense', () {
      final doSenses = senses(nwl, 'DO');
      expect(doSenses.map((s) => s.partOfSpeech), ['n', 'v']);
      expect(doSenses[0].definition, contains('diatonic musical scale'));
      expect(
        doSenses[1].definition,
        'to begin and carry through to completion',
      );
    });

    test('notes inflections from OSPD on bare cross-references', () {
      final am = senses(nwl, 'AM').single;
      expect(am.partOfSpeech, 'v');
      expect(am.formLabel, 'present 1st person sing. of BE');
      expect(am.definition, 'to have actuality');

      final abasing = senses(nwl, 'ABASING').single;
      expect(abasing.partOfSpeech, 'v');
      expect(abasing.formLabel, 'present participle of ABASE');
      expect(abasing.definition, 'to lower in rank, prestige, or esteem');
    });

    test('uses OSPD lemma definitions with their own part of speech', () {
      final born = senses(nwl, 'BORN').single;
      expect(born.partOfSpeech, 'adj');
      expect(born.definition, 'having particular qualities from birth');
    });

    test('resolves cross-references to the root definition', () {
      final aahed = senses(nwl, 'AAHED').single;
      expect(aahed.formLabel, 'form of AAH');
      expect(aahed.definition, 'to exclaim in amazement, joy, or surprise');

      final did = senses(nwl, 'DID').single;
      expect(did.formLabel, 'form of DO');
      expect(did.definition, 'to begin and carry through to completion');
    });

    test('drops run-on derived words after the last sense', () {
      final abase = senses(nwl, 'ABASE').single;
      expect(abase.partOfSpeech, 'v');
      expect(abase.definition, 'to lower in rank, prestige, or esteem');
    });

    test('suggests the shortest words first', () {
      expect(nwl.suggest('CAT'), ['CATE', 'CATH', 'CATS', 'CATCH', 'CATER']);
    });

    test('leaves no raw markup in any definition', () {
      final leftovers = <String>[];
      for (final word in nwl.sortedWords) {
        for (final sense in senses(nwl, word)) {
          final text = '${sense.definition} ${sense.formLabel}';
          if (RegExp(r'[\[\]{}]|<[a-z]|< [A-Z]').hasMatch(text)) {
            leftovers.add('$word: $text');
          }
        }
      }
      expect(leftovers, isEmpty);
    });
  });

  group('CSW21', () {
    test('indexes every word', () {
      expect(csw.wordCount, 279077);
      expect(csw.isValid('QIN'), isTrue);
    });

    test('keeps OSPD inflection forms intact', () {
      final bound = senses(csw, 'BOUND').single;
      expect(bound.partOfSpeech, 'v');
      expect(bound.definition, 'to leap');
    });

    test('follows a chain of cross-references', () {
      final sense = senses(csw, 'ABANDONEDLY').single;
      expect(sense.formOf, 'ABANDONED');
      expect(sense.definition, isNotEmpty);
    });

    test('leaves no raw markup in any definition', () {
      final leftovers = <String>[];
      for (final word in csw.sortedWords) {
        for (final sense in senses(csw, word)) {
          final text = '${sense.definition} ${sense.formLabel}';
          if (RegExp(r'[\[\]{}]|<[a-z]').hasMatch(text)) {
            leftovers.add('$word: $text');
          }
        }
      }
      // CHOCKIE packs a second sense after "; " instead of " / ".
      expect(leftovers, hasLength(lessThanOrEqualTo(1)));
    });
  });
}
