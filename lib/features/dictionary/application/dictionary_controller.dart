import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers.dart';
import '../../../core/services/haptics_service.dart';
import '../../../core/settings/settings_notifier.dart';
import '../../../data/dictionary/lexicon.dart';
import '../../../data/dictionary/word_list_parser.dart';

class DictionaryUiState {
  const DictionaryUiState({
    this.query = '',
    this.result,
    this.suggestions = const [],
    this.recent = const [],
    this.favorites = const {},
  });

  final String query;
  final WordLookupResult? result;
  final List<String> suggestions;
  final List<RecentWord> recent;
  final Set<String> favorites;

  DictionaryUiState copyWith({
    String? query,
    WordLookupResult? result,
    bool clearResult = false,
    List<String>? suggestions,
    List<RecentWord>? recent,
    Set<String>? favorites,
  }) {
    return DictionaryUiState(
      query: query ?? this.query,
      result: clearResult ? null : (result ?? this.result),
      suggestions: suggestions ?? this.suggestions,
      recent: recent ?? this.recent,
      favorites: favorites ?? this.favorites,
    );
  }
}

class WordLookupResult {
  const WordLookupResult({
    required this.word,
    required this.valid,
    required this.points,
    this.senses = const [],
  });

  final String word;
  final bool valid;
  final int points;

  /// Each meaning with its own part of speech, cross-references resolved.
  final List<WordSense> senses;
}

class RecentWord {
  const RecentWord({required this.word, required this.valid});

  final String word;
  final bool valid;
}

final dictionaryControllerProvider =
    NotifierProvider<DictionaryController, DictionaryUiState>(
      DictionaryController.new,
    );

class DictionaryController extends Notifier<DictionaryUiState> {
  Timer? _debounce;

  @override
  DictionaryUiState build() {
    ref
      ..onDispose(() => _debounce?.cancel())
      ..listen<AsyncValue<Lexicon>>(lexiconProvider, (previous, next) {
        // AsyncData only once a load finishes (first load or a lexicon switch).
        final lexicon = next.asData?.value;
        if (lexicon != null && !identical(lexicon, previous?.value)) {
          _refreshFor(lexicon);
        }
      });
    Future.microtask(_hydrateHistory);
    return const DictionaryUiState();
  }

  Future<void> _hydrateHistory() async {
    final history = await ref.read(lookupHistoryRepositoryProvider).recent();
    final favs = await ref.read(favoritesRepositoryProvider).allWords();
    state = state.copyWith(
      recent: history
          .map((e) => RecentWord(word: e.word, valid: e.valid))
          .toList(),
      favorites: favs,
    );
  }

  void setQuery(String raw) {
    final query = raw.toUpperCase().replaceAll(RegExp('[^A-Z]'), '');
    state = state.copyWith(
      query: query,
      clearResult: state.result?.word != query,
      suggestions: const [],
    );
    _debounce?.cancel();
    if (query.isEmpty) {
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 80), () {
      unawaited(_updateSuggestions(query));
    });
  }

  void clearQuery() {
    _debounce?.cancel();
    state = state.copyWith(query: '', clearResult: true, suggestions: const []);
  }

  Future<void> _updateSuggestions(String query) async {
    final lexicon = await _lexicon();
    if (lexicon == null || !ref.mounted || state.query != query) {
      return;
    }
    state = state.copyWith(suggestions: lexicon.suggest(query));
  }

  /// Waits for the word list, including while it first loads or reloads
  /// after a lexicon switch. Null if it failed; the screen shows that error.
  Future<Lexicon?> _lexicon() async {
    try {
      return await ref.read(lexiconProvider.future);
    } on Object {
      return null;
    }
  }

  /// Re-runs suggestions and the shown result against a newly loaded lexicon.
  void _refreshFor(Lexicon lexicon) {
    final query = state.query;
    final result = state.result;
    state = state.copyWith(
      suggestions: query.isEmpty ? const [] : lexicon.suggest(query),
      result: result == null ? null : _evaluate(lexicon, result.word),
    );
  }

  WordLookupResult _evaluate(Lexicon lexicon, String word) {
    final valid = lexicon.isValid(word);
    return WordLookupResult(
      word: word,
      valid: valid,
      points: Lexicon.points(word),
      senses: valid ? lexicon.entry(word)?.senses ?? const [] : const [],
    );
  }

  Future<void> check([String? word]) async {
    final target = (word ?? state.query).toUpperCase();
    if (target.isEmpty) {
      return;
    }

    final lexicon = await _lexicon();
    if (lexicon == null || !ref.mounted) {
      return;
    }

    final result = _evaluate(lexicon, target);
    final valid = result.valid;

    if (valid) {
      unawaited(ref.read(hapticsServiceProvider).light());
    } else {
      unawaited(ref.read(hapticsServiceProvider).medium());
    }

    await ref
        .read(lookupHistoryRepositoryProvider)
        .record(word: target, valid: valid);

    final history = await ref.read(lookupHistoryRepositoryProvider).recent();
    if (!ref.mounted) {
      return;
    }
    state = state.copyWith(
      query: target,
      result: result,
      suggestions: const [],
      recent: history
          .map((e) => RecentWord(word: e.word, valid: e.valid))
          .toList(),
    );
  }

  Future<void> toggleFavorite() async {
    final word = state.result?.word;
    if (word == null) {
      return;
    }
    unawaited(ref.read(hapticsServiceProvider).selection());
    final locale = ref.read(settingsProvider).dictionaryLocale.name;
    await ref
        .read(favoritesRepositoryProvider)
        .toggle(word: word, lexicon: locale);
    final favs = await ref.read(favoritesRepositoryProvider).allWords();
    state = state.copyWith(favorites: favs);
  }

  Future<void> clearRecent() async {
    await ref.read(lookupHistoryRepositoryProvider).clear();
    state = state.copyWith(recent: const []);
  }
}
