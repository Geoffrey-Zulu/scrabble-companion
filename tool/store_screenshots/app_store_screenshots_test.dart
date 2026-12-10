// Renders App Store screenshots from the real app with sample games.
//
//   flutter test tool/store_screenshots/app_store_screenshots_test.dart
//
// Writes raw screens to assets/store/ios/screenshots/raw/<size>/. Then
// `python tool/store_screenshots/frame_screenshots.py` adds the captions.
// See docs/ios/app-store-assets.md.
//
// Runs on any OS (no simulator needed). Inter stands in for SF Pro, which
// can't be bundled; on a phone the app uses SF Pro.

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:scrabble_companion/app/app.dart';
import 'package:scrabble_companion/core/ads/ads_controller.dart';
import 'package:scrabble_companion/core/providers.dart';
import 'package:scrabble_companion/core/services/haptics_service.dart';
import 'package:scrabble_companion/core/services/sound_service.dart';
import 'package:scrabble_companion/core/services/timer_wake_lock.dart';
import 'package:scrabble_companion/core/settings/app_settings.dart';
import 'package:scrabble_companion/core/settings/settings_notifier.dart';
import 'package:scrabble_companion/data/dictionary/lexicon.dart';
import 'package:scrabble_companion/data/dictionary/lexicon_loader.dart';
import 'package:scrabble_companion/data/local/app_database.dart';
import 'package:scrabble_companion/data/repositories/game_repository.dart';
import 'package:scrabble_companion/features/dictionary/application/dictionary_controller.dart';
import 'package:scrabble_companion/features/timer/application/timer_notifier.dart';

/// App Store iPhone display sizes, in points at 3x.
const _devices = <String, Size>{
  // 6.9" (iPhone 16/17 Pro Max): 1320 x 2868 px.
  '6.9in': Size(440, 956),
  // 6.3" (iPhone 16/17 Pro): 1206 x 2622 px.
  '6.3in': Size(402, 874),
};

const _pixelRatio = 3.0;
const _safeTop = 62.0;
const _safeBottom = 34.0;

final _outRoot = Directory('assets/store/ios/screenshots/raw');
final _boundary = GlobalKey();

late Lexicon _lexicon;

