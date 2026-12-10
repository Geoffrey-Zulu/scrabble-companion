# Changelog

All notable changes to Scrabble Companion are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### iOS (in progress on `feature/ios`)

- Ads on iPhone: per-platform banner units (Google's sample unit in debug;
  release builds stay ad-free until the iOS unit is set), the App Tracking
  Transparency prompt text, Google's SKAdNetwork IDs and the export
  compliance flag in `Info.plist`.
- iPhone-only build; opaque full-bleed app icons (`scripts/make_ios_icons.py`).
- App Store screenshots and the tool that renders them
  (`tool/store_screenshots/`).
- iPhone haptics use taps only, never the long system vibration.
- Debug-only `ADMOB_DEBUG_GEOGRAPHY` switch to test the consent form from
  anywhere.
- Privacy policy covers iPhone (IDFA, tracking prompt, iCloud Backup).
- iOS build, test and App Store guide in `docs/ios/`, plus
  `scripts/ios_release.sh`.
- Fixed: the timer's duration picker now uses the app's font.

### Added

- Blank tile tracker: mark which letters of a word were blanks (or already on
  the board); the score screen shows both blanks and what each stands for.
- Tiles card + tracker sheet: tiles left in the bag and every letter not yet
  on the board, counted from the words entered.
- Finish game sheet: who went out + leftover racks, applying the official
  end-of-game adjustment (or skip it).
- Small AdMob banner on Home and Dictionary (Android only; never on the timer
  or score screens). Debug builds always use Google's sample ad unit.
- Google consent prompt for EEA/UK/Swiss users and a Settings → Ad privacy
  choices row where required.
- `app-ads.txt` on the Firebase Hosting site for AdMob app verification.
- Flutter app scaffold (`scrabble_companion`, org `com.geoffreyzulu`) on
  Flutter 3.44 / Dart 3.12.
- Feature-first `lib/` layout with Riverpod bootstrap and go_router shell
  (Home / Timer / Dictionary / Settings).
- Design tokens and ThemeData for light + dark; system theme + text scale.
- Splash, bottom nav, toast host, bottom sheet helper, and core `Sc*` widgets.
- Settings screen with Drift-backed persistence.
- Offline dictionary: NWL2023 + CSW21 + ospd-defs, word checker UI with
  suggestions, favorites, and recent lookups.
- Turn timer with Stopwatch-based countdown, ring UI, durations, warn
  threshold, sound A/B/off, haptics, and pause-on-background.
- Launcher icons installed from `assets/icons/` into Android/iOS; store masters
  under `assets/store/`.
- Audio assets under `assets/audio/`; CI workflow (format, analyze, test).
- Engineering foundation: repository documentation, ADRs, task tracker, lint
  configuration, and design-system import from Claude Design handoff.
- Restored offline `ospd-defs.txt` definitions corpus (was empty placeholder).
- Researched and decided toolchain: Flutter **3.44.6** / Dart **3.12.2** stable.
- Architecture decisions: feature-first Clean Architecture, Riverpod 3,
  go_router, Drift, dual English dictionaries (NWL2023 + CSW21).

- "Start a new game?" prompt when a game is still in progress (Cancel /
  Resume game / Start new).
- Undo for deleting a recent game, plus a "Delete game" screen-reader action.
- Ties: the official tie-break (higher score before the leftover-rack
  adjustment), otherwise the Winner screen and recent games show a tie.
- Dictionary definitions show one line per meaning with its part of speech,
  and forms such as AAHED show the root's definition ("form of AAH").
- Android back goes Home from the Score / Winner screens and other tabs
  instead of closing the app.

### Changed

- Privacy policy (in-app and hosted) now discloses AdMob advertising, the app
  set ID and diagnostics, Android backup, and children's privacy.
- Database schema v2 (turn tile marks + turn kind + game_id indexes) with a
  tested, re-runnable upgrade path from v1, so existing games and settings
  survive the update.
- Word list loads in about a fifth of the time (definitions are parsed on
  lookup) and starts loading right after the splash.
- Ads: sheets now cover the banner; the banner reserves its space before it
  loads (no layout jump) and keeps one ad across tab switches; ad content is
  capped at PG; owner test devices via `--dart-define=ADMOB_TEST_DEVICE_IDS`.
- Higher-contrast secondary text, 44 px touch targets, and screen-reader
  labels / selected states across settings, timer and score keeper.
- Sentence-case buttons and titles ("Add score", "End game", "Start new game").
- Removed unused packages (path, path_provider, sqlite3_flutter_libs,
  mocktail); CI now also builds the Android APK.

### Fixed

- Release builds crashed at launch: the ads SDK's WorkManager 2.7.0 / Room
  2.2.5 shrinker rules let R8 strip the database constructor. WorkManager is
  now pinned to 2.10.5 with a Room keep rule (build 0.3.0+4).
- Tapping blank space in the Add score or End game sheet closed it and lost
  what had been entered.
- The timer did not pause in the background while the Score screen was open;
  changing the duration reset whose turn it was; pausing right at 0:00 left
  the clock stuck at "0:00 Paused".
- TalkBack announced the timer every second.
- Player totals could drift if scores were entered rapidly; finished games
  can no longer be edited or ended twice.
- Dictionary: garbled supplemental definitions (e.g. BOUND), suggestions not
  shortest-first, checks that did nothing while the list was loading, and
  stale results after switching NWL2023 / CSW21.
- Recent lookups saved in the same second could appear out of order.
- Settings could silently stop saving after an unreadable stored value; any
  settings change restarted the whole-app theme animation.
- Score grid overflow with 5–6 players or large text; tile tracker and
  Winner screen button overflow on small phones.
- Turns saved within the same second could reload out of order, making Undo
  remove the wrong turn.
- Timer screen bottom overflow on short viewports (scroll + adaptive ring).
- Narrow-width overflows on Home search hint and Settings chip/text rows.
- Settings gameplay options: title above chips (not side-by-side); chip gaps restored.
- About rows use a simple title/value line (no empty third column).
- Developer card: removed GZ avatar badge.
- Theme light↔dark crossfade (420ms easeInOutCubic) instead of a hard cut.
- Warning audio: Android `resume()` after `stop()` was a no-op - now uses `play()`.
- Haptics: added `VIBRATE` permission + vibrate fallback for OEM impact no-ops.
- Expiry flash is a full-viewport accent blink (not a soft element tint).

### Changed

- Timer duration chips replaced with iOS-style preset wheel
  (30s / 1:00 / 1:30 / 2:00 / 3:00).
- Timer audio backend switched to `just_audio`; Settings A/B taps preview sound.
- Scrabble rules sheet from Home (info icon) and Settings → Scrabble rules;
  `rules.txt` removed after import.
- Timer warning hard-coded at 13s with `sound1.mp3` only (`sound2` removed).
- Timer duration wheel spacing/smoothness; player-name subtitle removed.

### Added

- UI widget test suite under `test/ui/` (home, timer, dictionary, settings, shell).
- Timer warn/expiry sound policy tests (one-shot entry, no loop for long thresholds).

### Notes

- Score keeper feature logic still pending (player chips on timer follow).
- `logo_android/` / `logo_ios/` are unused brand leftovers (not wired into UI).
- Warning clips are ~11–13s stings: play once when crossing `warnAt`, again on
  expiry - they do not loop for the full threshold.
- Timer expiry: double accent screen flash synced with a double haptic pulse
  (respects reduce-motion + haptics setting).


## [0.0.0] - 2026-07-21

### Added

- Initial repository with design prototype handoff, countdown sound assets
  (`sound1.mp3`, `sound2.mp3`), and empty definitions placeholder.
