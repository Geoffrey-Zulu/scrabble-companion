import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../core/settings/app_settings.dart';
import 'lexicon.dart';
import 'word_list_parser.dart';

/// Loads lexicons from bundled assets.
///
/// Keeps a single active lexicon in memory (ADR-0005). Calls for the locale
/// that is already loaded, or still loading, share that one load.
class LexiconLoader {
  LexiconLoader({AssetBundle? bundle}) : _bundle = bundle ?? rootBundle;

  static const supplementAsset = 'assets/dictionaries/ospd-defs.txt';

  final AssetBundle _bundle;

  Future<Lexicon>? _active;
  DictionaryLocale? _activeLocale;

  static String primaryAsset(DictionaryLocale locale) => switch (locale) {
    DictionaryLocale.northAmerican => 'assets/dictionaries/nwl2023.txt',
    DictionaryLocale.british => 'assets/dictionaries/csw21.txt',
  };

  Future<Lexicon> load(DictionaryLocale locale) {
    final active = _active;
    if (active != null && _activeLocale == locale) {
      return active;
    }

    final future = _load(locale);
    _active = future;
    _activeLocale = locale;
    // Forget a failed load so the next call retries instead of replaying it.
    unawaited(
      future.then<void>(
        (_) {},
        onError: (Object _) {
          if (identical(_active, future)) {
            clear();
          }
        },
      ),
    );
    return future;
  }

  void clear() {
    _active = null;
    _activeLocale = null;
  }

  Future<Lexicon> _load(DictionaryLocale locale) async {
    // Raw bytes: unlike loadString, AssetBundle.load does not keep the
    // decoded text in the asset cache, so it is freed once indexed.
    final primary = await _bundle.load(primaryAsset(locale));
    final supplement = await _bundle.load(supplementAsset);
    return compute(_buildFromBytes, (
      locale,
      _bytesOf(primary),
      _bytesOf(supplement),
    ));
  }

  static Uint8List _bytesOf(ByteData data) {
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  }
}

Lexicon _buildFromBytes((DictionaryLocale, Uint8List, Uint8List) args) {
  final (locale, primary, supplement) = args;
  return buildLexicon(
    locale,
    utf8.decode(primary, allowMalformed: true),
    utf8.decode(supplement, allowMalformed: true),
  );
}

/// Indexes word-list text into a [Lexicon] without parsing definitions.
///
/// Only splits each line into word and raw definition; regex parsing happens
/// per lookup in [Lexicon.entry]. OSPD lines are kept raw, and only for words
/// whose primary definition is a bare cross-reference.
@visibleForTesting
Lexicon buildLexicon(
  DictionaryLocale locale,
  String primaryText,
  String supplementText,
) {
  final definitions = <String, String>{};
  var skipped = 0;

  for (final line in primaryText.split('\n')) {
    final split = WordListParser.splitLine(line);
    if (split == null) {
      if (line.trim().isNotEmpty && !line.trimLeft().startsWith('#')) {
        skipped++;
      }
      continue;
    }
    definitions[split.$1] = split.$2;
  }

  final supplement = <String, String>{};
  for (final line in supplementText.split('\n')) {
    final split = WordListParser.splitLine(line);
    if (split == null) {
      continue;
    }
    final word = split.$1;
    final primary = definitions[word];
    if (primary == null || !WordListParser.isBareCrossReference(primary)) {
      continue;
    }
    final existing = supplement[word];
    final trimmed = line.trim();
    supplement[word] = existing == null ? trimmed : '$existing\n$trimmed';
  }

  final sorted = definitions.keys.toList(growable: false);
  if (!_isSorted(sorted)) {
    sorted.sort();
  }

  assert(() {
    debugPrint(
      'Lexicon ${locale.name}: ${sorted.length} words '
      '($skipped primary lines skipped)',
    );
    return true;
  }());

  return Lexicon.raw(
    locale: locale,
    definitions: definitions,
    sortedWords: sorted,
    supplement: supplement,
  );
}

bool _isSorted(List<String> words) {
  for (var i = 1; i < words.length; i++) {
    if (words[i - 1].compareTo(words[i]) > 0) {
      return false;
    }
  }
  return true;
}