void main() {
  setUpAll(() async {
    await _loadFonts();
    String read(String path) => File(path).readAsStringSync();
    // A test in all but folder: tool/ keeps it out of the normal test run.
    // ignore: invalid_use_of_visible_for_testing_member
    _lexicon = buildLexicon(
      DictionaryLocale.northAmerican,
      read(LexiconLoader.primaryAsset(DictionaryLocale.northAmerican)),
      read(LexiconLoader.supplementAsset),
    );
  });

  for (final MapEntry(key: device, value: size) in _devices.entries) {
    group(device, () {
      _scene(device, size, '01-score-sheet', (tester, ctx) async {
        await _seedActiveGame(ctx.repo);
        await _boot(tester, ctx, size);
        _router(tester).go('/game');
        await _settle(tester);
      });

      _scene(device, size, '02-add-score-blank', (tester, ctx) async {
        // One blank still in the bag, so ZEPHYR can take it.
        await _seedActiveGame(ctx.repo, blanksPlayed: 1);
        await _boot(tester, ctx, size);
        _router(tester).go('/game');
        await _settle(tester);
        // Sam's turn: ZEPHYR for 42 with the Y played as a blank.
        await tester.tap(find.text('Add').at(1));
        await _settle(tester);
        for (final key in ['4', '2']) {
          await tester.tap(find.text(key).last);
          await tester.pump();
        }
        await tester.enterText(find.byType(TextField).first, 'zephyr');
        await tester.tap(find.byTooltip('Check word'));
        FocusManager.instance.primaryFocus?.unfocus();
        await _settle(tester);
        await tester.tap(find.text('Blank'));
        await tester.pump();
        await tester.tap(find.text('Y').last);
        await _settle(tester);
      });

      _scene(
        device,
        size,
        '03-turn-timer',
        (tester, ctx) async {
          await _seedActiveGame(ctx.repo);
          await _boot(tester, ctx, size);
          _router(tester).go('/timer');
          await _settle(tester);
          final timer = _container(tester).read(timerProvider.notifier);
          await timer.resumeOrStart();
          ctx.stopwatch.elapsedMs = 22600;
          await tester.pump(const Duration(milliseconds: 120));
          await tester.pump(const Duration(milliseconds: 400));
        },
        after: (tester) =>
            _container(tester).read(timerProvider.notifier).pause(),
      );

      _scene(device, size, '04-dictionary', (tester, ctx) async {
        await _boot(tester, ctx, size);
        _router(tester).go('/dictionary');
        await _settle(tester);
        await tester.enterText(find.byType(TextField).first, 'qi');
        await _container(
          tester,
        ).read(dictionaryControllerProvider.notifier).check();
        FocusManager.instance.primaryFocus?.unfocus();
        await _settle(tester);
      });

      _scene(device, size, '05-tiles-left', (tester, ctx) async {
        await _seedActiveGame(ctx.repo);
        await _boot(tester, ctx, size);
        _router(tester).go('/game');
        await _settle(tester);
        await tester.tap(find.textContaining('in bag').first);
        await _settle(tester);
      });

      _scene(device, size, '06-end-game', (tester, ctx) async {
        await _seedActiveGame(ctx.repo, finalRound: true);
        await _boot(tester, ctx, size);
        _router(tester).go('/game');
        await _settle(tester);
        await tester.tap(find.text('End game'));
        await _settle(tester);
        // The "Who went out?" chip, not the rack row below it.
        await tester.tap(
          find
              .descendant(of: find.byType(Wrap), matching: find.text('Maya'))
              .last,
        );
        await tester.pump();
        for (final (name, rack) in [('Sam', 'QI'), ('Jo', 'E')]) {
          final row = find.ancestor(
            of: find.text(name).last,
            matching: find.byType(Row),
          );
          await tester.enterText(
            find.descendant(of: row.first, matching: find.byType(TextField)),
            rack,
          );
        }
        FocusManager.instance.primaryFocus?.unfocus();
        await _settle(tester);
      });

      _scene(device, size, '07-home-dark', (tester, ctx) async {
        await _seedHistory(ctx.db, ctx.repo);
        await _seedActiveGame(ctx.repo);
        tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        await _boot(tester, ctx, size, themeMode: AppThemeMode.dark);
      }, dark: true);
    });
  }
}

class _Ctx {
  _Ctx()
    : db = AppDatabase(NativeDatabase.memory()),
      stopwatch = _FakeStopwatch();

  final AppDatabase db;
  final _FakeStopwatch stopwatch;
  GameRepository get repo => GameRepository(db);
}

void _scene(
  String device,
  Size size,
  String name,
  Future<void> Function(WidgetTester tester, _Ctx ctx) build, {
  bool dark = false,
  Future<void> Function(WidgetTester tester)? after,
}) {
  testWidgets(name, (tester) async {
    final ctx = _Ctx();
    tester.view
      ..physicalSize = size * _pixelRatio
      ..devicePixelRatio = _pixelRatio
      ..padding = const FakeViewPadding(
        top: _safeTop * _pixelRatio,
        bottom: _safeBottom * _pixelRatio,
      )
      ..viewPadding = const FakeViewPadding(
        top: _safeTop * _pixelRatio,
        bottom: _safeBottom * _pixelRatio,
      );
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    debugDisableShadows = false;
    try {
      _statusBarDark = dark;
      await build(tester, ctx);
      await _capture(tester, File('${_outRoot.path}/$device/$name.png'));
      await after?.call(tester);
      // Unmount before closing the database so nothing queries a closed one.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    } finally {
      debugDisableShadows = true;
      debugDefaultTargetPlatformOverride = null;
      tester.view.reset();
      await ctx.db.close();
    }
  });
}

var _statusBarDark = false;

