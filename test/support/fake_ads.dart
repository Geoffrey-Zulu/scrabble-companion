import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import 'package:scrabble_companion/core/ads/ads_controller.dart';
import 'package:scrabble_companion/core/ads/banner_ad_slot.dart';

/// Consent given and SDK started, without touching the plugin.
class AdsAllowedController extends AdsController {
  @override
  AdsState build() => const AdsState(canShowAds: true);

  @override
  Future<void> start() async {}
}

/// Records banner requests; tests decide when (and whether) each one loads.
class FakeBanners {
  final created = <FakeSlotBanner>[];
  int viewTaps = 0;

  FakeSlotBanner get last => created.last;

  List<Override> get overrides => [
    adsControllerProvider.overrideWith(AdsAllowedController.new),
    slotBannerFactoryProvider.overrideWithValue((adUnitId) {
      final banner = FakeSlotBanner(this);
      created.add(banner);
      return banner;
    }),
  ];
}

class FakeSlotBanner implements SlotBanner {
  FakeSlotBanner(this._owner);

  final FakeBanners _owner;
  late VoidCallback _onLoaded;
  late VoidCallback _onFailed;
  int loadCalls = 0;
  bool disposed = false;

  @override
  Size get size => const Size(320, 50);

  @override
  void load({required VoidCallback onLoaded, required VoidCallback onFailed}) {
    loadCalls++;
    _onLoaded = onLoaded;
    _onFailed = onFailed;
  }

  void completeLoad() => _onLoaded();

  void failLoad() => _onFailed();

  @override
  Widget buildView() => GestureDetector(
    key: const Key('fake-banner-view'),
    behavior: HitTestBehavior.opaque,
    onTap: () => _owner.viewTaps++,
    child: const ColoredBox(color: Colors.orange),
  );

  @override
  void dispose() => disposed = true;
}
