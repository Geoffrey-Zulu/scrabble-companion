import '../../core/content/tile_set.dart';
import '../../core/settings/app_settings.dart';
import 'word_list_parser.dart';

/// In-memory lexicon for fast offline validity + definition lookup.
abstract class Lexicon {
  /// Lexicon over pre-parsed [entries]; handy for tests and small fixtures.
  ///
  /// [words] decides validity; [entries] only supplies definitions.
  const factory Lexicon({
    required DictionaryLocale locale,
    required Set<String> words,
    required Map<String, WordEntry> entries,
    required List<String> sortedWords,
  }) = _EntryLexicon;

  /// Lexicon over raw word-list text, as built by `LexiconLoader`.
  ///
  /// [definitions] maps each upper-case word to the rest of its line, which is
  /// only parsed when the word is looked up. [supplement] holds raw OSPD lines
  /// (newline separated) for words whose primary definition is a bare
  /// cross-reference.
  factory Lexicon.raw({
    required DictionaryLocale locale,
    required Map<String, String> definitions,
    required List<String> sortedWords,
    Map<String, String> supplement = const {},
  }) {
    return _RawLexicon(
      locale: locale,
      definitions: definitions,
      sortedWords: sortedWords,
      supplement: supplement,
    );
  }

  const Lexicon._({required this.locale, required this.sortedWords});

  /// How many cross-references to follow before giving up (also stops
  /// cycles).
  static const _maxReferenceDepth = 3;

  final DictionaryLocale locale;

  /// Every valid word, upper case, sorted for prefix search.
  final List<String> sortedWords;

  int get wordCount => sortedWords.length;

  bool isValid(String word) => _contains(word.toUpperCase());

  /// Definition lookup. Senses that only point at a root word (`<aah=v>`) are
  /// resolved to the root's definition and keep the root in
  /// [WordSense.formOf].
  WordEntry? entry(String word) {
    final key = word.toUpperCase();
    final senses = _senses(key);
    if (senses == null) {
      return null;
    }
    return WordEntry.fromSenses(key, [
      for (final sense in senses) _resolve(sense, key),
    ]);
  }

  /// Prefix suggestions, shortest first then alphabetical. Caps at [limit].
  List<String> suggest(String prefix, {int limit = 5}) {
    final p = prefix.toUpperCase();
    if (p.isEmpty || limit <= 0) {
      return const [];
    }

    // '[' sorts straight after 'Z', so this bounds every word starting with p.
    final start = _lowerBound(p);
    final end = _lowerBound('$p[');

    // sortedWords is alphabetical, so among words of one length the first
    // seen is also the first alphabetically: only length decides placement.
    final out = <String>[];
    for (var i = start; i < end; i++) {
      final w = sortedWords[i];
      if (w.length == p.length) {
        continue;
      }
      if (out.length == limit && w.length >= out.last.length) {
        continue;
      }
      var at = out.length;
      while (at > 0 && out[at - 1].length > w.length) {
        at--;
      }
      out.insert(at, w);
      if (out.length > limit) {
        out.removeLast();
      }
    }
    return out;
  }

  /// Standard English Scrabble tile values (no premium squares).
  static int points(String word) => TileSet.valueOf(word);

  bool _contains(String word);

  /// Entry for an upper-case [word] before cross-references are resolved.
  WordEntry? _parsed(String word);

  /// Senses of [word], or null when it has no entry. Hand-built entries that
  /// only set a definition become a single sense.
  List<WordSense>? _senses(String word) {
    final parsed = _parsed(word);
    if (parsed == null) {
      return null;
    }
    if (parsed.senses.isNotEmpty) {
      return parsed.senses;
    }
    return [
      if (parsed.hasDefinition || parsed.partOfSpeech.isNotEmpty)
        WordSense(
          partOfSpeech: parsed.partOfSpeech,
          definition: parsed.definition.trim(),
        ),
    ];
  }

  int _lowerBound(String target) {
    var lo = 0;
    var hi = sortedWords.length;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (sortedWords[mid].compareTo(target) < 0) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    return lo;
  }

