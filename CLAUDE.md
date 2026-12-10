# Scrabble Companion: notes for Claude

Flutter app (Riverpod, go_router, Drift), live on Google Play, with an
iOS release in progress.

## iOS work starts here

If you are working on the iOS version, read
[`docs/ios/README.md`](docs/ios/README.md) first and follow it. It covers
the rules, signing, building, testing ([`docs/ios/test-plan.md`](docs/ios/test-plan.md))
and the App Store listing ([`docs/ios/app-store-listing.md`](docs/ios/app-store-listing.md)).

## Always

- The repository is **public**. Never commit keys, certificates,
  provisioning profiles, keystores, `key.properties`, Firebase config files
  or passwords. Read `git status` before committing.
- Before every commit run
  `dart format --output=none --set-exit-if-changed lib test tool`,
  `flutter analyze --fatal-infos` and `flutter test`. All three must pass.
- Branch from `dev`, open pull requests into `dev`. Never push to `dev` or
  `main`, never merge a pull request, never force-push. The owner merges.
- Conventional commit messages. Add user-visible changes to
  `CHANGELOG.md` under *Unreleased*.
- Never tap a live ad on a real device (AdMob invalid traffic). Debug builds
  use Google's sample ads; release builds on your own phone need it
  registered as a test device first.
- Test release builds, not only debug: a release-only crash once reached
  Google Play's pre-launch check.
- Keep Android and iOS behaviour the same unless a platform difference is
  intended. Put an intended difference behind `defaultTargetPlatform`, with
  a test.

More: [`docs/CONTRIBUTING.md`](docs/CONTRIBUTING.md),
[`docs/architecture.md`](docs/architecture.md),
[`docs/release_process.md`](docs/release_process.md).
