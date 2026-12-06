import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:scrabble_companion/core/design/design.dart';
import 'package:scrabble_companion/core/widgets/sc_bottom_nav.dart';

void main() {
  testWidgets('nav tabs announce their label once with selected state', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          bottomNavigationBar: ScBottomNav(currentIndex: 0, onTap: (_) {}),
        ),
      ),
    );

    expect(
      tester.getSemantics(find.text('Home')),
      isSemantics(
        label: 'Home',
        isButton: true,
        hasSelectedState: true,
        isSelected: true,
        hasTapAction: true,
      ),
    );
    expect(
      tester.getSemantics(find.text('Timer')),
      isSemantics(label: 'Timer', isButton: true, isSelected: false),
    );
    semantics.dispose();
  });
}
