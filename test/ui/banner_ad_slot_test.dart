import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:scrabble_companion/core/widgets/sc_bottom_nav.dart';

import '../support/fake_ads.dart';
import '../support/pump_app.dart';

void main() {
  final slot = find.byKey(const Key('banner-ad-slot'));

  Finder navLabel(String label) =>
      find.descendant(of: find.byType(ScBottomNav), matching: find.text(label));

  Future<void> goToTab(WidgetTester tester, String label) async {
    await tester.tap(navLabel(label));
    await tester.pumpAndSettle();
  }

  testWidgets('slot reserves its full height before the ad loads', (
    tester,
  ) async {
    final banners = FakeBanners();
    await pumpShell(tester, overrides: banners.overrides);
    await tester.pumpAndSettle();

    expect(banners.created, hasLength(1));
    expect(slot, findsOneWidget);
    // 50 px creative + 8 px breathing room above and below.
    expect(tester.getSize(slot).height, 66);
    final navTopBefore = tester.getTopLeft(find.byType(ScBottomNav)).dy;

    banners.last.completeLoad();
    await tester.pump();

    expect(find.byKey(const Key('fake-banner-view')), findsOneWidget);
    expect(tester.getSize(slot).height, 66);
    expect(
      tester.getTopLeft(find.byType(ScBottomNav)).dy,
      navTopBefore,
      reason: 'the ad arriving must not shift the layout',
    );
  });

  testWidgets('one banner is kept across tab switches', (tester) async {
    final banners = FakeBanners();
    await pumpShell(tester, overrides: banners.overrides);
    await tester.pumpAndSettle();
    banners.last.completeLoad();
    await tester.pump();

    await goToTab(tester, 'Timer');
    expect(slot, findsNothing, reason: 'no banner on the timer');

    await goToTab(tester, 'Dictionary');
    expect(find.byKey(const Key('fake-banner-view')), findsOneWidget);

    await goToTab(tester, 'Settings');
    expect(slot, findsNothing);

    await goToTab(tester, 'Home');
    expect(find.byKey(const Key('fake-banner-view')), findsOneWidget);

    expect(banners.created, hasLength(1));
    expect(banners.last.loadCalls, 1);
    expect(banners.last.disposed, isFalse);
  });

  testWidgets('slot collapses when the ad fails to load', (tester) async {
    final banners = FakeBanners();
    await pumpShell(tester, overrides: banners.overrides);
    await tester.pumpAndSettle();
    expect(slot, findsOneWidget);

    banners.last.failLoad();
    await tester.pump();
    expect(slot, findsNothing);

    // Switching tabs doesn't retry on every visit.
    await goToTab(tester, 'Dictionary');
    expect(slot, findsNothing);
    expect(banners.created, hasLength(1));
  });

  testWidgets('no consent or no ads SDK means no slot at all', (tester) async {
    await pumpShell(tester);
    await tester.pumpAndSettle();
    expect(slot, findsNothing);
  });
}
