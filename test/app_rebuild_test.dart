import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:scrabble_companion/app/app.dart';
import 'package:scrabble_companion/core/settings/app_settings.dart';
import 'package:scrabble_companion/core/settings/settings_notifier.dart';

import 'support/pump_app.dart';

void main() {
  testWidgets('only theme and text size settings rebuild MaterialApp', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() async {
      await tester.binding.setSurfaceSize(null);
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: testServiceOverrides(),
        child: const ScrabbleApp(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1200));
    await tester.pump();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(ScrabbleApp)),
    );
    final notifier = container.read(settingsProvider.notifier);
    MaterialApp app() => tester.widget<MaterialApp>(find.byType(MaterialApp));
    final before = app();

    notifier
      ..setHapticsEnabled(enabled: false)
      ..setThemeMode(AppThemeMode.system);
    await tester.pump();
    expect(app(), same(before));

    notifier.setThemeMode(AppThemeMode.dark);
    await tester.pump();
    expect(app(), isNot(same(before)));
    expect(app().theme, same(before.theme));
  });
}
