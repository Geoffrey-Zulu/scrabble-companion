/// One meaning of a lexicon entry, e.g. the noun or the verb sense of DO.
class WordSense {
  const WordSense({
    this.partOfSpeech = '',
    this.definition = '',
    this.formOf = '',
    this.rootPartOfSpeech = '',
    this.note = '',
  });

  /// Part of speech tag such as `n`, `v` or `adj`. Empty when unknown.
  final String partOfSpeech;

  /// Cleaned definition text. Empty for a cross-reference that has not been
  /// resolved to its root word yet.
  final String definition;

  /// Upper-case root word when this sense is an inflected form, e.g. `AAH`
  /// for AAHED. Empty otherwise.
  final String formOf;

  /// Part of speech of the [formOf] root sense, e.g. `v` in `<aah=v>`.
  final String rootPartOfSpeech;

  /// Specific relation to [formOf] when known, e.g.
  /// `present participle of ABASE`.
  final String note;

  bool get hasDefinition => definition.isNotEmpty;

  bool get isCrossReference => formOf.isNotEmpty;

  /// Short label that explains how this sense relates to its root word.
  String get formLabel {
    if (note.isNotEmpty) {
      return note;
    }
    return formOf.isEmpty ? '' : 'form of $formOf';
  }

  WordSense copyWith({String? definition, String? note}) {
    return WordSense(
      partOfSpeech: partOfSpeech,
      definition: definition ?? this.definition,
      formOf: formOf,
      rootPartOfSpeech: rootPartOfSpeech,
      note: note ?? this.note,
    );
  }
}

/// A single lexicon entry parsed from NWL/CSW/OSPD text.
class WordEntry {
  const WordEntry({
    required this.word,
    required this.definition,
    this.partOfSpeech = '',
    this.example = '',
    this.origin = '',
    this.senses = const [],
  });

  /// Entry whose summary [definition] and [partOfSpeech] mirror the first
  /// sense.
  factory WordEntry.fromSenses(String word, List<WordSense> senses) {
    final first = senses.isEmpty ? null : senses.first;
    return WordEntry(
      word: word,
      definition: first?.definition ?? '',
      partOfSpeech: first?.partOfSpeech ?? '',
      senses: senses,
    );
  }

  final String word;
  final String definition;
  final String partOfSpeech;
  final String example;
  final String origin;

  /// Every meaning, in word-list order. May be empty for hand-built entries
  /// that only set [definition].
  final List<WordSense> senses;

  bool get hasDefinition => definition.trim().isNotEmpty;
}

/// Parses Scrabble companion dictionary line formats.
///
/// Primary (NWL / CSW), one or more senses split by ` / `:
/// `WORD plain definition text [pos INFLECTIONS] / second sense [pos]`
///
/// A sense may instead be a cross-reference to a root word, either bare
/// (`<aah=v> [v]`) or with the root's definition inline (`< DO, to begin [v]`).
/// NWL can end a line with run-on derived words (`: ABASEDLY [adv]`), which are
/// dropped.
///
/// Supplemental (OSPD-defs):
/// `WORD pos inflections definition`, or `WORD inflection description` (for
/// example `ABASING present participle of abase`) with no part of speech.
abstract final class WordListParser {
  /// Part-of-speech tags that may follow a word. Anything else is part of the
  /// definition.
  static const partsOfSpeech = {
    'n',
    'v',
    'adj',
    'adv',
    'interj',
    'prep',
    'conj',
    'pron',
    'article',
  };

  static final _bareRef = RegExp(r'^<([^=>\s]+)=([a-z]*)>$');

  static final _inlineRootRef = RegExp(r'^<\s+([A-Z]+),\s*(.*)$');

  static final _braceRef = RegExp(r'\{([^=}]+)=[a-z]*\}');

  static final _angleRef = RegExp('<([^=>]+)=[a-z]*>');

  static final _inflectionToken = RegExp(r"^-?[A-Z][A-Z'-]*,?$");

  static final _ospdRunOns = RegExp(
    r'(?:\s+[A-Z]{2,}\s+(?:n|v|adj|adv|interj|n/pl),?)+\s*$',
  );

  static final _spaces = RegExp(r'\s+');

  /// Splits one word-list line into its word and the untouched remainder.
  ///
  /// Cheap (no regex) so the loader can index ~280k lines quickly. Returns
  /// null for comments, blanks and lines that do not start with an upper-case
  /// word.
  static (String, String)? splitLine(String line) {
    var start = 0;
    var end = line.length;
    while (start < end && line.codeUnitAt(start) <= 32) {
      start++;
    }
    while (end > start && line.codeUnitAt(end - 1) <= 32) {
      end--;
    }
    if (start == end || line.codeUnitAt(start) == 0x23) {
      return null;
    }

    var wordEnd = start;
    while (wordEnd < end) {
      final c = line.codeUnitAt(wordEnd);
      if (c < 0x41 || c > 0x5A) {
        break;
      }
      wordEnd++;
    }
    if (wordEnd == start ||
        (wordEnd < end && line.codeUnitAt(wordEnd) != 0x20)) {
      return null;
    }

    final word = line.substring(start, wordEnd);
    final rest = wordEnd < end ? line.substring(wordEnd + 1, end).trim() : '';
    return (word, rest);
  }

