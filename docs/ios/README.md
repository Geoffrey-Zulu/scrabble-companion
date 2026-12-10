# iOS release: start here

This is the brief for shipping Scrabble Companion on the App Store. It is
written for Claude Code running on a Mac, and for the person working with it
(the **iOS builder**). Read this file to the end before changing anything,
then work through the phases in order.

| File | What it covers |
| --- | --- |
| `docs/ios/README.md` (this file) | Rules, facts, setup, signing, building, uploading, submitting |
| [`test-plan.md`](test-plan.md) | Every check to run, with sound, haptics and ads in detail |
| [`app-store-listing.md`](app-store-listing.md) | Every App Store Connect field: what to type, which file to upload |

## The situation

- The app is a Flutter app that is already live on Google Play (v0.3.0). The
  goal is the same app on the App Store, **iPhone only**.
- The **owner** holds the Apple Developer account (Individual), AdMob and
  Firebase. The owner works on Windows and has no Mac. Steps only the owner
  can do are marked **[owner]**.
- The owner's own Claude also commits to this repo, from Windows. Run
  `git pull` before each session and read new commits on `feature/ios`.
- Android must keep working exactly as it does now.

## Rules

1. **This repository is public.** Never commit `.p8`, `.p12`, `.cer`,
   provisioning profiles, passwords, or `GoogleService-Info.plist`.
   `.gitignore` covers those file types, but read `git status` before every
   commit anyway. Keep the Team ID and key IDs in environment variables,
   not in files.
2. Work on the `feature/ios` branch. Push there; the owner merges it into
   `dev` through a pull request. Never push to `dev` or `main`, never merge
   a pull request, never force-push.
3. Keep Android unchanged. Before every commit run
   `dart format --output=none --set-exit-if-changed lib test tool`,
   `flutter analyze --fatal-infos` and `flutter test`; all three must pass.
   Put iOS-only behaviour behind a `defaultTargetPlatform` check and add a
   test for it (see `test/haptics_service_test.dart`).
4. Commit messages are conventional (`fix(ios): ...`, `docs(ios): ...`).
   Add user-visible changes to `CHANGELOG.md` under *Unreleased*.
5. **Never tap a live ad on your own phone.** AdMob treats it as invalid
   traffic and can suspend the owner's account. Debug builds always use
   Google's sample ads. For TestFlight or App Store builds, register the
   phone as a test device first (test plan, section D).
6. **Test the release build, not only debug.** On Android a crash that only
   happened in release builds got past debug testing. Every TestFlight build
   gets the smoke test in the test plan before anyone submits it.
7. Ask the owner before anything that other people will see: submitting for
   review, releasing, changing price or availability, or replacing listing
   text the owner has already saved.

## Facts

| | |
| --- | --- |
| App name | Scrabble Companion (trademark risk: see `app-store-listing.md`) |
| Bundle ID | `com.geoffreyzulu.scrabbleCompanion` (registered; do not change) |
| Version | From `pubspec.yaml`, `version: 0.3.0+4`: version 0.3.0, build 4. Each upload needs a new build number. |
| Devices | iPhone only (`TARGETED_DEVICE_FAMILY = 1`). It still runs on iPads in iPhone mode, and App Review may test it there. |
| Minimum iOS | 13.0. Apple's current floor is 13; from April 2027 uploads need the iOS 27 SDK and iOS 15 minimum. |
| Flutter | 3.44.x stable, Dart 3.12. Use the same version (`flutter --version`). |
| Xcode | 26 or later. Since 28 April 2026 App Store Connect only accepts builds made with the iOS 26 SDK or later. |
| Native plugins | `google_mobile_ads` 9.2 (AdMob banner and the UMP consent SDK), `just_audio` and `audio_session` (timer chime), `wakelock_plus` (screen stays on while the timer runs), `url_launcher` (email and WhatsApp links), `drift_flutter` (SQLite) |
| Privacy policy | https://scrabble-companion-gz.web.app |
| app-ads.txt | https://scrabble-companion-gz.web.app/app-ads.txt (already live) |

## Already done on this branch

Everything below was made and tested on Windows. Nothing iOS-native has
been built yet, so expect small fixes on the first Mac build.

- **Ads on iOS.** `lib/core/ads/ad_ids.dart` has a banner unit per platform.
  iOS debug builds show Google's sample banner. iOS release builds show no
  ads until `_releaseBannerIos` holds the real unit, so an early TestFlight
  build is safe.
- **`ios/Runner/Info.plist`**: `NSUserTrackingUsageDescription` (the text
  in the tracking prompt), `ITSAppUsesNonExemptEncryption = NO`, and
  Google's 50 `SKAdNetworkItems`. `GADApplicationIdentifier` is still
  Google's **sample** ID; it is replaced once the owner registers the iOS
  app in AdMob.
- **Consent testing from anywhere**: run a debug build with
  `--dart-define=ADMOB_DEBUG_GEOGRAPHY=eea` (test plan, section D).
- **Haptics**: on iPhone the app no longer calls `HapticFeedback.vibrate()`,
  which is a long system buzz there. Impacts only.
