import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:scrabble_companion/app/router.dart';
import 'package:scrabble_companion/core/widgets/sc_bottom_nav.dart';
import 'package:scrabble_companion/features/home/presentation/home_screen.dart';
import 'package:scrabble_companion/features/score_keeper/application/game_notifier.dart';
import 'package:scrabble_companion/features/score_keeper/domain/game_models.dart';
import 'package:scrabble_companion/features/score_keeper/presentation/score_screen.dart';
import 'package:scrabble_companion/features/score_keeper/presentation/winner_screen.dart';

import '../support/fake_ads.dart';
import '../support/pump_app.dart';

class _FixedGameNotifier extends GameNotifier {
  _FixedGameNotifier(this.game);

  final ActiveGame game;

  @override
  Future<ActiveGame?> build() async => game;
}

class _BrokenGameNotifier extends GameNotifier {
  @override
  Future<ActiveGame?> build() async => throw StateError('disk on fire');
}

void main() {
  final game = ActiveGame(
    id: 'g-1',
    startedAt: DateTime(2026, 12, 6),
    players: const [
      GamePlayer(seatIndex: 0, name: 'Ada', score: 22, dbId: 1),
      GamePlayer(seatIndex: 1, name: 'Ben', score: 14, dbId: 2),
    ],
  );

  Finder navLabel(String label) =>
      find.descendant(of: find.byType(ScBottomNav), matching: find.text(label));

  void go(WidgetTester tester, String location, {Object? extra}) {
    GoRouter.of(
      tester.element(find.byType(AppShell)),
    ).go(location, extra: extra);
  }

  group('Android back', () {
    testWidgets('on the score screen goes Home instead of closing the app', (
      tester,
    ) async {
      final spy = spyOnSystemNavigator(tester);
      await pumpShell(
        tester,
        createGameNotifier: () => _FixedGameNotifier(game),
      );
      go(tester, '/game');
      await tester.pumpAndSettle();
      expect(find.byType(ScoreScreen), findsOneWidget);

      await pressBack(tester);

      expect(find.byType(ScoreScreen), findsNothing);
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(spy.exitedApp, isFalse);
    });

    testWidgets('closes an open sheet before leaving the score screen', (
      tester,
    ) async {
      final spy = spyOnSystemNavigator(tester);
      await pumpShell(
        tester,
        createGameNotifier: () => _FixedGameNotifier(game),
      );
      go(tester, '/game');
      await tester.pumpAndSettle();

      await tester.tap(find.text('Add').first);
      await tester.pumpAndSettle();
      expect(find.text("Ada's turn"), findsOneWidget);

      await pressBack(tester);
      expect(find.text("Ada's turn"), findsNothing);
      expect(find.byType(ScoreScreen), findsOneWidget);

      await pressBack(tester);
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(spy.exitedApp, isFalse);
    });

    testWidgets('on the winner screen goes Home like Done', (tester) async {
      final spy = spyOnSystemNavigator(tester);
      final finished = ActiveGame(
        id: game.id,
        startedAt: game.startedAt,
        players: game.players,
        finished: true,
      );
      await pumpShell(
        tester,
        // Wide enough for the winner buttons in the square test font.
        size: const Size(430, 932),
        createGameNotifier: () => _FixedGameNotifier(finished),
      );
      go(tester, '/game/winner', extra: finished);
      await tester.pumpAndSettle();
      expect(find.byType(WinnerScreen), findsOneWidget);

      await pressBack(tester);

      expect(find.byType(WinnerScreen), findsNothing);
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(spy.exitedApp, isFalse);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(HomeScreen)),
      );
      expect(container.read(gameProvider).value, isNull);
    });

    testWidgets('on another tab returns to Home; on Home it exits', (
      tester,
    ) async {
      final spy = spyOnSystemNavigator(tester);
      await pumpShell(tester);

      for (final tab in ['Timer', 'Dictionary', 'Settings']) {
        await tester.tap(navLabel(tab));
        await tester.pumpAndSettle();
        await pressBack(tester);
        expect(find.textContaining('Good'), findsOneWidget, reason: tab);
        expect(spy.exitedApp, isFalse, reason: tab);
      }

      await pressBack(tester);
      expect(spy.exitedApp, isTrue);
    });

    testWidgets('closes a sheet opened from Home without exiting', (
      tester,
    ) async {
      final spy = spyOnSystemNavigator(tester);
      await pumpShell(tester);
      await tester.ensureVisible(find.text('Start new game'));
      await tester.tap(find.text('Start new game'));
      await tester.pumpAndSettle();
      expect(find.text('New game'), findsOneWidget);

      await pressBack(tester);

      expect(find.text('New game'), findsNothing);
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(spy.exitedApp, isFalse);
    });
  });

  testWidgets('score load error offers a way back home', (tester) async {
    await pumpShell(tester, createGameNotifier: _BrokenGameNotifier.new);
    go(tester, '/game');
    await tester.pumpAndSettle();
    expect(find.text('Couldn’t load this game'), findsOneWidget);

    await tester.tap(find.text('Back to Home'));
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);
  });

  group('sheets opened from a tab', () {
    /// Whether a tap at [target]'s centre would reach it.
    bool reachable(WidgetTester tester, Finder target) {
      final box = tester.renderObject(target);
      final result = tester.hitTestOnBinding(tester.getCenter(target));
      return result.path.any((entry) => entry.target == box);
    }

    testWidgets('cover the bottom nav and the ad banner', (tester) async {
      final banners = FakeBanners();
      await pumpShell(tester, overrides: banners.overrides);
      await tester.pumpAndSettle();
      banners.last.completeLoad();
      await tester.pump();

      final ad = find.byKey(const Key('fake-banner-view'));
      final nav = find.byType(ScBottomNav);
      expect(reachable(tester, ad), isTrue);
      expect(reachable(tester, nav), isTrue);

      await tester.ensureVisible(find.text('Start new game'));
      await tester.tap(find.text('Start new game'));
      await tester.pumpAndSettle();
      expect(find.text('New game'), findsOneWidget);

      // The sheet runs to the bottom of the screen, over the nav and the live
      // ad, so neither can be tapped while it is open.
      expect(tester.getRect(find.byType(BottomSheet)).bottom, 844);
      expect(reachable(tester, ad), isFalse);
      expect(reachable(tester, nav), isFalse);

      // The barrier above the sheet still dismisses it.
      await tester.tapAt(const Offset(20, 40));
      await tester.pumpAndSettle();
      expect(find.text('New game'), findsNothing);
      expect(reachable(tester, ad), isTrue);
      expect(banners.viewTaps, 0);
    });
  });
}