  /// Whether a raw primary definition is (cheaply) a lone `<root=pos>`
  /// cross-reference or empty, i.e. worth enriching from OSPD.
  static bool isBareCrossReference(String rawDefinition) {
    if (rawDefinition.isEmpty) {
      return true;
    }
    return rawDefinition.startsWith('<') &&
        !rawDefinition.startsWith('< ') &&
        !rawDefinition.contains(' / ');
  }

  /// Parses one NWL/CSW line. Returns null for comments / blanks / bad rows.
  static WordEntry? parsePrimaryLine(String raw) {
    final split = splitLine(raw);
    if (split == null) {
      return null;
    }
    final (word, rest) = split;
    return WordEntry.fromSenses(word, parseSenses(rest));
  }

  /// Parses the definition part of an NWL/CSW line into its senses.
  static List<WordSense> parseSenses(String rawDefinition) {
    final senses = <WordSense>[];
    for (final part in rawDefinition.split(' / ')) {
      final sense = _parseSense(part.trim());
      if (sense != null) {
        senses.add(sense);
      }
    }
    return senses;
  }

  static WordSense? _parseSense(String part) {
    if (part.isEmpty) {
      return null;
    }

    var text = part;
    var pos = '';
    final open = part.indexOf('[');
    if (open >= 0) {
      final close = part.indexOf(']', open);
      final tag = part.substring(open + 1, close < 0 ? part.length : close);
      pos = normalizePartOfSpeech(tag.trim().split(' ').first);
      // Anything after the bracket is a run-on list such as
      // `: ABASEDLY [adv]`; it repeats other entries, so drop it.
      text = part.substring(0, open);
    }
    text = text.trim();

    final bare = _bareRef.firstMatch(text);
    if (bare != null) {
      return WordSense(
        partOfSpeech: pos,
        formOf: bare.group(1)!.toUpperCase(),
        rootPartOfSpeech: normalizePartOfSpeech(bare.group(2)!),
      );
    }

    final inline = _inlineRootRef.firstMatch(text);
    if (inline != null) {
      return WordSense(
        partOfSpeech: pos,
        definition: _clean(inline.group(2)!),
        formOf: inline.group(1)!,
        rootPartOfSpeech: pos,
      );
    }

    final definition = _clean(text);
    if (definition.isEmpty && pos.isEmpty) {
      return null;
    }
    return WordSense(partOfSpeech: pos, definition: definition);
  }

  /// Parses one ospd-defs line.
  static WordEntry? parseOspdLine(String raw) {
    final split = splitLine(raw);
    if (split == null) {
      return null;
    }
    final (word, rest) = split;

    final space = rest.indexOf(' ');
    final pos = normalizePartOfSpeech(
      space < 0 ? rest : rest.substring(0, space),
    );
    var definition = rest;
    if (pos.isNotEmpty) {
      // Example: "n pl. -S rough, cindery lava" -> "rough, cindery lava".
      // Example: "v ABASED, ABASING, ABASES to lower..." -> "to lower...".
      definition = _stripInflections(
        space < 0 ? '' : rest.substring(space + 1),
      );
    }
    // Example: "to lower in rank ABASEDLY adv" -> "to lower in rank".
    definition = definition.replaceFirst(_ospdRunOns, '').trim();

    return WordEntry(
      word: word,
      definition: definition,
      partOfSpeech: pos,
      senses: [
        if (definition.isNotEmpty)
          WordSense(partOfSpeech: pos, definition: definition),
      ],
    );
  }

  /// Maps a raw tag onto [partsOfSpeech], or returns '' when it is not one.
  static String normalizePartOfSpeech(String tag) {
    if (tag == 'n/pl') {
      return 'n';
    }
    return partsOfSpeech.contains(tag) ? tag : '';
  }

  /// Drops leading inflection tokens such as `pl.`, `-S`, `ABASED,` and
  /// `-CI or -CUSES`, plus a `--` usage-note dash.
  static String _stripInflections(String text) {
    final tokens = text.split(_spaces).where((t) => t.isNotEmpty).toList();
    var i = 0;
    while (i < tokens.length) {
      final token = tokens[i];
      final isInflection =
          token == 'pl.' ||
          _inflectionToken.hasMatch(token) ||
          (token == 'or' &&
              i > 0 &&
              i + 1 < tokens.length &&
              _inflectionToken.hasMatch(tokens[i + 1]));
      if (isInflection) {
        i++;
        continue;
      }
      if (token == '--') {
        i++;
      }
      break;
    }
    return tokens.skip(i).join(' ');
  }

  static String _clean(String text) {
    var out = text.replaceAll('{mdash}', '—');
    out = out.replaceAllMapped(_braceRef, (m) => m.group(1)!);
    out = out.replaceAllMapped(_angleRef, (m) => m.group(1)!);
    return out.replaceAll(_spaces, ' ').trim();
  }
}
