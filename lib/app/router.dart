import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/ads/banner_ad_slot.dart';
import '../core/design/design.dart';
import '../core/services/haptics_service.dart';
import '../core/widgets/sc_bottom_nav.dart';
import '../core/widgets/sc_toast.dart';
import '../features/dictionary/presentation/dictionary_screen.dart';
import '../features/home/presentation/home_screen.dart';
import '../features/score_keeper/application/game_notifier.dart';
import '../features/score_keeper/domain/game_models.dart';
import '../features/score_keeper/presentation/score_screen.dart';
import '../features/score_keeper/presentation/winner_screen.dart';
import '../features/settings/presentation/settings_screen.dart';
import '../features/timer/presentation/mini_timer_bar.dart';
import '../features/timer/presentation/timer_screen.dart';

final GlobalKey<NavigatorState> _rootNavigatorKey = GlobalKey<NavigatorState>(
  debugLabel: 'root',
);

CustomTransitionPage<void> _fadeUpPage({
  required LocalKey key,
  required Widget child,
  Duration duration = AppMotion.fadeIn,
}) {
  return CustomTransitionPage<void>(
    key: key,
    child: child,
    transitionDuration: duration,
    reverseTransitionDuration: AppMotion.fadeIn,
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: AppMotion.emphasized,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.035),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      );
    },
  );
}

GoRouter createAppRouter({String initialLocation = '/home'}) {
  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: initialLocation,
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return AppShell(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/home',
                name: 'home',
                builder: (context, state) => const HomeScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/timer',
                name: 'timer',
                builder: (context, state) => const TimerScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/dictionary',
                name: 'dictionary',
                builder: (context, state) => const DictionaryScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/settings',
                name: 'settings',
                builder: (context, state) => const SettingsScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: '/game',
        name: 'game',
        pageBuilder: (context, state) => _fadeUpPage(
          key: state.pageKey,
          child: const _BackToHome(child: ScoreScreen()),
        ),
      ),
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: '/game/winner',
        name: 'game-winner',
        pageBuilder: (context, state) {
          final game = state.extra;
          final child = game is ActiveGame
              // Back acts like the winner screen's Done button.
              ? _BackToHome(
                  clearFinishedGame: true,
                  child: WinnerScreen(game: game),
                )
              : const _BackToHome(child: ScoreScreen());
          return _fadeUpPage(
            key: state.pageKey,
            child: child,
            duration: AppMotion.pop,
          );
        },
      ),
    ],
  );
}

/// Android back on a full-screen game route goes Home instead of closing the
/// app: these routes are opened with go(), so nothing sits beneath them. An
/// open sheet is a route above this one, so back closes it first.
class _BackToHome extends ConsumerWidget {
  const _BackToHome({required this.child, this.clearFinishedGame = false});

  final Widget child;

  /// Drop the finished game from memory first, as the winner screen's Done
  /// button does.
  final bool clearFinishedGame;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) {
          return;
        }
        if (clearFinishedGame) {
          await ref.read(gameProvider.notifier).clearActiveFromMemory();
        }
        if (context.mounted) {
          context.go('/home');
        }
      },
      child: child,
    );
  }
}

class AppShell extends ConsumerWidget {
  const AppShell({required this.navigationShell, super.key});

  final StatefulNavigationShell navigationShell;

  /// Banner shows on Home and Dictionary only - never on the timer or while
  /// scoring (the score screen sits outside the shell).
  static const _bannerTabs = {0, 2};

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final onTimerTab = navigationShell.currentIndex == 1;
    final showBanner = _bannerTabs.contains(navigationShell.currentIndex);
    final onHome = navigationShell.currentIndex == 0;
    // Back on another tab returns to Home; back on Home leaves the app.
    return PopScope(
      canPop: onHome,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          navigationShell.goBranch(0);
        }
      },
      child: Scaffold(
        body: Stack(
          children: [
            Column(
              children: [
                if (!onTimerTab)
                  const SafeArea(bottom: false, child: MiniTimerBar()),
                Expanded(child: navigationShell),
              ],
            ),
            const ScToastHost(),
          ],
        ),
        // The banner lives in the bottom bar slot so the keyboard covers it
        // rather than pushing it up under the user's thumbs while typing.
        bottomNavigationBar: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Always mounted so one loaded ad survives tab switches; it only
            // takes space on the banner tabs.
            BannerAdSlot(visible: showBanner),
            ScBottomNav(
              currentIndex: navigationShell.currentIndex,
              onTap: (index) {
                ref.read(hapticsServiceProvider).selection();
                navigationShell.goBranch(
                  index,
                  initialLocation: index == navigationShell.currentIndex,
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
