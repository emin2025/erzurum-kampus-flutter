import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import '../services/legal_service.dart';
import '../services/reklam_sdk.dart';

const _kBannerAdUnitId = 'ca-app-pub-6471838151370976/9707258808';

class AdBannerWidget extends StatefulWidget {
  const AdBannerWidget({super.key});

  @override
  State<AdBannerWidget> createState() => _AdBannerWidgetState();
}

class _AdBannerWidgetState extends State<AdBannerWidget> {
  BannerAd? _ad;
  bool _loaded = false;
  bool _istendi = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Yükleme sürerken bağımlılıklar yine değişebilir (klavye, tema);
    // eskiden her seferinde yeni bir reklam isteniyordu.
    if (!_istendi) {
      _istendi = true;
      _loadAd();
    }
  }

  Future<void> _loadAd() async {
    await ReklamSdk.hazir();
    if (!mounted) return;
    final width = MediaQuery.of(context).size.width.truncate();
    final size = await AdSize.getCurrentOrientationAnchoredAdaptiveBannerAdSize(width);
    if (!mounted) return;

    final ad = BannerAd(
      adUnitId: _kBannerAdUnitId,
      request: AdConsentService.instance.buildRequest(),
      size: size ?? AdSize.banner,
      listener: BannerAdListener(
        onAdLoaded: (ad) {
          if (!mounted) {
            ad.dispose();
            return;
          }
          setState(() { _ad = ad as BannerAd; _loaded = true; });
        },
        onAdFailedToLoad: (ad, error) {
          ad.dispose();
        },
      ),
    );
    await ad.load();
  }

  @override
  void dispose() {
    _ad?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded || _ad == null) return const SizedBox.shrink();
    return Container(
      color: Colors.white,
      alignment: Alignment.center,
      width: double.infinity,
      height: _ad!.size.height.toDouble(),
      child: AdWidget(ad: _ad!),
    );
  }
}
