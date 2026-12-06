import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_settings.dart';

final settingsProvider = NotifierProvider<SettingsNotifier, AppSettings>(
  SettingsNotifier.new,
);

class SettingsNotifier extends Notifier<AppSettings> {
  @override
  AppSettings build() => const AppSettings();

  /// Replace state after loading from Drift (does not re-persist).
  // ignore: use_setters_to_change_properties
  void hydrate(AppSettings settings) {
    state = settings;
  }

  void setThemeMode(AppThemeMode mode) {
    _update(state.copyWith(themeMode: mode));
  }

  void setTextScale(TextScaleOption scale) {
    _update(state.copyWith(textScale: scale));
  }

  void setHapticsEnabled({required bool enabled}) {
    _update(state.copyWith(hapticsEnabled: enabled));
  }

  void setDictionaryLocale(DictionaryLocale locale) {
    _update(state.copyWith(dictionaryLocale: locale));
  }

  void resetAll() {
    _update(const AppSettings());
  }

  /// Unchanged values are dropped so listeners (theme, persistence) stay idle.
  void _update(AppSettings next) {
    if (next != state) {
      state = next;
    }
  }
}
