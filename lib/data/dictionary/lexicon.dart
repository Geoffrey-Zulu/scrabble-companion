import '../../core/content/tile_set.dart';
import '../../core/settings/app_settings.dart';
import 'word_list_parser.dart';

/// In-memory lexicon for fast offline validity + definition lookup.
class Lexicon {
  const Lexicon({
    required this.locale,
    required this.words,
    required this.entries,
    required this.sortedWords,
  });

  final DictionaryLocale locale;
  final Set<String> words;
  final Map<String, WordEntry> entries;
  final List<String> sortedWords;

  int get wordCount => words.length;

  bool isValid(String word) => words.contains(word.toUpperCase());

  WordEntry? entry(String word) => entries[word.toUpperCase()];

  /// Prefix suggestions sorted by length then alpha. Caps at [limit].
  List<String> suggest(String prefix, {int limit = 5}) {
    final p = prefix.toUpperCase();
    if (p.isEmpty) {
      return const [];
    }

    var lo = 0;
    var hi = sortedWords.length;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (sortedWords[mid].compareTo(p) < 0) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }

    final out = <String>[];
    for (var i = lo; i < sortedWords.length; i++) {
      final w = sortedWords[i];
      if (!w.startsWith(p)) {
        break;
      }
      if (w == p) {
        continue;
      }
      out.add(w);
      if (out.length >= limit * 4) {
        break;
      }
    }

    out.sort((a, b) {
      final byLen = a.length.compareTo(b.length);
      return byLen != 0 ? byLen : a.compareTo(b);
    });
    return out.take(limit).toList(growable: false);
  }

  /// Standard English Scrabble tile values (no premium squares).
  static int points(String word) => TileSet.valueOf(word);
}
