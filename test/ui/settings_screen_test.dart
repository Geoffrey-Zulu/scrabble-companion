import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:scrabble_companion/core/design/design.dart';
import 'package:scrabble_companion/features/settings/presentation/settings_screen.dart';

import '../support/pump_app.dart';

/// The version name (before `+build`) declared in pubspec.yaml.
String pubspecVersionName() {
  final pubspec = File('pubspec.yaml').readAsStringSync();
  final match = RegExp(
    r'^version:\s*([^\s+]+)',
    multiLine: true,
  ).firstMatch(pubspec);
  return match!.group(1)!;
}

void main() {
  testWidgets('settings lists gameplay and appearance controls', (
    tester,
  ) async {
    await pumpSizedApp(tester, home: const SettingsScreen());

    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('GAMEPLAY'), findsOneWidget);
    expect(find.text('Haptics'), findsOneWidget);
    expect(find.text('Dictionary'), findsWidgets);
  });

  testWidgets('settings stacks option labels above controls', (tester) async {
    await pumpSizedApp(tester, home: const SettingsScreen());

    expect(find.text('Dictionary'), findsWidgets);
    expect(find.text('NWL2023'), findsOneWidget);
    expect(find.text('CSW21'), findsOneWidget);
    expect(find.text('GZ'), findsNothing);

    await tester.scrollUntilVisible(
      find.text('Geoffrey Zulu'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Geoffrey Zulu'), findsOneWidget);
    expect(find.byIcon(Icons.chevron_right), findsWidgets);
    expect(find.text('Privacy policy'), findsOneWidget);
    expect(find.text('Send feedback'), findsOneWidget);
    expect(find.text('Version'), findsOneWidget);
    expect(find.text(pubspecVersionName()), findsOneWidget);
  });

  test('displayed version matches pubspec.yaml', () {
    expect(SettingsScreen.version, pubspecVersionName());
  });

  testWidgets('settings scrolls without overflow on short viewport', (
    tester,
  ) async {
    final overflowed = await captureOverflows(tester, () async {
      await pumpSizedApp(
        tester,
        home: const SettingsScreen(),
        size: const Size(320, 568),
      );
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, -400));
      await tester.pumpAndSettle();
    });
    expect(overflowed, isFalse);
  });

  group('accessibility', () {
    testWidgets('segments announce their label once and selected state', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pumpSizedApp(tester, home: const SettingsScreen());

      for (final (label, selected) in [
        ('System', true),
        ('Dark', false),
        ('Medium', true),
        ('Large', false),
        ('NWL2023', true),
        ('CSW21', false),
      ]) {
        expect(
          tester.getSemantics(find.text(label)),
          isSemantics(
            label: label,
            isButton: true,
            hasSelectedState: true,
            isSelected: selected,
            isInMutuallyExclusiveGroup: true,
            hasTapAction: true,
          ),
          reason: label,
        );
      }
      semantics.dispose();
    });

    testWidgets('haptics switch is labelled', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpSizedApp(tester, home: const SettingsScreen());

      expect(
        tester.getSemantics(find.byType(Switch)),
        isSemantics(
          label: 'Haptics',
          hasToggledState: true,
          hasTapAction: true,
        ),
      );
      semantics.dispose();
    });

    testWidgets('segment touch targets are at least 44 px tall', (
      tester,
    ) async {
      await pumpSizedApp(tester, home: const SettingsScreen());

      for (final label in ['Light', 'Dark', 'System', 'Small', 'Large']) {
        final target = find.ancestor(
          of: find.text(label),
          matching: find.byType(InkWell),
        );
        expect(
          tester.getSize(target.first).height,
          greaterThanOrEqualTo(AppSpacing.minTouchTarget),
          reason: label,
        );
      }
    });

    testWidgets('selected theme segment stands out from its track in dark', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: testServiceOverrides(),
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: const SettingsScreen(),
          ),
        ),
      );

      final selected = tester.widget<Material>(
        find
            .ancestor(of: find.text('System'), matching: find.byType(Material))
            .first,
      );
      expect(selected.color, AppColors.dark.raised);
      expect(selected.color, isNot(AppColors.dark.card));
    });
  });
}