  WordSense _resolve(WordSense sense, String word) {
    if (!sense.isCrossReference || sense.hasDefinition) {
      return sense;
    }

    final seen = {word};
    var root = sense.formOf;
    var rootPos = sense.rootPartOfSpeech;
    for (var depth = 0; depth < _maxReferenceDepth; depth++) {
      if (!seen.add(root)) {
        break;
      }
      final target = _pick(_senses(root) ?? const [], rootPos);
      if (target == null) {
        break;
      }
      if (target.hasDefinition) {
        return sense.copyWith(definition: target.definition);
      }
      if (!target.isCrossReference) {
        break;
      }
      root = target.formOf;
      rootPos = target.rootPartOfSpeech;
    }
    return sense;
  }

  /// Best root sense for a cross-reference: same part of speech first, then
  /// one that actually has a definition.
  static WordSense? _pick(List<WordSense> senses, String partOfSpeech) {
    WordSense? best;
    var bestScore = -1;
    for (final sense in senses) {
      final score =
          (partOfSpeech.isNotEmpty && sense.partOfSpeech == partOfSpeech
              ? 2
              : 0) +
          (sense.hasDefinition ? 1 : 0);
      if (score > bestScore) {
        best = sense;
        bestScore = score;
      }
    }
    return best;
  }
}

class _EntryLexicon extends Lexicon {
  const _EntryLexicon({
    required super.locale,
    required this.words,
    required this.entries,
    required super.sortedWords,
  }) : super._();

  final Set<String> words;
  final Map<String, WordEntry> entries;

  @override
  int get wordCount => words.length;

  @override
  bool _contains(String word) => words.contains(word);

  @override
  WordEntry? _parsed(String word) => entries[word];
}

class _RawLexicon extends Lexicon {
  _RawLexicon({
    required super.locale,
    required this.definitions,
    required super.sortedWords,
    required this.supplement,
  }) : super._();

  static const _cacheSize = 64;

  final Map<String, String> definitions;
  final Map<String, String> supplement;

  /// Recently looked-up entries, oldest first.
  final _cache = <String, WordEntry?>{};

  @override
  WordEntry? entry(String word) {
    final key = word.toUpperCase();
    if (_cache.containsKey(key)) {
      // Re-insert so the entry counts as most recently used.
      final hit = _cache.remove(key);
      return _cache[key] = hit;
    }
    final value = super.entry(key);
    _cache[key] = value;
    if (_cache.length > _cacheSize) {
      _cache.remove(_cache.keys.first);
    }
    return value;
  }

  @override
  bool _contains(String word) => definitions.containsKey(word);

  @override
  WordEntry? _parsed(String word) {
    final raw = definitions[word];
    if (raw == null) {
      return null;
    }
    final senses = WordListParser.parseSenses(raw);
    final extra = supplement[word];
    if (extra != null && _isBareCrossReference(senses)) {
      return WordEntry.fromSenses(word, _mergeSupplement(senses, extra));
    }
    return WordEntry.fromSenses(word, senses);
  }

  static bool _isBareCrossReference(List<WordSense> senses) {
    if (senses.isEmpty) {
      return true;
    }
    if (senses.length > 1) {
      return false;
    }
    final only = senses.single;
    return only.isCrossReference && !only.hasDefinition;
  }

  /// OSPD lines with a part of speech are real definitions and replace the
  /// bare cross-reference. Lines without one describe the inflection
  /// (`present participle of abase`) and become the sense's note.
  static List<WordSense> _mergeSupplement(
    List<WordSense> primary,
    String rawSupplement,
  ) {
    final lines = [
      for (final line in rawSupplement.split('\n'))
        ?WordListParser.parseOspdLine(line),
    ].where((e) => e.hasDefinition).toList();

    final lemmas = [
      for (final line in lines)
        if (line.partOfSpeech.isNotEmpty)
          WordSense(
            partOfSpeech: line.partOfSpeech,
            definition: line.definition,
          ),
    ];
    if (lemmas.isNotEmpty) {
      return lemmas;
    }
    if (primary.isEmpty) {
      return [for (final line in lines) WordSense(definition: line.definition)];
    }

    final reference = primary.single;
    final root = reference.formOf;
    final suffix = ' of ${root.toLowerCase()}';
    for (final line in lines) {
      final text = line.definition;
      if (text.toLowerCase().endsWith(suffix)) {
        final note = text.substring(0, text.length - root.length) + root;
        return [reference.copyWith(note: note)];
      }
    }
    return primary;
  }
}
