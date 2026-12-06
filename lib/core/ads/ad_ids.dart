import 'package:flutter/foundation.dart';

/// AdMob identifiers.
///
/// The Android AdMob *app* ID lives in `android/app/src/main/AndroidManifest.xml`.
///
/// Debug and profile builds always use Google's sample banner unit, so nobody
/// taps a live ad while developing - AdMob treats that as invalid traffic and
/// can suspend the account.
abstract final class AdIds {
  /// Google's public sample banner unit for Android.
  static const _sampleBanner = 'ca-app-pub-3940256099942544/6300978111';

  /// Production banner unit "Scrabble small banner"
  /// (AdMob → Apps → Scrabble Companion → Ad units). Empty = no ads in release.
  static const _releaseBanner = 'ca-app-pub-4301255126698093/4905886789';

  /// Banner unit for this build, or `null` when ads are switched off.
  static String? get banner {
    if (!kReleaseMode) {
      return _sampleBanner;
    }
    return _releaseBanner.isEmpty ? null : _releaseBanner;
  }

  /// Devices that always get test ads, even from the live unit in a release
  /// build, so the owner can use the store build on their own phone safely.
  ///
  /// Pass them at build time, comma-separated:
  /// `flutter build apk --dart-define=ADMOB_TEST_DEVICE_IDS=ID1,ID2`.
  /// A device's ID is printed in logcat ("Use
  /// RequestConfiguration.Builder().setTestDeviceIds(...)") the first time it
  /// requests an ad.
  static List<String> get testDeviceIds =>
      parseTestDeviceIds(const String.fromEnvironment('ADMOB_TEST_DEVICE_IDS'));

  @visibleForTesting
  static List<String> parseTestDeviceIds(String raw) => [
    for (final id in raw.split(','))
      if (id.trim().isNotEmpty) id.trim(),
  ];
}
