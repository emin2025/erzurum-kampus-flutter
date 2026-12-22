import 'dart:async';

import 'package:erzurum_kampus/theme/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../services/legal_service.dart';
import '../services/reklam_sdk.dart';

/// Ekran genişliğine uyan reklam şeridi.
///
/// Yeri baştan ayrılır: reklam gelince alttaki ilanlar aşağı kaymaz. (Eskiden
/// yükseklik sıfırdan ~60 piksele çıkıyor, okurken liste zıplıyordu.) Reklam
/// gelmezse boşluk kapanır; ekranın yukarısında kalan bir şerit ise liste
/// oynamasın diye olduğu gibi bırakılır.
class AdBannerWidget extends StatefulWidget {
  const AdBannerWidget({super.key});

  @override
  State<AdBannerWidget> createState() => _AdBannerWidgetState();
}

class _AdBannerWidgetState extends State<AdBannerWidget> {
  /// Genişliğe göre reklam boyutu: SDK'ya her şeritte yeniden sorulmaz ve
  /// ayrılan yer ikinci şeritten itibaren tam doğru olur.
  static final Map<int, AdSize> _boyutlar = {};
  static const _tahminiYukseklik = 60.0;

  BannerAd? _ad;
  double _yukseklik = _tahminiYukseklik;
  bool _istendi = false;
  bool _kapali = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Yükleme sürerken bağımlılıklar yine değişebilir (klavye, tema);
    // eskiden her seferinde yeni bir reklam isteniyordu.
    if (_istendi) return;
    _istendi = true;
    final en = MediaQuery.sizeOf(context).width.truncate();
    _yukseklik = _boyutlar[en]?.height.toDouble() ?? _tahminiYukseklik;
    unawaited(_loadAd(en));
  }

  Future<void> _loadAd(int en) async {
    try {
      await ReklamSdk.hazir();
      if (!mounted) return;
      final boyut = _boyutlar[en] ??=
          await AdSize.getCurrentOrientationAnchoredAdaptiveBannerAdSize(en) ??
              AdSize.banner;
      if (!mounted) return;
      if (boyut.height.toDouble() != _yukseklik) {
        setState(() => _yukseklik = boyut.height.toDouble());
      }

      await BannerAd(
        adUnitId: ReklamBirimi.serit,
        request: AdConsentService.instance.buildRequest(),
        size: boyut,
        listener: BannerAdListener(
          onAdLoaded: (ad) {
            if (!mounted) {
              ad.dispose();
              return;
            }
            setState(() => _ad = ad as BannerAd);
          },
          onAdFailedToLoad: (ad, _) {
            ad.dispose();
            _gelmedi();
          },
        ),
      ).load();
    } catch (e) {
      debugPrint('Reklam yüklenemedi: $e');
      _gelmedi();
    }
  }

  void _gelmedi() {
    if (!mounted || _kapali || _yukarida) return;
    setState(() => _kapali = true);
  }

  /// Şerit, listenin görünen kısmının üstünde mi kaldı?
  bool get _yukarida {
    final kutu = context.findRenderObject();
    final cerceve =
        Scrollable.maybeOf(context, axis: Axis.vertical)?.context.findRenderObject();
    if (kutu is! RenderBox || cerceve is! RenderBox) return false;
    if (!kutu.attached || !kutu.hasSize) return false;
    return kutu.localToGlobal(Offset.zero, ancestor: cerceve).dy < 0;
  }

  @override
  void dispose() {
    _ad?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ad = _ad;
    return AnimatedSize(
      duration: const Duration(milliseconds: 220),
      curve: const Cubic(0.25, 1, 0.5, 1),
      alignment: Alignment.topCenter,
      child: _kapali
          ? const SizedBox(width: double.infinity)
          : Container(
              width: double.infinity,
              height: _yukseklik,
              color: context.kcBg,
              alignment: Alignment.center,
              child: ad == null ? null : AdWidget(ad: ad),
            ),
    );
  }
}
