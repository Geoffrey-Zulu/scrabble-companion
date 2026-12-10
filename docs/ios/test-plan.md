# iOS test plan

Run the sections in order. Section A runs on any computer. B needs the
Simulator. C and D need a real iPhone. E is repeated for every TestFlight
build. Record results in the pull request as a copy of the checklists with
each box ticked or marked ✗ with a note.

Use an iPhone with a Dynamic Island if you can (iPhone 14 Pro or later),
plus one smaller or older model if available.

## A. Automated checks (every commit)

```bash
dart format --output=none --set-exit-if-changed lib test tool
flutter analyze --fatal-infos
flutter test                          # about 280 tests, all must pass
```

The Dart tests cover the game rules, scoring, tile tracking, the timer
clock (warning at 10 s, expiry, pause on background), dictionary parsing,
settings, ads consent flow, the per-platform ad units
(`test/ads_controller_test.dart`) and iPhone vs Android haptics
(`test/haptics_service_test.dart`). They can't cover native audio, real
haptics, the wake lock or the ad SDKs; sections C and D do.

Store screenshots (only when the UI changed):

```bash
flutter test tool/store_screenshots/app_store_screenshots_test.dart
python3 tool/store_screenshots/frame_screenshots.py     # needs: pip3 install pillow
```

Look at every PNG in `assets/store/ios/screenshots/6.9in/` before
committing them.

## B. Simulator (debug build)

`flutter run -d "iPhone 17 Pro"`. Debug builds use Google's sample ads.

**Launch and layout**
- [ ] Splash plays, then Home. No red error screens, no yellow-black overflow stripes on any screen.
- [ ] Nothing sits under the Dynamic Island or the status bar; nothing sits under the home indicator (look at *End game* and *Add score*).
- [ ] Bottom tab bar: Home, Timer, Dictionary, Settings all open.

**Score keeper**
- [ ] *Start new game* → 3 players with names → *Start game*.
- [ ] *Add* on a player → keypad 42 → type `zephyr` → *Check word* icon shows valid → *Blank* → tap `Y` → *Add score*. The blank appears in the Blanks card.
- [ ] The *Blanks · N in bag* card opens the Tiles sheet; counts look right.
- [ ] Tap a turn in Round history → edit it → totals update. *Undo* removes the last turn.
- [ ] Word field: the keyboard opens and the sheet stays usable above it. Return and tapping outside both close the keyboard.
- [ ] *End game* → pick who went out → type racks (`QI`, `E`) → *End game* → winner screen → *Done* → the game is in Recent games.
- [ ] Recent game → delete → *Undo* in the toast brings it back.
- [ ] *Start new game* while a game is in progress asks first.
- [ ] Swipe right from the left edge on the score and winner screens: it goes Home or does nothing; it never shows a blank screen.
- [ ] Swipe down on each bottom sheet closes it.

**Timer**
- [ ] Duration picker shows 0:30 to 3:00 and scrolls smoothly.
- [ ] Start, pause, resume, reset, next player. The mini timer bar on the score screen mirrors the Timer tab.
- [ ] At 0:10 the ring and text change to the warning look; at 0:00 "Time's up".

