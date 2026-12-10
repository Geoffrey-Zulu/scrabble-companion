# App Store listing: what goes where

Every field App Store Connect asks for, with the text to use and the file
to upload. Character counts were checked against Apple's limits. Items
marked **owner decides** must not be filled in without the owner's answer.

Assets in this repo:

| File | Goes to |
| --- | --- |
| `assets/store/ios/screenshots/6.9in/01…07.png` (1320 × 2868, captioned) | Version page → Previews and Screenshots → iPhone → **6.9" display** |
| `assets/store/ios/screenshots/6.3in/01…07.png` (1206 × 2622, captioned) | The **6.3" display** slot, if App Store Connect shows one |
| `assets/store/ios/screenshots/raw/<size>/` (same screens, no captions) | Alternative to the captioned set, if the owner prefers plain screens |
| `assets/store/ios/app-store-icon-1024.png` (1024 × 1024, no transparency) | Nothing to upload: the App Store icon comes from the build (`ios/Runner/Assets.xcassets/AppIcon.appiconset`). Kept for websites and ads. |

Upload the screenshots in file order (01 first): the first three are what
most people see in search results. Apple takes JPEG or PNG, 1 to 10 per
size, with no transparency. These are flattened RGB PNGs.

## 1. Create the app record

App Store Connect → Apps → **+** → New App. **[owner]** unless the builder's
role can create apps.

| Field | Value |
| --- | --- |
| Platforms | iOS |
| Name | `Scrabble Companion`. **Owner decides**; see the trademark risk below. |
| Primary language | English (U.S.) |
| Bundle ID | `com.geoffreyzulu.scrabbleCompanion`. If it isn't in the list, register it at developer.apple.com → Identifiers → **+** → App IDs, with no capabilities, or let the first signed build register it. |
| SKU | `scrabble-companion-ios` (private, never shown) |
| User access | Full access |

### Trademark risk (owner decides)

"Scrabble" is a registered trademark of Hasbro in the US and Canada, and of
Mattel elsewhere. Apple's guideline 5.2.1 lets App Review reject an app that
uses someone else's trademark in its name without permission. Google Play
accepted the name, but Apple may not. Options:

1. **Submit as is**, with the disclaimer at the end of the description. If
   Apple rejects it under 5.2.1, rename and resubmit.
2. **Use a neutral name on iOS from the start**, for example `Word Game
   Companion` (19 characters), `Tile Game Companion` (19) or `Game Night
   Score & Timer` (24). The home-screen name (`CFBundleDisplayName` in
   `ios/Runner/Info.plist`) and the in-app brand text (Home screen header,
   splash) should then match. That is a code change, so ask first.

Separately, the home-screen label "Scrabble Companion" is cut off under the
icon on most iPhones, as roughly "Scrabble Comp…". A shorter
`CFBundleDisplayName` would fix it. **Owner decides.**

Keywords must not include "Scrabble" or any other trademark (guideline
2.3.7); the set below doesn't.

## 2. App Information (left menu)

| Field | Value |
| --- | --- |
| Subtitle (30) | `Scores, timer & word checker` (28) |
| Category | Primary **Utilities**, secondary **Reference** |
| Content rights | "Does your app contain, show, or access third-party content?" → **Yes**: the bundled word lists, NWL2023 and Collins CSW21 (see `assets/dictionaries/NOTICE`). "Do you have the necessary rights?" **Owner decides.** The NOTICE says commercial redistribution needs a licence review; the app earns ad money. |
| Age rating | See section 5 |
| Privacy policy URL | `https://scrabble-companion-gz.web.app` |

## 3. Pricing and Availability

| Field | Value |
| --- | --- |
| Price | Free (USD 0). No in-app purchases. |
| Availability | All countries **except China mainland**, which requires an ICP filing number for every app |
| EU Digital Services Act | App Store Connect → Business → compliance: the account must declare **trader status** or the app won't be offered in the EU. A trader's address, phone and email are shown on the EU store page. **Owner decides.** |
| Agreements | Free apps only need the Free Apps agreement, which every account already has. |

## 4. Version page (iOS App → 0.3.0)

**Promotional text** (170; can change any time without review), 159 characters:

```
Keep score, time every turn and settle word arguments in one calm app built for game night. Now tracks blanks, shows the tiles left and settles end-game racks.
```

**Description** (4000), 1,526 characters:

```
Scrabble Companion keeps the paperwork out of game night. Score every turn, time every move and check any word in one calm app made for the table. It works offline.

SCORE KEEPER
• 2 to 6 players, big readable totals, the leader highlighted
• Add the word with each score and mark which tiles were blanks
• Both blanks at a glance, with the letter each one stands for
• Tile tracker: how many tiles are left in the bag and which letters are still to come
• End of game made easy: type the tiles left on each rack and every score is adjusted for you
• Edit or undo any turn; finished games are saved on your phone

TURN TIMER
• Turns from 30 seconds to 3 minutes
• A chime and a tap at 10 seconds, three taps when time runs out
• The screen stays on while the clock runs
• Pauses by itself when you leave the app, so nobody loses time

WORD CHECKER
• Two tournament word lists: NWL2023 (North America) and CSW21 (international)
• Definitions and point values, favorites and recent lookups
• Works completely offline

MADE FOR THE TABLE
• Light and dark themes and adjustable text size
• Screen reader labels for VoiceOver
• No account and no sign-up. Your games stay on your phone.

The app is free and shows a small banner ad on the Home and Dictionary screens. There are no ads on the score sheet or the timer.

SCRABBLE® is a registered trademark of Hasbro, Inc. in the USA and Canada, and of J.W. Spear & Sons Limited, a subsidiary of Mattel, Inc., elsewhere. This app is not affiliated with, sponsored or endorsed by them.
```

