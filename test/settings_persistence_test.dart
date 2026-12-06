import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:scrabble_companion/core/providers.dart';
import 'package:scrabble_companion/core/settings/app_settings.dart';
import 'package:scrabble_companion/core/settings/settings_notifier.dart';
import 'package:scrabble_companion/core/settings/settings_persistence.dart';
import 'package:scrabble_companion/data/local/app_database.dart';
import 'package:scrabble_companion/data/repositories/settings_repository.dart';

/// Records saves and fails on demand, to exercise the error paths.
class FakeSettingsRepository implements SettingsRepository {
  FakeSettingsRepository({this.loadError, this.saveError});

  final StateError? loadError;
  final StateError? saveError;
  final saved = <AppSettings>[];

  @override
  Future<AppSettings> load() async {
    if (loadError case final error?) {
      throw error;
    }
    return const AppSettings();
  }

  @override
  Future<void> save(AppSettings settings) async {
    saved.add(settings);
    if (saveError case final error?) {
      throw error;
    }
  }
}

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  /// One app launch: a fresh container over the shared database.
  Future<ProviderContainer> launch({SettingsRepository? repository}) async {
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        if (repository != null)
          settingsRepositoryProvider.overrideWithValue(repository),
      ],
      // Fail fast instead of scheduling retry timers.
      retry: (_, _) => null,
    );
    addTearDown(container.dispose);
    container.listen(settingsPersistenceProvider, (_, _) {});
    await container
        .read(settingsBootstrapProvider.future)
        .then<void>((_) {}, onError: (Object _) {});
    return container;
  }

  test('settings survive a restart', () async {
    final first = await launch();
    first.read(settingsProvider.notifier)
      ..setThemeMode(AppThemeMode.dark)
      ..setTextScale(TextScaleOption.large)
      ..setDictionaryLocale(DictionaryLocale.british)
      ..setHapticsEnabled(enabled: false);
    await pumpEventQueue();
    first.dispose();

    final second = await launch();
    final restored = second.read(settingsProvider);

    expect(restored.themeMode, AppThemeMode.dark);
    expect(restored.textScale, TextScaleOption.large);
    expect(restored.dictionaryLocale, DictionaryLocale.british);
    expect(restored.hapticsEnabled, isFalse);
  });

  test('unknown stored enum names fall back to defaults', () async {
    await db
        .into(db.settingsRows)
        .insert(
          SettingsRowsCompanion.insert(
            id: const Value(1),
            themeMode: const Value('neon'),
            textScale: const Value('huge'),
            soundMode: const Value('soundZ'),
            dictionaryLocale: const Value('klingon'),
            hapticsEnabled: const Value(false),
          ),
        );

    final loaded = await SettingsRepository(db).load();

    const defaults = AppSettings();
    expect(loaded.themeMode, defaults.themeMode);
    expect(loaded.textScale, defaults.textScale);
    expect(loaded.soundMode, defaults.soundMode);
    expect(loaded.dictionaryLocale, defaults.dictionaryLocale);
    // Valid columns in the same row still load.
    expect(loaded.hapticsEnabled, isFalse);
  });

  test('an unreadable stored value no longer blocks saving', () async {
    await db
        .into(db.settingsRows)
        .insert(
          SettingsRowsCompanion.insert(
            id: const Value(1),
            themeMode: const Value('neon'),
          ),
        );

    final container = await launch();
    container.read(settingsProvider.notifier).setThemeMode(AppThemeMode.light);
    await pumpEventQueue();

    final row = await db.select(db.settingsRows).getSingle();
    expect(row.themeMode, 'light');
  });

  test('a failed load still saves later changes', () async {
    final repository = FakeSettingsRepository(loadError: StateError('broken'));
    final container = await launch(repository: repository);

    container.read(settingsProvider.notifier).setThemeMode(AppThemeMode.dark);
    await pumpEventQueue();

    expect(repository.saved.single.themeMode, AppThemeMode.dark);
  });

  test('save errors are logged, not thrown', () async {
    final repository = FakeSettingsRepository(saveError: StateError('disk'));
    final container = await launch(repository: repository);

    container.read(settingsProvider.notifier).setThemeMode(AppThemeMode.dark);
    await pumpEventQueue();

    expect(repository.saved, hasLength(1));
  });

  test('re-selecting the current value does not save again', () async {
    final repository = FakeSettingsRepository();
    final container = await launch(repository: repository);
    final notifier = container.read(settingsProvider.notifier)
      ..setThemeMode(AppThemeMode.dark);
    await pumpEventQueue();

    notifier
      ..setThemeMode(AppThemeMode.dark)
      ..setTextScale(TextScaleOption.medium)
      ..setDictionaryLocale(DictionaryLocale.northAmerican)
      ..setHapticsEnabled(enabled: true);
    await pumpEventQueue();

    expect(repository.saved, hasLength(1));
  });
}
