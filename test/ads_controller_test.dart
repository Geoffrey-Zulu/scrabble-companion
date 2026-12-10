import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'package:scrabble_companion/core/ads/ad_ids.dart';
import 'package:scrabble_companion/core/ads/ads_controller.dart';

class FakeAdsGateway implements AdsGateway {
  FakeAdsGateway({
    this.consentOnFile = false,
    this.grantOnRequest = false,
    this.privacyRequired = false,
    this.throwOnConsent = false,
  });

  bool consentOnFile;
  bool grantOnRequest;
  bool privacyRequired;
  bool throwOnConsent;
  int consentRequests = 0;
  int sdkStarts = 0;
  int privacyFormShows = 0;

  @override
  Future<void> requestConsent() async {
    consentRequests++;
    if (throwOnConsent) {
      throw StateError('offline');
    }
    if (grantOnRequest) {
      consentOnFile = true;
    }
  }

  @override
  Future<bool> canRequestAds() async => consentOnFile;

  @override
  Future<bool> isPrivacyOptionsRequired() async => privacyRequired;

  @override
  Future<void> showPrivacyOptions() async {
    privacyFormShows++;
    consentOnFile = true;
  }

  @override
  Future<void> initializeSdk() async => sdkStarts++;
}

/// Stands in for the Mobile Ads plugin; records calls in order.
class FakeMobileAds implements MobileAds {
  final calls = <String>[];
  RequestConfiguration? configuration;

  @override
  Future<void> updateRequestConfiguration(
    RequestConfiguration requestConfiguration,
  ) async {
    calls.add('configure');
    configuration = requestConfiguration;
  }

  @override
  Future<InitializationStatus> initialize() async {
    calls.add('initialize');
    return InitializationStatus(const {});
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  ProviderContainer containerWith(FakeAdsGateway gateway) {
    final container = ProviderContainer(
      overrides: [adsGatewayProvider.overrideWithValue(gateway)],
    );
    addTearDown(container.dispose);
    return container;
  }

  test('shows ads once consent is granted and starts the SDK once', () async {
    final gateway = FakeAdsGateway(grantOnRequest: true, privacyRequired: true);
    final container = containerWith(gateway);

    await container.read(adsControllerProvider.notifier).start();
    await container.read(adsControllerProvider.notifier).start();

    final state = container.read(adsControllerProvider);
    expect(state.canShowAds, isTrue);
    expect(state.privacyOptionsRequired, isTrue);
    expect(gateway.consentRequests, 1);
    expect(gateway.sdkStarts, 1);
  });

  test('starts from consent saved on a previous launch', () async {
    final gateway = FakeAdsGateway(consentOnFile: true);
    final container = containerWith(gateway);

    await container.read(adsControllerProvider.notifier).start();

    expect(container.read(adsControllerProvider).canShowAds, isTrue);
    expect(gateway.sdkStarts, 1);
  });

  test('stays ad-free without consent', () async {
    final gateway = FakeAdsGateway();
    final container = containerWith(gateway);

    await container.read(adsControllerProvider.notifier).start();

    expect(container.read(adsControllerProvider).canShowAds, isFalse);
    expect(gateway.sdkStarts, 0);
  });

  test('swallows consent failures so the app keeps working offline', () async {
    final gateway = FakeAdsGateway(throwOnConsent: true);
    final container = containerWith(gateway);

    await expectLater(
      container.read(adsControllerProvider.notifier).start(),
      completes,
    );
    expect(container.read(adsControllerProvider).canShowAds, isFalse);
  });

  test('privacy options form can unlock ads afterwards', () async {
    final gateway = FakeAdsGateway(privacyRequired: true);
    final container = containerWith(gateway);
    final controller = container.read(adsControllerProvider.notifier);

    await controller.start();
    expect(container.read(adsControllerProvider).canShowAds, isFalse);

    await controller.showPrivacyOptions();

    expect(gateway.privacyFormShows, 1);
    expect(container.read(adsControllerProvider).canShowAds, isTrue);
  });

  group('request configuration', () {
    test('caps ad content at PG before the SDK starts', () async {
      final mobileAds = FakeMobileAds();

      await GoogleAdsGateway(mobileAds: mobileAds).initializeSdk();

      expect(mobileAds.calls, ['configure', 'initialize']);
      expect(
        mobileAds.configuration?.maxAdContentRating,
        MaxAdContentRating.pg,
      );
      // No ADMOB_TEST_DEVICE_IDS define in tests.
      expect(mobileAds.configuration?.testDeviceIds, isNull);
    });

    test('passes test device IDs only when some are given', () {
      expect(
        adRequestConfiguration(testDeviceIds: ['A1', 'B2']).testDeviceIds,
        ['A1', 'B2'],
      );
      expect(adRequestConfiguration(testDeviceIds: []).testDeviceIds, isNull);
    });

    test('parses a comma-separated device ID list', () {
      expect(AdIds.parseTestDeviceIds(' A1, ,B2 ,'), ['A1', 'B2']);
      expect(AdIds.parseTestDeviceIds(''), isEmpty);
      expect(AdIds.testDeviceIds, isEmpty);
    });
  });

  group('consent debug geography', () {
    test('is off unless asked for', () {
      // Tests run in debug mode, so releaseMode defaults to false here.
      final params = consentRequestParameters(geography: '');
      expect(params.consentDebugSettings, isNull);
    });

    test('maps each name to a debug geography in debug builds', () {
      for (final (name, expected) in [
        ('eea', DebugGeography.debugGeographyEea),
        (' EEA ', DebugGeography.debugGeographyEea),
        ('us-state', DebugGeography.debugGeographyRegulatedUsState),
        ('other', DebugGeography.debugGeographyOther),
      ]) {
        final settings = consentRequestParameters(
          geography: name,
          testDeviceIds: ['DEVICE'],
        ).consentDebugSettings;
        expect(settings?.debugGeography, expected, reason: name);
        expect(settings?.testIdentifiers, ['DEVICE']);
      }
    });

    test('release builds never fake a geography', () {
      final params = consentRequestParameters(
        geography: 'eea',
        releaseMode: true,
      );
      expect(params.consentDebugSettings, isNull);
    });
  });

  group('banner unit', () {
    const sampleAndroid = 'ca-app-pub-3940256099942544/6300978111';
    const sampleIos = 'ca-app-pub-3940256099942544/2934735716';

    test('debug builds use Google sample units on each platform', () {
      expect(
        AdIds.bannerFor(TargetPlatform.android, releaseMode: false),
        sampleAndroid,
      );
      expect(
        AdIds.bannerFor(TargetPlatform.iOS, releaseMode: false),
        sampleIos,
      );
    });

    test('release builds use the live Android unit', () {
      final unit = AdIds.bannerFor(TargetPlatform.android, releaseMode: true);
      expect(unit, isNotNull);
      expect(unit, isNot(sampleAndroid));
      expect(unit, startsWith('ca-app-pub-4301255126698093/'));
    });

    test('a release build never ships a sample unit', () {
      for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
        final unit = AdIds.bannerFor(platform, releaseMode: true);
        expect(unit, isNot(anyOf(sampleAndroid, sampleIos)));
      }
    });

    test('other platforms get no ads', () {
      for (final platform in [
        TargetPlatform.macOS,
        TargetPlatform.windows,
        TargetPlatform.linux,
        TargetPlatform.fuchsia,
      ]) {
        expect(AdIds.bannerFor(platform, releaseMode: false), isNull);
        expect(AdIds.bannerFor(platform, releaseMode: true), isNull);
      }
    });
  });
}