Future<void> _boot(
  WidgetTester tester,
  _Ctx ctx,
  Size size, {
  AppThemeMode themeMode = AppThemeMode.light,
}) async {
  await tester.pumpWidget(
    RepaintBoundary(
      key: _boundary,
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Stack(
          children: [
            ProviderScope(
              overrides: [
                appDatabaseProvider.overrideWithValue(ctx.db),
                adsGatewayProvider.overrideWithValue(const NoAdsGateway()),
                soundServiceProvider.overrideWithValue(SilentSoundService()),
                hapticsServiceProvider.overrideWithValue(
                  HapticsService(isEnabled: () => false),
                ),
                lexiconProvider.overrideWith((ref) async => _lexicon),
                settingsProvider.overrideWith(
                  () => _FixedSettings(AppSettings(themeMode: themeMode)),
                ),
                timerStopwatchProvider.overrideWithValue(() => ctx.stopwatch),
                timerWakeLockProvider.overrideWith((ref) {}),
              ],
              child: const ScrabbleApp(),
            ),
            const Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 54,
              child: IgnorePointer(child: _StatusBar()),
            ),
            const Positioned(
              left: 0,
              right: 0,
              bottom: 8,
              child: IgnorePointer(child: _HomeIndicator()),
            ),
          ],
        ),
      ),
    ),
  );
  // Let the splash play out.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 1200));
  await _settle(tester);
}

Future<void> _settle(WidgetTester tester) async {
  // Drift streams resolve on real microtasks.
  await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  await tester.pumpAndSettle();
}

GoRouter _router(WidgetTester tester) =>
    GoRouter.of(tester.element(find.byType(Navigator).first));

ProviderContainer _container(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(ScrabbleApp)));

Future<void> _capture(WidgetTester tester, File out) async {
  final boundary =
      _boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final bytes = await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: _pixelRatio);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return data!.buffer.asUint8List();
  });
  out.parent.createSync(recursive: true);
  out.writeAsBytesSync(bytes!);
}

// --- Sample data -----------------------------------------------------------

/// Maya, Sam and Jo, a few rounds in. Returns the game id.
Future<String> _seedActiveGame(
  GameRepository repo, {
  bool finalRound = false,
  int blanksPlayed = 2,
}) async {
  final game = await repo.createGame(['Maya', 'Sam', 'Jo']);
  final turns = <(int, int, String?, String?)>[
    (0, 30, 'FJORD', null),
    (1, 26, 'QUAINT', null),
    (2, 22, 'JIVE', null),
    (0, 36, 'OXEN', '_...'),
    (1, 74, 'RETAINS', '...?...'),
    (2, 28, 'HAZY', null),
    (0, 33, 'GLOWED', null),
    (1, 0, null, null),
    (2, 64, 'TOURING', blanksPlayed > 1 ? '?......' : null),
    (0, 19, 'VEX', '.._'),
    if (finalRound) ...[
      (1, 42, 'ZEPHYR', '....?.'),
      (2, 18, 'BOW', null),
      (0, 24, 'DUCT', null),
    ],
  ];
  for (final (seat, points, word, marks) in turns) {
    await repo.addTurn(
      gameId: game.id,
      playerSeat: seat,
      points: points,
      word: word,
      tileMarks: marks,
    );
  }
  return game.id;
}

/// Finished games for the Recent list, spread over the past week.
Future<void> _seedHistory(AppDatabase db, GameRepository repo) async {
  final now = DateTime.now();
  final games = <(List<String>, List<int>, Duration)>[
    (['Maya', 'Sam'], [412, 368], const Duration(days: 1, hours: 3)),
    (['Jo', 'Maya', 'Sam'], [301, 355, 287], const Duration(days: 3)),
    (['Priya', 'Jo'], [389, 402], const Duration(days: 6)),
  ];
  for (final (names, totals, ago) in games) {
    final game = await repo.createGame(names);
    for (var seat = 0; seat < names.length; seat++) {
      // Split each total over a few turns so the history looks real.
      final parts = [totals[seat] ~/ 3, totals[seat] ~/ 3];
      parts.add(totals[seat] - parts[0] - parts[1]);
      for (final points in parts) {
        await repo.addTurn(gameId: game.id, playerSeat: seat, points: points);
      }
    }
    await repo.endGame(game.id);
    final started = now.subtract(ago);
    await (db.update(db.games)..where((g) => g.id.equals(game.id))).write(
      GamesCompanion(
        startedAt: Value(started),
        endedAt: Value(started.add(const Duration(minutes: 54))),
      ),
    );
  }
}

class _FixedSettings extends SettingsNotifier {
  _FixedSettings(this._initial);

  final AppSettings _initial;

  @override
  AppSettings build() => _initial;
}

