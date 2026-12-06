import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../design/design.dart';
import 'ad_ids.dart';
import 'ads_controller.dart';

/// One banner the slot can show. Wraps [BannerAd] so widget tests can stand
/// in a fake without touching the platform plugin.
abstract interface class SlotBanner {
  /// Size of the creative, used to reserve the slot before it loads.
  Size get size;

  /// Starts loading; calls exactly one of [onLoaded] or [onFailed].
  void load({required VoidCallback onLoaded, required VoidCallback onFailed});

  /// The ad view. Only called after [load] reported success. May be called
  /// again after the previous view was unmounted.
  Widget buildView();

  void dispose();
}

typedef SlotBannerFactory = SlotBanner Function(String adUnitId);

/// Creates the banner shown in [BannerAdSlot]. Overridden in widget tests.
final slotBannerFactoryProvider = Provider<SlotBannerFactory>(
  (ref) => _AdMobSlotBanner.new,
);

class _AdMobSlotBanner implements SlotBanner {
  _AdMobSlotBanner(this.adUnitId);

  final String adUnitId;
  BannerAd? _ad;

  @override
  Size get size =>
      Size(AdSize.banner.width.toDouble(), AdSize.banner.height.toDouble());

  @override
  void load({required VoidCallback onLoaded, required VoidCallback onFailed}) {
    final ad = BannerAd(
      adUnitId: adUnitId,
      size: AdSize.banner,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (_) => onLoaded(),
        onAdFailedToLoad: (ad, error) {
          debugPrint('Banner ad failed to load: ${error.message}');
          ad.dispose();
          _ad = null;
          onFailed();
        },
      ),
    );
    _ad = ad;
    unawaited(
      ad.load().catchError((Object error) {
        debugPrint('Banner ad load error: $error');
        _ad = null;
        onFailed();
      }),
    );
  }

  // The plugin keeps the native view alive when an AdWidget unmounts, so the
  // same loaded ad can be shown again after a tab switch.
  @override
  Widget buildView() => AdWidget(ad: _ad!);

  @override
  void dispose() {
    _ad?.dispose();
    _ad = null;
  }
}

/// Small 320×50 banner.
///
/// Whenever ads can show, the slot reserves its full height straight away
/// (so the layout doesn't jump when the ad arrives) and only collapses if the
/// ad fails to load. With [visible] false it takes no space but keeps the
/// loaded ad, so switching tabs doesn't request a new one.
///
/// No consent, no SDK or no ad unit means no slot at all.
class BannerAdSlot extends ConsumerWidget {
  const BannerAdSlot({this.visible = true, super.key});

  final bool visible;

  /// Vertical breathing room around the ad keeps it clear of the nav buttons
  /// below it (AdMob policy on accidental clicks).
  static const double verticalPadding = AppSpacing.xs;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final canShowAds = ref.watch(
      adsControllerProvider.select((state) => state.canShowAds),
    );
    final adUnitId = AdIds.banner;
    if (!canShowAds || adUnitId == null) {
      return const SizedBox.shrink();
    }
    return _BannerSlot(adUnitId: adUnitId, visible: visible);
  }
}

class _BannerSlot extends ConsumerStatefulWidget {
  const _BannerSlot({required this.adUnitId, required this.visible});

  final String adUnitId;
  final bool visible;

  @override
  ConsumerState<_BannerSlot> createState() => _BannerSlotState();
}

class _BannerSlotState extends ConsumerState<_BannerSlot> {
  SlotBanner? _banner;
  var _loaded = false;
  var _failed = false;

  @override
  void initState() {
    super.initState();
    if (widget.visible) {
      _load();
    }
  }

  @override
  void didUpdateWidget(_BannerSlot oldWidget) {
    super.didUpdateWidget(oldWidget);
    // First request waits until a banner tab is actually on screen.
    if (widget.visible && _banner == null && !_failed) {
      _load();
    }
  }

  void _load() {
    final banner = ref.read(slotBannerFactoryProvider)(widget.adUnitId);
    _banner = banner;
    banner.load(
      onLoaded: () {
        if (mounted) {
          setState(() => _loaded = true);
        }
      },
      onFailed: () {
        if (mounted) {
          setState(() {
            _loaded = false;
            _failed = true;
          });
        }
      },
    );
  }

  @override
  void dispose() {
    _banner?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final banner = _banner;
    if (!widget.visible || _failed || banner == null) {
      return const SizedBox.shrink();
    }
    final colors = context.appColors;
    final size = banner.size;
    return DecoratedBox(
      key: const Key('banner-ad-slot'),
      decoration: BoxDecoration(
        color: colors.bg,
        border: Border(top: BorderSide(color: colors.line)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          vertical: BannerAdSlot.verticalPadding,
        ),
        child: Center(
          child: SizedBox(
            width: size.width,
            height: size.height,
            child: _loaded ? banner.buildView() : null,
          ),
        ),
      ),
    );
  }
}
