import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'ad_ids.dart';

/// Seam over the consent (UMP) and Mobile Ads SDKs so tests never touch the
/// platform plugin.
abstract interface class AdsGateway {
  /// Refreshes consent status and shows the consent form if the user's region
  /// requires one (EEA, UK, Switzerland). Completes when the form is closed or
  /// the request fails (for example, offline).
  Future<void> requestConsent();

  Future<bool> canRequestAds();

  Future<bool> isPrivacyOptionsRequired();

  Future<void> showPrivacyOptions();

  Future<void> initializeSdk();
}

/// Used on platforms without ads, in tests, and when no ad unit is configured.
class NoAdsGateway implements AdsGateway {
  const NoAdsGateway();

  @override
  Future<void> requestConsent() async {}

  @override
  Future<bool> canRequestAds() async => false;

  @override
  Future<bool> isPrivacyOptionsRequired() async => false;

  @override
  Future<void> showPrivacyOptions() async {}

  @override
  Future<void> initializeSdk() async {}
}

/// Ad request settings applied before the SDK starts: family-friendly
/// content only (PG and below) and test ads for the owner's devices.
RequestConfiguration adRequestConfiguration({List<String>? testDeviceIds}) {
  final devices = testDeviceIds ?? AdIds.testDeviceIds;
  return RequestConfiguration(
    maxAdContentRating: MaxAdContentRating.pg,
    testDeviceIds: devices.isEmpty ? null : devices,
  );
}

class GoogleAdsGateway implements AdsGateway {
  /// [mobileAds] is for tests; the app uses [MobileAds.instance].
  GoogleAdsGateway({this._mobileAds});

  final MobileAds? _mobileAds;

  MobileAds get _ads => _mobileAds ?? MobileAds.instance;

  @override
  Future<void> requestConsent() {
    final done = Completer<void>();
    void finish() {
      if (!done.isCompleted) {
        done.complete();
      }
    }

    ConsentInformation.instance.requestConsentInfoUpdate(
      ConsentRequestParameters(),
      () {
        unawaited(
          ConsentForm.loadAndShowConsentFormIfRequired((error) {
            if (error != null) {
              debugPrint('Ads consent form: ${error.message}');
            }
            finish();
          }),
        );
      },
      (error) {
        debugPrint('Ads consent update failed: ${error.message}');
        finish();
      },
    );
    return done.future;
  }

  @override
  Future<bool> canRequestAds() => ConsentInformation.instance.canRequestAds();

  @override
  Future<bool> isPrivacyOptionsRequired() async {
    final status = await ConsentInformation.instance
        .getPrivacyOptionsRequirementStatus();
    return status == PrivacyOptionsRequirementStatus.required;
  }

  @override
  Future<void> showPrivacyOptions() {
    final done = Completer<void>();
    unawaited(
      ConsentForm.showPrivacyOptionsForm((error) {
        if (error != null) {
          debugPrint('Ads privacy options: ${error.message}');
        }
        if (!done.isCompleted) {
          done.complete();
        }
      }),
    );
    return done.future;
  }

  @override
  Future<void> initializeSdk() async {
    // Must precede initialize() so the very first ad request honours it.
    await _ads.updateRequestConfiguration(adRequestConfiguration());
    await _ads.initialize();
  }
}

/// Ads run on Android only for now; iOS has no AdMob app registered yet.
final adsGatewayProvider = Provider<AdsGateway>((ref) {
  final supported = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  if (!supported || AdIds.banner == null) {
    return const NoAdsGateway();
  }
  return GoogleAdsGateway();
});

@immutable
class AdsState {
  const AdsState({
    this.canShowAds = false,
    this.privacyOptionsRequired = false,
  });

  /// Consent allows ad requests and the SDK has started.
  final bool canShowAds;

  /// The user's region requires an "Ad privacy choices" entry point.
  final bool privacyOptionsRequired;

  AdsState copyWith({bool? canShowAds, bool? privacyOptionsRequired}) {
    return AdsState(
      canShowAds: canShowAds ?? this.canShowAds,
      privacyOptionsRequired:
          privacyOptionsRequired ?? this.privacyOptionsRequired,
    );
  }
}

/// Gathers consent and starts the Mobile Ads SDK once per launch.
///
/// Ads are optional: every failure is swallowed so the app keeps working
/// offline exactly as before, just without a banner.
class AdsController extends Notifier<AdsState> {
  var _started = false;
  var _sdkStarted = false;

  @override
  AdsState build() => const AdsState();

  AdsGateway get _gateway => ref.read(adsGatewayProvider);

  Future<void> start() async {
    if (_started) {
      return;
    }
    _started = true;
    try {
      // Consent saved on a previous launch lets ads start without waiting for
      // the network round-trip below.
      await _startSdkIfAllowed();
      await _gateway.requestConsent();
      await _startSdkIfAllowed();
      await _refreshPrivacyOptions();
    } on Object catch (error) {
      debugPrint('Ads unavailable: $error');
    }
  }

  Future<void> showPrivacyOptions() async {
    try {
      await _gateway.showPrivacyOptions();
      await _startSdkIfAllowed();
    } on Object catch (error) {
      debugPrint('Ads privacy options unavailable: $error');
    }
  }

  Future<void> _startSdkIfAllowed() async {
    if (_sdkStarted || !await _gateway.canRequestAds()) {
      return;
    }
    await _gateway.initializeSdk();
    _sdkStarted = true;
    if (ref.mounted) {
      state = state.copyWith(canShowAds: true);
    }
  }

  Future<void> _refreshPrivacyOptions() async {
    final required = await _gateway.isPrivacyOptionsRequired();
    if (ref.mounted) {
      state = state.copyWith(privacyOptionsRequired: required);
    }
  }
}

final adsControllerProvider = NotifierProvider<AdsController, AdsState>(
  AdsController.new,
);
