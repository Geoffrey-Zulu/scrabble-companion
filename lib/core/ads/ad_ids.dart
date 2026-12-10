import 'package:flutter/foundation.dart';

/// AdMob identifiers.
///
/// The AdMob *app* IDs live in `android/app/src/main/AndroidManifest.xml`
/// and `ios/Runner/Info.plist` (`GADApplicationIdentifier`).
///
/// Debug and profile builds always use Google's sample banner unit, so nobody
/// taps a live ad while developing - AdMob treats that as invalid traffic and
/// can suspend the account.
abstract final class AdIds {
  /// Google's public sample banner units.
  static const _sampleBannerAndroid = 'ca-app-pub-3940256099942544/6300978111';
  static const _sampleBannerIos = 'ca-app-pub-3940256099942544/2934735716';

  /// Production banner unit "Scrabble small banner"
  /// (AdMob → Apps → Scrabble Companion → Ad units). Empty = no ads in release.
  static const _releaseBannerAndroid = 'ca-app-pub-4301255126698093/4905886789';

  /// Production banner unit of the iOS app in AdMob. Empty until that app is
  /// registered, which keeps iOS release builds ad-free (see
  /// docs/ios/README.md).
  static const _releaseBannerIos = '';

  /// Banner unit for this build, or `null` when ads are switched off.
  static String? get banner =>
      bannerFor(defaultTargetPlatform, releaseMode: kReleaseMode);

  /// Sample unit in debug and profile, the live unit in release; `null` on
  /// platforms without ads, or in release while the live unit is unset.
  @visibleForTesting
  static String? bannerFor(
    TargetPlatform platform, {
    required bool releaseMode,
  }) {
    final (sample, release) = switch (platform) {
      TargetPlatform.android => (_sampleBannerAndroid, _releaseBannerAndroid),
      TargetPlatform.iOS => (_sampleBannerIos, _releaseBannerIos),
      _ => (null, ''),
    };
    if (sample == null) {
      return null;
    }
    if (!releaseMode) {
      return sample;
    }
    return release.isEmpty ? null : release;
  }

  /// Devices that always get test ads, even from the live unit in a release
  /// build, so the owner can use the store build on their own phone safely.
  ///
  /// Pass them at build time, comma-separated:
  /// `flutter build apk --dart-define=ADMOB_TEST_DEVICE_IDS=ID1,ID2`.
  /// A device's ID is printed in the log the first time it requests an ad:
  /// logcat on Android ("Use RequestConfiguration.Builder()
  /// .setTestDeviceIds(...)"), the Xcode console on iOS
  /// ("GADMobileAds.sharedInstance.requestConfiguration.testDeviceIdentifiers").
  /// The same flag works for `flutter build ipa`.
  static List<String> get testDeviceIds =>
      parseTestDeviceIds(const String.fromEnvironment('ADMOB_TEST_DEVICE_IDS'));

  @visibleForTesting
  static List<String> parseTestDeviceIds(String raw) => [
    for (final id in raw.split(','))
      if (id.trim().isNotEmpty) id.trim(),
  ];
}
