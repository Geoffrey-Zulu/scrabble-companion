import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers.dart';
import 'app_settings.dart';
import 'settings_notifier.dart';

/// Loads saved settings, then saves every later change. Keep it watched from
/// the app root for the whole session.
///
/// Saving starts once loading has finished, whether it worked or failed: a
/// failed load leaves the defaults in place, and the user's next change still
/// gets written. Save errors are logged, never thrown.
final settingsPersistenceProvider = Provider<void>((ref) {
  var loaded = false;

  ref
    ..listen(settingsBootstrapProvider, (previous, next) {
      if (next.isLoading && !next.hasError) {
        return;
      }
      loaded = true;
      if (next case AsyncError(:final error, :final stackTrace)) {
        debugPrint('Settings load failed, using defaults: $error\n$stackTrace');
      }
    }, fireImmediately: true)
    ..listen<AppSettings>(settingsProvider, (previous, next) {
      // Skips the hydrate from the load itself, which runs before [loaded].
      if (!loaded || previous == null) {
        return;
      }
      unawaited(_save(ref, next));
    });
});

Future<void> _save(Ref ref, AppSettings settings) async {
  try {
    await ref.read(settingsRepositoryProvider).save(settings);
  } on Object catch (error, stackTrace) {
    debugPrint('Settings save failed: $error\n$stackTrace');
  }
}