class _FakeStopwatch implements Stopwatch {
  int elapsedMs = 0;
  var _running = false;

  @override
  int get elapsedMilliseconds => elapsedMs;

  @override
  bool get isRunning => _running;

  @override
  void start() => _running = true;

  @override
  void stop() => _running = false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// --- iOS chrome ------------------------------------------------------------

class _StatusBar extends StatelessWidget {
  const _StatusBar();

  @override
  Widget build(BuildContext context) {
    final color = _statusBarDark ? Colors.white : Colors.black;
    return Padding(
      padding: const EdgeInsets.fromLTRB(52, 18, 34, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '9:41',
            style: TextStyle(
              fontFamily: 'CupertinoSystemText',
              fontSize: 17,
              fontWeight: FontWeight.w600,
              color: color,
              height: 1.25,
            ),
          ),
          const Spacer(),
          Padding(
            padding: const EdgeInsets.only(top: 5),
            child: CustomPaint(
              size: const Size(78, 13),
              painter: _StatusIconsPainter(color),
            ),
          ),
        ],
      ),
    );
  }
}

/// Signal bars, Wi-Fi and a full battery, drawn to iOS proportions.
class _StatusIconsPainter extends CustomPainter {
  _StatusIconsPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final fill = Paint()..color = color;
    // Signal: four bars, 3 wide, 1.5 apart, rising.
    for (var i = 0; i < 4; i++) {
      final h = 4.0 + i * 2.7;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(i * 4.6, 12 - h, 3, h),
          const Radius.circular(1),
        ),
        fill,
      );
    }
    // Wi-Fi: three arcs and a dot, fanning up from (30, 12).
    final wifi = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.1
      ..strokeCap = StrokeCap.round;
    const center = Offset(31.5, 12);
    for (final r in [4.8, 8.4]) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: r),
        -2.36,
        1.57,
        false,
        wifi,
      );
    }
    canvas.drawCircle(center.translate(0, -1.2), 1.6, fill);
    // Battery: rounded body, fill, and the terminal nub.
    const body = Rect.fromLTWH(47, 0.5, 25, 12);
    canvas
      ..drawRRect(
        RRect.fromRectAndRadius(body, const Radius.circular(3.8)),
        Paint()
          ..color = color.withValues(alpha: 0.4)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      )
      ..drawRRect(
        RRect.fromRectAndRadius(body.deflate(2), const Radius.circular(2)),
        fill,
      )
      ..drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(73.3, 4.5, 1.6, 4),
          const Radius.circular(1),
        ),
        Paint()..color = color.withValues(alpha: 0.4),
      );
  }

  @override
  bool shouldRepaint(_StatusIconsPainter old) => old.color != color;
}

class _HomeIndicator extends StatelessWidget {
  const _HomeIndicator();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 140,
        height: 5,
        decoration: BoxDecoration(
          color: _statusBarDark ? Colors.white : Colors.black,
          borderRadius: BorderRadius.circular(3),
        ),
      ),
    );
  }
}

// --- Fonts -----------------------------------------------------------------

/// Inter for every family the theme asks for (SF Pro on a phone), plus the
/// icon fonts from the bundle.
Future<void> _loadFonts() async {
  const dir = 'tool/store_screenshots/fonts';
  final inter = [
    for (final weight in ['Light', 'Regular', 'Medium', 'SemiBold', 'Bold'])
      File('$dir/Inter-$weight.ttf').readAsBytesSync(),
  ];
  for (final family in [
    'CupertinoSystemText',
    'CupertinoSystemDisplay',
    '.SF Pro Text',
    '.SF Pro Display',
    '.SF UI Text',
    '.SF UI Display',
    'Roboto',
  ]) {
    final loader = FontLoader(family);
    for (final bytes in inter) {
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
    }
    await loader.load();
  }

  final manifest =
      json.decode(await rootBundle.loadString('FontManifest.json'))
          as List<dynamic>;
  for (final entry in manifest.cast<Map<String, dynamic>>()) {
    final loader = FontLoader(entry['family'] as String);
    for (final font in (entry['fonts'] as List).cast<Map<String, dynamic>>()) {
      loader.addFont(rootBundle.load(font['asset'] as String));
    }
    await loader.load();
  }
}