**Keywords** (100; commas, no spaces needed), 100 characters:

```
score keeper,scoreboard,word checker,dictionary,turn timer,tile counter,board game,word game,nwl,csw
```

| Field | Value |
| --- | --- |
| Support URL | `https://scrabble-companion-gz.web.app`. The page has a Contact section, which Apple requires. |
| Marketing URL | `https://scrabble-companion-gz.web.app`. AdMob finds `app-ads.txt` through the website in the store listing. |
| Version | `0.3.0`, the same as Android (`pubspec.yaml`) |
| Copyright | `2026 <owner's legal name>`. **Owner decides.** Keep personal details out of this public repo. |
| Build | Choose the TestFlight build that passed test plan section E |
| App Review → sign-in required | No |
| App Review → contact | The owner's name, phone and email, typed into App Store Connect only |
| Version release | **Manually release this version** |

**App Review notes** (paste as is):

```
No account or sign-in is needed. The app is a score keeper, turn timer and word checker for people playing a word board game together at a table.

Ads: a small Google AdMob banner on the Home and Dictionary screens only. Before ads load, Google's consent SDK shows an explainer and then the App Tracking Transparency prompt (and a GDPR consent form in the EEA and UK). Choosing "Ask App Not to Track" leaves the app fully usable.

Sound: the timer's 10-second warning chime uses the playback audio category, so it is heard even when the Ring/Silent switch is on, because it is a table-top game timer. It mixes with other audio instead of interrupting it. The clock pauses when the app leaves the screen, so nothing plays in the background.

The word lists are bundled and work offline. The app is not affiliated with or endorsed by the owners of the SCRABBLE trademark.
```

**Export compliance**: no question appears, because
`ITSAppUsesNonExemptEncryption = NO` is in `Info.plist`. The app's only
encryption is HTTPS through Apple's networking, which the ad SDK uses. If
App Store Connect still asks, answer that the app uses only exempt
encryption.

## 5. Age rating

Apple's ratings are now 4+, 9+, 13+, 16+ and 18+. Suggested answers:

| Question group | Answer |
| --- | --- |
| In-app controls: parental controls, age assurance | None |
| Capabilities: unrestricted web access | **No**. Links open Mail, WhatsApp or Safari outside the app; there is no in-app browser. |
| Capabilities: user-generated content | No. Player names stay on the device. |
| Capabilities: messaging and chat, social media, shared location | No |
| Capabilities: **advertising** ("paid promotion of products or services within the app") | **Yes** |
| Mature themes, medical or wellness, sexuality or nudity, violence | None |
| Chance-based activities: gambling, simulated gambling, contests, loot boxes | None / No |

Apple calculates the rating from these answers. Ads in the app must suit
whatever rating results. The app asks AdMob for PG-and-below ads, and the
owner sets the same cap in AdMob. If App Store Connect offers a higher
rating than the calculated one, **13+** matches the Google Play audience
(13 and over). **Owner decides.**

## 6. App Privacy (the "nutrition label")

App Store Connect → App Privacy → Get Started. The app's own code collects
nothing: there are no accounts, no analytics and no server. Everything
below is collected by the **Google Mobile Ads SDK**, and Apple counts SDK
data as the app's.

"Do you or your third-party partners collect data from this app?" → **Yes**.

| Apple data type | Purposes to tick | Linked to the user's identity | Used for tracking |
| --- | --- | --- | --- |
| Location → **Coarse Location** (from the IP address) | Third-Party Advertising, Analytics | No | Yes |
| Identifiers → **Device ID** (IDFA if allowed, otherwise IDFV) | Third-Party Advertising, Analytics | No | Yes |
| Usage Data → **Product Interaction** (ad taps, app launches) | Third-Party Advertising, Analytics | No | Yes |
| Usage Data → **Advertising Data** (ads seen) | Third-Party Advertising, Analytics | No | Yes |
| Diagnostics → **Crash Data** | Analytics | No | No |
| Diagnostics → **Performance Data** (launch time, hangs, energy) | Analytics, Third-Party Advertising | No | No |

"Linked: No" rests on the app having no accounts and no way to identify a
person. Google publishes its SDK's disclosure at
https://developers.google.com/admob/ios/privacy/data-disclosure. Check that
page on submission day: if Google now says a type is linked or used for
tracking, follow Google. Disclosing more than happens is allowed;
disclosing less is not.

If Firebase Analytics is added later, this label, the privacy policy and
Google Play's Data safety form must all be updated at the same time.

## 7. TestFlight

| Field | Value |
| --- | --- |
| Test information → beta app description | `Score keeper, turn timer and word checker for word board games.` |
| Feedback email | The owner's email (typed into App Store Connect only) |
| Internal testing group | Builder and owner. Internal testers need no Beta App Review. |
| External testers | Optional. The first external build goes through Beta App Review, which takes about a day. |
