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
}
