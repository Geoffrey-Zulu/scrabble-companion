import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:scrabble_companion/core/design/design.dart';

double contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

void main() {
  for (final (name, colors) in [
    ('light', AppColors.light),
    ('dark', AppColors.dark),
  ]) {
    group('$name tokens', () {
      test('text tokens reach WCAG AA (4.5:1) on every surface', () {
        for (final surface in [colors.bg, colors.card, colors.field]) {
          for (final text in [colors.ink, colors.muted, colors.faint]) {
            expect(
              contrast(text, surface),
              greaterThanOrEqualTo(4.5),
              reason: '$text on $surface',
            );
          }
        }
      });

      test('muted stays stronger than faint', () {
        expect(
          contrast(colors.muted, colors.bg),
          greaterThan(contrast(colors.faint, colors.bg)),
        );
      });

      test('selected segment is lighter than its track', () {
        expect(
          colors.raised.computeLuminance(),
          greaterThan(colors.field.computeLuminance()),
        );
      });
    });
  }

  test('themes are built once so rebuilds never restart the crossfade', () {
    expect(AppTheme.light(), same(AppTheme.light()));
    expect(AppTheme.dark(), same(AppTheme.dark()));
  });
}