- **iPhone only**: the Xcode project's device family is now `1`.
- **App icon**: the old icons had transparent rounded corners, which App
  Store Connect rejects. `scripts/make_ios_icons.py` rebuilt every size as
  an opaque square; iOS rounds the corners itself.
- **Store screenshots**: `assets/store/ios/screenshots/` (see the listing
  doc). To regenerate them run
  `flutter test tool/store_screenshots/app_store_screenshots_test.dart`
  and then `python tool/store_screenshots/frame_screenshots.py`.
- **Privacy policy** covers iPhone (IDFA, tracking prompt, iCloud Backup),
  both in the app and on the website. The owner deploys the website.
- **Release script**: `scripts/ios_release.sh` with `ios/ExportOptions.plist`.
  It has not been run on a Mac yet; fix it and commit if a step fails.

## Phase 0: set up the Mac

```bash
xcodebuild -version          # Xcode 26.x or later
flutter --version            # Flutter 3.44.x, Dart 3.12.x
git clone https://github.com/Geoffrey-Zulu/scrabble-companion.git
cd scrabble-companion
git checkout feature/ios && git pull
flutter pub get
flutter analyze --fatal-infos && flutter test      # all must pass
flutter precache --ios
```

The first iOS build creates `ios/Podfile` and `ios/Podfile.lock` (or, if
Flutter uses Swift Package Manager for these plugins, edits to
`ios/Runner.xcodeproj`). Commit those generated changes, with one short
commit that says what generated them.

CocoaPods note: since 2 December 2026 the CocoaPods trunk is read-only.
Pods that already exist still install, so `pod install` should work for
these plugin versions. If it fails, try
`flutter config --enable-swift-package-manager` and build again, then
record what worked in this file.

## Phase 1: Simulator

No signing is needed for the Simulator.

```bash
open -a Simulator
flutter devices
flutter run -d "iPhone 17 Pro"     # or any iPhone simulator listed
```

Then work through **test plan, sections A and B**. Fix anything that
breaks, with a test where possible, and commit.

## Phase 2: accounts and signing

The owner's membership is **Individual**. Apple does not let anyone else
join an individual account's development team, so the builder cannot sign
with their own Apple ID. Apple's own wording: "Certificates, Identifiers &
Profiles is only available to Account Holders and members of an
organization's team." The workaround is an App Store Connect API key, which
lets Xcode sign and upload on the owner's behalf.

1. **[owner]** Enrol in the Apple Developer Program if not done yet
   (developer.apple.com/programs, US$99 a year).
2. **[owner]** App Store Connect → **Users and Access** → **+**. Add the
   builder's Apple ID email with the **App Manager** role, with access to
   this app. The builder accepts the email invite. This gives TestFlight,
   the listing and builds, but not signing.
3. **[owner]** App Store Connect → Users and Access → **Integrations** →
   **App Store Connect API**. The first time, click *Request Access*. Then
   **Team Keys** → **Generate API Key**. Name it "iOS builds" and give it
   **Admin** access, which signing needs. Download the `.p8` file: Apple
   lets you download it only once. Note the **Key ID** (in the list) and
   the **Issuer ID** (above the list).
4. **[owner]** Find the **Team ID**: developer.apple.com → Account →
   Membership details.
5. **[owner]** Send the `.p8`, Key ID, Issuer ID and Team ID to the builder
   privately: in person, a password manager share, or an end-to-end
   encrypted chat. Never through GitHub. The key can be revoked at any time
   on the same page; revoke it when the collaboration ends.
6. Builder, on the Mac:

   ```bash
   mkdir -p ~/.appstoreconnect/private_keys
   mv ~/Downloads/AuthKey_<KEYID>.p8 ~/.appstoreconnect/private_keys/
   chmod 600 ~/.appstoreconnect/private_keys/AuthKey_<KEYID>.p8
   mkdir -p ~/.config/scrabble-companion
   cat > ~/.config/scrabble-companion/ios.env <<'ENV'
   export APPLE_TEAM_ID=XXXXXXXXXX
   export ASC_KEY_ID=XXXXXXXXXX
   export ASC_ISSUER_ID=xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx
   ENV
   ```

   This file lives outside the repo. Load it with
   `source ~/.config/scrabble-companion/ios.env` before running the
   release script.
7. Builder: check that signing works by building without uploading:

   ```bash
   source ~/.config/scrabble-companion/ios.env
   UPLOAD=0 ALLOW_SAMPLE_ADMOB_ID=1 scripts/ios_release.sh
   ```

   With `-allowProvisioningUpdates` and the key, Xcode should create the
   *Apple Distribution* certificate and an App Store profile in the owner's
   account. Apple's docs don't spell out that a key can do this, so treat
   the first run as the test. If it fails with a signing or permission
   error:
   - confirm the key is a **Team** key with **Admin** access (not an
     individual key);
   - otherwise fall back to manual signing. Create a certificate signing
     request on the Mac (Keychain Access → Certificate Assistant → Request
     a Certificate From a Certificate Authority, saved to disk). The
     **[owner]** uploads it at developer.apple.com → Certificates → **+** →
     *Apple Distribution*, then creates a profile under Profiles → **+** →
     *App Store Connect* for this bundle ID, and sends back the `.cer` and
     `.mobileprovision`. Double-click both on the Mac, set the Runner
     target to manual signing with that profile, and remove
     `CODE_SIGN_STYLE=Automatic` from the archive step of the script.

