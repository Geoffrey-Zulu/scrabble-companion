import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import 'package:scrabble_companion/app/app.dart';
import 'package:scrabble_companion/core/ads/ads_controller.dart';
import 'package:scrabble_companion/core/providers.dart';
import 'package:scrabble_companion/core/services/haptics_service.dart';
import 'package:scrabble_companion/core/services/sound_service.dart';
import 'package:scrabble_companion/core/settings/app_settings.dart';
import 'package:scrabble_companion/core/settings/settings_notifier.dart';
import 'package:scrabble_companion/data/dictionary/lexicon.dart';
import 'package:scrabble_companion/data/local/app_database.dart';

/// The real app and router on an in-memory database. Only platform-facing
/// services (ads, sound, haptics) and the big dictionary are stubbed.
List<Override> appOverrides(AppDatabase db) => [
  appDatabaseProvider.overrideWithValue(db),
  adsGatewayProvider.overrideWithValue(const NoAdsGateway()),
  soundServiceProvider.overrideWithValue(SilentSoundService()),
  hapticsServiceProvider.overrideWithValue(
    HapticsService(isEnabled: () => false),
  ),
  settingsProvider.overrideWith(SettingsNotifier.new),
  lexiconProvider.overrideWith(
    (ref) async => const Lexicon(
      locale: DictionaryLocale.northAmerican,
      words: {'QUIZ'},
      entries: {},
      sortedWords: ['QUIZ'],
    ),
  ),
];

Future<void> pumpRealApp(WidgetTester tester, AppDatabase db) async {
  await tester.binding.setSurfaceSize(const Size(430, 932));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ProviderScope(overrides: appOverrides(db), child: const ScrabbleApp()),
  );
  // Let the splash play out.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 1200));
  await tester.pumpAndSettle();
}

Future<void> tapText(WidgetTester tester, String label) async {
  final finder = find.text(label).last;
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}