**Dictionary**
- [ ] `qi` → valid, 11 points, definition. `qin` → not valid. Favourite star, copy, Recent list all work.
- [ ] Settings → Dictionary → **CSW21** → `zo` is valid (it isn't in NWL2023); switch back to **NWL2023**.

**Settings**
- [ ] Theme Light / Dark / System. With System, switching the Simulator's appearance (Features → Toggle Appearance, or ⇧⌘A) follows it.
- [ ] Text size options change the text without overflow.
- [ ] *Privacy policy* opens and mentions iPhone (IDFA, iCloud Backup).
- [ ] *Send feedback* → email and WhatsApp hand off to Mail / Safari. If Mail isn't set up on the Simulator, the app must not freeze.
- [ ] Version reads 0.3.0.

**Shape and size**
- [ ] Rotate to landscape (⌘←) on Home, Score, Timer and Dictionary. If any screen breaks, remove the two landscape entries from `UISupportedInterfaceOrientations` (not the `~ipad` list) in `ios/Runner/Info.plist`, and say so in the PR. Android is unaffected.
- [ ] Larger Text: Simulator Settings → Accessibility → Display & Text Size → Larger Text, maximum → no overflow, nothing cut off.
- [ ] Run once on an **iPad** simulator: the app opens in an iPhone-sized window and works. App Review sometimes tests there.

## C. Real iPhone: sound, haptics, screen and lifecycle

Use a debug build (`flutter run -d <iPhone>`) or a TestFlight build. In
Settings make sure haptics are on. Use a **30-second** turn so each test is
short.

### How the sound is meant to work

Read `lib/core/services/sound_service.dart`. The chime is `assets/audio/sound1.mp3`.

- It starts once, when the clock enters the last 10 seconds. It never loops.
- It stops at 0:00, on reset, on next player, and when the duration changes.
  Expiry itself is haptic only, with no second sound.
- The audio session is `AVAudioSessionCategory.playback` with
  `mixWithOthers`. Two consequences:
  1. The chime plays **even with the Ring/Silent switch on Silent**,
     because a table-top timer has to be heard.
  2. Other apps' audio keeps playing underneath it, without pausing or
     getting quieter.

  If the owner would rather respect Silent mode, the fix is the `ambient`
  category. That is a product decision, so ask before changing it.
- The clock pauses whenever the app leaves the screen, so the chime never
  plays in the background. There is no background-audio mode.

### Sound

| # | Setup | Do | Expect | ✓ |
| --- | --- | --- | --- | --- |
| 1 | Silent mode **off**, volume about 50% | Start a 30 s turn, wait | Chime starts within about 0.3 s of 0:10 and stops at 0:00 | ☐ |
| 2 | Silent mode **on** (switch or Action button) | Same | Chime still plays (see above) | ☐ |
| 3 | Volume all the way down | Same | No sound, haptics still fire, no error | ☐ |
| 4 | Music playing in Apple Music or Spotify | Same | Chime plays over the music; the music neither pauses nor drops in volume, and keeps playing afterwards | ☐ |
| 5 | Bluetooth headphones or speaker connected | Same | Chime comes out of the Bluetooth device | ☐ |
| 6 | Wired or USB-C headphones | Same | Chime in the headphones | ☐ |
| 7 | Chime playing | Press Pause | Chime pauses. Resume: it carries on from where it stopped, not from the start | ☐ |
| 8 | Chime playing | Reset, then Next player | Chime stops at once both times, and nothing plays until the next 0:10 | ☐ |
| 9 | Chime playing | Change the duration | Chime stops | ☐ |
| 10 | App just launched, first turn of the session | Start, wait for 0:10 | First chime is not late or clipped (the clip is preloaded) | ☐ |
| 11 | Timer at 0:15 | Press the side button (lock), wait 15 s, unlock | Clock paused near 0:15, nothing played while locked | ☐ |
| 12 | Timer at 0:15 | Go to the Home Screen, wait, come back | Same as 11 | ☐ |
| 13 | Timer running | Receive a phone or FaceTime call, decline it, start a new turn | No crash; the next turn's chime plays normally | ☐ |
| 14 | Timer at 0:12 | Trigger Siri or set off a 1-minute Clock alarm | No crash; the chime works on the next turn | ☐ |
| 15 | Low Power Mode on | Row 1 again | Same result | ☐ |
| 16 | App in the foreground | Press the volume buttons | The volume overlay controls media volume | ☐ |
| 17 | Chime playing | Look at the Lock Screen and Control Center | Ideally no Now Playing card. A card that appears and causes no problem is acceptable; note it in the PR. | ☐ |

### Haptics

| # | Do | Expect | ✓ |
| --- | --- | --- | --- |
| 1 | Start and pause the timer | A firm tap on start, a light tap on pause. **No long buzz.** | ☐ |
| 2 | Let a turn reach 0:10 | A firm tap at 0:10, then a light tick each second | ☐ |
| 3 | Let it reach 0:00 | Three strong taps in quick succession, **not** a long vibration | ☐ |
| 4 | Keypad digits in *Add score* | A tick per key | ☐ |
| 5 | Settings → haptics **off**, repeat 1 to 3 | No haptics at all | ☐ |
| 6 | iOS Settings → Sounds & Haptics → System Haptics off | No haptics; app otherwise normal | ☐ |

### Screen and lifecycle

| # | Do | Expect | ✓ |
| --- | --- | --- | --- |
| 1 | iOS Settings → Display & Brightness → Auto-Lock **30 seconds**. Start a **3:00** turn and don't touch the phone | Screen stays on for the whole turn | ☐ |
| 2 | Pause the timer and don't touch the phone | Screen dims and locks after about 30 s | ☐ |
| 3 | Let a turn expire, then wait | Screen locks normally afterwards | ☐ |
| 4 | Pull down Control Center or Notification Center while the timer runs | The clock keeps running, because the app is still visible. That is expected. | ☐ |
| 5 | Swipe up into the App Switcher and leave it there, then swipe the app away entirely | Paused once it is fully in the background | ☐ |
| 6 | Mid-game, force-quit the app and reopen | *In progress* card on Home, *Resume* restores every score | ☐ |
| 7 | Install a newer build over the old one (TestFlight) | Games, favourites and settings are still there | ☐ |
| 8 | Delete and reinstall | Clean start, no crash | ☐ |

### Look and accessibility on the device

- [ ] Dynamic Island and home indicator: nothing important hidden.
- [ ] Dark mode via Control Center follows the System theme setting.
- [ ] VoiceOver on (Settings → Accessibility → VoiceOver): you can play a whole game. Buttons read "Add score", "End game", "Start", "Pause". Tiles read like "Y, blank". Nothing reads as just "button".
- [ ] Bold Text, Larger Text and Reduce Motion each leave the app usable.

## D. Ads, consent and the tracking prompt

**Prerequisites from the owner (in AdMob):**
1. The iOS app is registered, and its **app ID** is in `ios/Runner/Info.plist`.
   UMP loads the consent and tracking messages by app ID, so with Google's
   sample app ID **no consent form or tracking explainer appears at all**.
   Ads tests 1 and 8 still work with the sample ID; tests 2 to 6 need the
   real one, even in debug builds.
2. Privacy & messaging: the GDPR message and the US-states message include
   the iOS app, and an **IDFA explainer** message for iOS is published.
3. The maximum ad content rating is set (the app also requests PG and below
   in code).

**Find your phone's test ID.** Run a debug build from Xcode or
`flutter run` and search the console for one of these lines:

- Google Mobile Ads: `To get test ads on this device, set: ... testDeviceIdentifiers = @[ @"<ID>" ]`
- UMP: `UMPDebugSettings.testDeviceIdentifiers = @[ @"<ID>" ]`

If the two IDs differ, pass both, comma-separated.

| # | Build | Do | Expect | ✓ |
| --- | --- | --- | --- | --- |
| 1 | Debug | Open Home and Dictionary | A banner labelled **Test Ad** at the bottom of Home and Dictionary only. None on Timer, Score or Settings. Switching tabs keeps the same banner; the layout doesn't jump. | ☐ |
| 2 | Debug, real app ID, app deleted first | First launch | After the splash: the explainer message, then the iOS prompt *"Allow … to track your activity…"* with our text from `NSUserTrackingUsageDescription` | ☐ |
| 3 | Same | Choose **Ask App Not to Track** | App continues normally; banners still load | ☐ |
| 4 | Same, reinstalled | Choose **Allow** | Banners load | ☐ |
| 5 | Debug: `flutter run --dart-define=ADMOB_DEBUG_GEOGRAPHY=eea --dart-define=ADMOB_TEST_DEVICE_IDS=<ID>`, app deleted first | First launch | GDPR consent form after the splash. **Consent** → banner loads. Settings now shows **Ad privacy choices**, which reopens the form. | ☐ |
| 6 | Same, reinstalled | Choose **Do not consent** or **Manage options** → reject all | App works; fewer or no ads is fine; no crash | ☐ |
| 7 | Debug with `ADMOB_DEBUG_GEOGRAPHY=us-state` | First launch | The US-states message appears, if published | ☐ |
| 8 | Any | Airplane Mode, open the app | Everything works offline; no banner, no error message | ☐ |
| 9 | TestFlight build with the live unit | **First** add the phone in AdMob → Settings → Test devices (or build with `FLUTTER_DEFINES="--dart-define=ADMOB_TEST_DEVICE_IDS=<ID>"`). Then open Home. | The banner shows a **Test mode** label. If it shows a real ad with no label, don't tap it; fix the test-device setup first. | ☐ |

## E. Release smoke test: every TestFlight build, before it is submitted

About 10 minutes, on the exact build number that will be submitted.

- [ ] Installs from TestFlight and opens past the splash with no crash.
- [ ] A full 3-player game: three scores, one word with a blank, open the Tiles sheet, end with racks, winner screen, *Done*, the game appears in Recent games.
- [ ] A 30-second timer to expiry: chime at 0:10, three taps at 0:00, screen stays on.
- [ ] Dictionary: `qi` is valid with its definition.
- [ ] Settings: switch to Dark, open the privacy policy, version number correct.
- [ ] Force-quit and reopen: data still there.
- [ ] Ads: as expected for this build. No banner if the iOS unit is still empty; a labelled test ad if the phone is registered.
- [ ] TestFlight → the build → Crashes, and Xcode → Organizer → Crashes: empty.
