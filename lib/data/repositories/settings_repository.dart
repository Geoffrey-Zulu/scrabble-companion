import 'package:drift/drift.dart';

import '../../core/settings/app_settings.dart';
import '../local/app_database.dart';

class SettingsRepository {
  SettingsRepository(this._db);

  final AppDatabase _db;

  Future<AppSettings> load() async {
    final row = await (_db.select(
      _db.settingsRows,
    )..where((t) => t.id.equals(1))).getSingleOrNull();
    const defaults = AppSettings();
    if (row == null) {
      await save(defaults);
      return defaults;
    }
    // Unknown names (a downgrade, or an option that was removed) fall back to
    // the default instead of throwing and blocking every later save.
    return AppSettings(
      themeMode: _parse(AppThemeMode.values, row.themeMode, defaults.themeMode),
      textScale: _parse(
        TextScaleOption.values,
        row.textScale,
        defaults.textScale,
      ),
      warnAtSeconds: row.warnAtSeconds,
      soundMode: _parse(
        TimerSoundMode.values,
        row.soundMode,
        defaults.soundMode,
      ),
      soundVolume: row.soundVolume,
      hapticsEnabled: row.hapticsEnabled,
      dictionaryLocale: _parse(
        DictionaryLocale.values,
        row.dictionaryLocale,
        defaults.dictionaryLocale,
      ),
    );
  }

  Future<void> save(AppSettings settings) async {
    await _db
        .into(_db.settingsRows)
        .insertOnConflictUpdate(
          SettingsRowsCompanion.insert(
            id: const Value(1),
            themeMode: Value(settings.themeMode.name),
            textScale: Value(settings.textScale.name),
            warnAtSeconds: Value(settings.warnAtSeconds),
            soundMode: Value(settings.soundMode.name),
            soundVolume: Value(settings.soundVolume),
            hapticsEnabled: Value(settings.hapticsEnabled),
            dictionaryLocale: Value(settings.dictionaryLocale.name),
          ),
        );
  }

  static T _parse<T extends Enum>(List<T> values, String name, T fallback) {
    return values.asNameMap()[name] ?? fallback;
  }
}