**Debug builds on your own iPhone.** The owner's team can't add your
phone, so use your free Apple ID:

- In Xcode, open `ios/Runner.xcworkspace`, select **Runner** → **Signing &
  Capabilities**, choose your *Personal Team*, and change the bundle ID to
  something like `com.<you>.scrabbleCompanion.dev`. Then run
  `flutter run -d <your iPhone>`.
- These two edits are **local only**. Before every commit run
  `git restore ios/Runner.xcodeproj/project.pbxproj`, or leave that file
  out of the commit.
- Free-account installs expire after 7 days.
- For release-build testing use TestFlight (Phase 5). It installs the real
  signed build.

## Phase 3: test on a real iPhone

Work through **test plan, section C** with a debug build on your phone,
then **section D** (ads and consent). Sound and haptics only behave
realistically on hardware, so they can't be signed off on the Simulator.

## Phase 4: App Store Connect record and listing

Follow [`app-store-listing.md`](app-store-listing.md). The **[owner]**
creates the app record (step 1 there) unless the builder's role allows it;
the builder can fill in the rest. Leave every item marked "owner decides"
for the owner.

## Phase 5: upload to TestFlight

```bash
git pull                                      # the owner may have pushed AdMob IDs
source ~/.config/scrabble-companion/ios.env
scripts/ios_release.sh                        # checks, archive, sign, upload
```

- The build number comes from `pubspec.yaml` (`+4`). Every upload must use
  a new one, for example `BUILD_NUMBER=5 scripts/ios_release.sh`. Note the
  number used in the pull request.
- If `Info.plist` still has the sample AdMob app ID, the script stops.
  Before the real IDs exist, set `ALLOW_SAMPLE_ADMOB_ID=1` for test builds
  only. Never submit a build for review with the sample ID.
- After processing (5 to 30 minutes) the build appears under **TestFlight**.
  Add yourself and the owner (if they have an iPhone) as internal testers,
  install with the TestFlight app, and run the **release smoke test** (test
  plan, section E).

## Phase 6: submit for review

Only after the owner says go.

1. The release smoke test (section E) passed on the exact build being
   submitted.
2. `GADApplicationIdentifier` and `_releaseBannerIos` hold the real iOS
   values, unless the owner decided to launch without iOS ads.
3. Every field in `app-store-listing.md` is filled in, including App
   Privacy and the age rating.
4. On the version page select the build, then **Add for Review** →
   **Submit**. Choose **manual release**, so the owner decides when it goes
   live.
5. If Apple rejects it, paste the full rejection message into the pull
   request and fix it on `feature/ios`. Name changes and anything about the
   trademark go to the owner.

## Phase 7: after approval

- **[owner]** presses **Release**.
- **[owner]** in AdMob: open the iOS app → App settings → link it to the
  App Store listing. AdMob then finds `app-ads.txt` through the website URL
  in the listing, which is why the listing URLs use
  `scrabble-companion-gz.web.app`.
- Over the first days, check the **AdMob** request numbers and **App Store
  Connect → App Analytics → Crashes**.
- Tag the release and update `CHANGELOG.md` and `docs/release_process.md`
  if the process changed.

## Waiting on the owner

| Item | Needed for |
| --- | --- |
| iOS AdMob app ID and banner unit ID | Phase 6 (the owner's Claude puts them in `Info.plist` and `ad_ids.dart`) |
| AdMob: iOS app added to the GDPR and US-states messages, an **IDFA explainer** message created, max ad content rating set | Section D of the test plan |
| API key, Key ID, Issuer ID, Team ID | Phase 2 |
| App name decision (trademark) | Phase 4 |
| Age rating, content rights, copyright line | Phase 4 |
| Deploying the updated privacy policy website | Before submitting |

## When things break

| Symptom | Try |
| --- | --- |
| `pod install` errors, missing modules | `cd ios && pod repo update && pod install`, then `flutter clean && flutter pub get` |
| App crashes at launch, log mentions `GADApplicationIdentifier` | The key must stay in `Info.plist`, even with the sample ID |
| App crashes when the tracking prompt should appear | `NSUserTrackingUsageDescription` missing from the built Info.plist |
| Upload rejected: icon has alpha channel | Run `python scripts/make_ios_icons.py` and rebuild |
| Email ITMS-91053 (missing privacy manifest reasons) | Add `ios/Runner/PrivacyInfo.xcprivacy` in Xcode (File → New → File → App Privacy) to the Runner target and declare the API and reason named in the email. Plugins ship their own manifests, so only do this if Apple asks. Xcode → Organizer → right-click the archive → *Generate Privacy Report* shows what is declared. |
| Upload rejected: build number already used | Raise `BUILD_NUMBER` |
| Warning chime silent on the phone | Test plan, section C, sound table, rows 1 and 2 |
