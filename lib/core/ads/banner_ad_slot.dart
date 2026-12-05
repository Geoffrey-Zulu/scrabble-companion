import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../design/design.dart';
import 'ad_ids.dart';
import 'ads_controller.dart';

/// Small 320×50 banner. Takes no space until an ad has actually loaded, so
/// offline users or users with no ad fill see the app exactly as before.
class BannerAdSlot extends ConsumerWidget {
  const BannerAdSlot({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final canShowAds = ref.watch(
      adsControllerProvider.select((state) => state.canShowAds),
    );
    final adUnitId = AdIds.banner;
    if (!canShowAds || adUnitId == null) {
      return const SizedBox.shrink();
    }
    return _LoadedBanner(adUnitId: adUnitId);
  }
}

class _LoadedBanner extends StatefulWidget {
  const _LoadedBanner({required this.adUnitId});

  final String adUnitId;

  @override
  State<_LoadedBanner> createState() => _LoadedBannerState();
}

class _LoadedBannerState extends State<_LoadedBanner> {
  BannerAd? _ad;
  var _loaded = false;

  @override
  void initState() {
    super.initState();
    _ad = BannerAd(
      adUnitId: widget.adUnitId,
      size: AdSize.banner,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (_) {
          if (mounted) {
            setState(() => _loaded = true);
          }
        },
        onAdFailedToLoad: (ad, error) {
          debugPrint('Banner ad failed to load: ${error.message}');
          ad.dispose();
          if (mounted) {
            setState(() {
              _ad = null;
              _loaded = false;
            });
          }
        },
      ),
    )..load();
  }

  @override
  void dispose() {
    _ad?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ad = _ad;
    if (!_loaded || ad == null) {
      return const SizedBox.shrink();
    }
    final colors = context.appColors;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.bg,
        border: Border(top: BorderSide(color: colors.line)),
      ),
      child: Padding(
        // Breathing room keeps the ad clear of the nav buttons below it
        // (AdMob policy on accidental clicks).
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
        child: Center(
          child: SizedBox(
            width: ad.size.width.toDouble(),
            height: ad.size.height.toDouble(),
            child: AdWidget(ad: ad),
          ),
        ),
      ),
    );
  }
}
