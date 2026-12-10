#!/usr/bin/env bash
# Builds a signed App Store build of the iOS app and uploads it to App Store
# Connect (TestFlight). Mac only. See docs/ios/README.md, "Phase 5".
#
# Signs with the owner's App Store Connect API key, so the builder does not
# need to be on the owner's developer team. Xcode creates or reuses the
# distribution certificate and profile in the owner's account.
#
# Required environment:
#   APPLE_TEAM_ID   owner's 10-character Team ID (developer.apple.com > Membership)
#   ASC_KEY_ID      API key ID
#   ASC_ISSUER_ID   API issuer ID (Users and Access > Integrations)
# Optional:
#   ASC_KEY_PATH    default ~/.appstoreconnect/private_keys/AuthKey_<ASC_KEY_ID>.p8
#   BUILD_NUMBER    overrides the +N in pubspec.yaml (must be new for each upload)
#   UPLOAD=0        build an .ipa in build/ios/export instead of uploading
#   FLUTTER_DEFINES extra flutter flags for internal test builds, for example
#                   "--dart-define=ADMOB_TEST_DEVICE_IDS=<id>". Leave empty
#                   for builds that go to App Review.
#   ALLOW_SAMPLE_ADMOB_ID=1  upload even though Info.plist still has Google's
#                   sample AdMob app ID (fine for early TestFlight builds: iOS
#                   release builds show no ads until the live unit is set)
#
# Written on Windows and not yet run on a Mac: fix and commit if a step fails.
set -euo pipefail

: "${APPLE_TEAM_ID:?Set APPLE_TEAM_ID}"
: "${ASC_KEY_ID:?Set ASC_KEY_ID}"
: "${ASC_ISSUER_ID:?Set ASC_ISSUER_ID}"
ASC_KEY_PATH="${ASC_KEY_PATH:-$HOME/.appstoreconnect/private_keys/AuthKey_${ASC_KEY_ID}.p8}"
UPLOAD="${UPLOAD:-1}"

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

if [[ ! -f "$ASC_KEY_PATH" ]]; then
  echo "No API key at $ASC_KEY_PATH" >&2
  exit 1
fi

if grep -q "ca-app-pub-3940256099942544~" ios/Runner/Info.plist &&
  [[ "${ALLOW_SAMPLE_ADMOB_ID:-0}" != "1" ]]; then
  echo "ios/Runner/Info.plist still has Google's SAMPLE AdMob app ID." >&2
  echo "Put the real iOS app ID in, or set ALLOW_SAMPLE_ADMOB_ID=1 for a test build." >&2
  exit 1
fi

AUTH=(
  -allowProvisioningUpdates
  -authenticationKeyPath "$ASC_KEY_PATH"
  -authenticationKeyID "$ASC_KEY_ID"
  -authenticationKeyIssuerID "$ASC_ISSUER_ID"
)

echo "==> Checks"
dart format --output=none --set-exit-if-changed lib test tool
flutter analyze --fatal-infos
flutter test

echo "==> Flutter config (version, build number, pods)"
# shellcheck disable=SC2086 # FLUTTER_DEFINES is a list of flags on purpose.
flutter build ios --release --config-only \
  ${BUILD_NUMBER:+--build-number="$BUILD_NUMBER"} ${FLUTTER_DEFINES:-}

echo "==> Archive"
ARCHIVE=build/ios/archive/Runner.xcarchive
rm -rf "$ARCHIVE"
xcodebuild \
  -workspace ios/Runner.xcworkspace \
  -scheme Runner \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath "$ARCHIVE" \
  DEVELOPMENT_TEAM="$APPLE_TEAM_ID" \
  CODE_SIGN_STYLE=Automatic \
  "${AUTH[@]}" \
  archive

if [[ "$UPLOAD" == "0" ]]; then echo "==> Export"; else echo "==> Export and upload"; fi
OPTIONS=build/ios/ExportOptions.plist
mkdir -p build/ios
cp ios/ExportOptions.plist "$OPTIONS"
/usr/libexec/PlistBuddy -c "Add :teamID string $APPLE_TEAM_ID" "$OPTIONS"
if [[ "$UPLOAD" == "0" ]]; then
  /usr/libexec/PlistBuddy -c "Set :destination export" "$OPTIONS"
fi
xcodebuild \
  -exportArchive \
  -archivePath "$ARCHIVE" \
  -exportOptionsPlist "$OPTIONS" \
  -exportPath build/ios/export \
  "${AUTH[@]}"

if [[ "$UPLOAD" == "0" ]]; then
  echo "Done: build/ios/export/*.ipa (not uploaded)."
else
  echo "Uploaded. It appears in App Store Connect > TestFlight after processing (5-30 min)."
fi
