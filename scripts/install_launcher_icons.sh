#!/usr/bin/env bash
# Reinstall launcher icons from assets/icons masters into native projects.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

SRC_ANDROID=assets/icons/Android
RES=android/app/src/main/res
cp "$SRC_ANDROID/drawable-mdpi/icon.png"    "$RES/mipmap-mdpi/ic_launcher.png"
cp "$SRC_ANDROID/drawable-hdpi/icon.png"    "$RES/mipmap-hdpi/ic_launcher.png"
cp "$SRC_ANDROID/drawable-xhdpi/icon.png"   "$RES/mipmap-xhdpi/ic_launcher.png"
cp "$SRC_ANDROID/drawable-xxhdpi/icon.png"  "$RES/mipmap-xxhdpi/ic_launcher.png"
cp "$SRC_ANDROID/drawable-xxxhdpi/icon.png" "$RES/mipmap-xxxhdpi/ic_launcher.png"

mkdir -p assets/store
cp "$SRC_ANDROID/playstore-icon.png" assets/store/playstore-icon.png
cp assets/icons/iOS/iTunesArtwork@2x.png assets/store/app-store-icon-1024.png

# iOS: opaque, full-bleed icons (iOS rounds them itself; App Store Connect
# rejects icons with transparency), plus assets/store/ios/app-store-icon-1024.png.
python scripts/make_ios_icons.py

echo "Launcher icons installed."
