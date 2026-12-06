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
}
