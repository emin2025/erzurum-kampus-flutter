import 'package:erzurum_kampus/core/dostca_hata.dart';
import 'package:erzurum_kampus/theme/app_colors.dart';
import 'package:erzurum_kampus/widgets/kampus_ton.dart';
import 'package:flutter/material.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  Boş, hata ve yükleniyor görünümleri — bütün ekranlarda aynı dil
//
//  • KampusDurum       : "burada henüz bir şey yok" / "yüklenemedi" + ne yapmalı
//  • KampusDurumSayfasi: aynısı, listenin yerine (aşağı çekip yenilenebilir)
//  • IskeletNabzi      : içerik gelene kadar onun biçiminde duran yer tutucular
// ─────────────────────────────────────────────────────────────────────────────

class KampusDurum extends StatelessWidget {
  const KampusDurum({
    super.key,
    required this.ikon,
    required this.baslik,
    this.mesaj,
    this.ton = KampusTon.bilgi,
    this.aksiyonEtiketi,
    this.aksiyonIkonu,
    this.aksiyon,
    this.ikincilEtiket,
    this.ikincil,
    this.yogun = false,
  });

  /// Veri alınamadığında. Sorunun internetten mi başka bir yerden mi
  /// kaynaklandığını [hata]dan anlar; teknik ayrıntı göstermez.
  factory KampusDurum.hata({
    Key? key,
    Object? hata,
    required VoidCallback tekrar,
    String baslik = 'Şu an yüklenemedi',
    String? mesaj,
    bool yogun = false,
  }) {
    final baglanti = DostcaHata.baglantiMi(hata);
    return KampusDurum(
      key: key,
      ikon: baglanti ? Icons.wifi_off_rounded : Icons.cloud_off_rounded,
      ton: KampusTon.uyari,
      baslik: baglanti ? 'Bağlantı kurulamadı' : baslik,
      mesaj: mesaj ?? DostcaHata.metin(hata),
      aksiyonEtiketi: 'Tekrar Dene',
      aksiyonIkonu: Icons.refresh_rounded,
      aksiyon: tekrar,
      yogun: yogun,
    );
  }

  final IconData ikon;
  final String baslik;
  final String? mesaj;
  final KampusTon ton;
  final String? aksiyonEtiketi;
  final IconData? aksiyonIkonu;
  final VoidCallback? aksiyon;
  final String? ikincilEtiket;
  final VoidCallback? ikincil;

  /// Sayfanın bir bölümünde (sekme, kart içi) kullanılırken daha küçük.
  final bool yogun;

  @override
  Widget build(BuildContext context) {
    final r = ton.renkler(Theme.of(context).brightness);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 28, vertical: yogun ? 20 : 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              KampusIkonRozeti(renkler: r, ikon: ikon, boyut: yogun ? 52 : 68),
              SizedBox(height: yogun ? 16 : 22),
              Text(
                baslik,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: yogun ? 16 : 18,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                  height: 1.25,
                  color: context.kcText,
                ),
              ),
              if (mesaj != null && mesaj!.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  mesaj!,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14, height: 1.5, color: context.kcSub),
                ),
              ],
              if (aksiyon != null && aksiyonEtiketi != null) ...[
                SizedBox(height: yogun ? 16 : 22),
                FilledButton(
                  onPressed: aksiyon,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 48),
                    padding: const EdgeInsets.symmetric(horizontal: 22),
                    backgroundColor: const Color(0xFF4F46E5),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (aksiyonIkonu != null) ...[
                        Icon(aksiyonIkonu, size: 18),
                        const SizedBox(width: 8),
                      ],
                      Flexible(
                        child: Text(
                          aksiyonEtiketi!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 14.5, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (ikincil != null && ikincilEtiket != null) ...[
                const SizedBox(height: 4),
                TextButton(
                  onPressed: ikincil,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 44),
                    foregroundColor: context.kcVurgu,
                  ),
                  child: Text(ikincilEtiket!),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// [KampusDurum]u listenin yerine koyar: boşluğun ortasında durur, ekran
/// küçükse kayar ve aşağı çekince yenileme çalışmaya devam eder.
class KampusDurumSayfasi extends StatelessWidget {
  const KampusDurumSayfasi({super.key, required this.child, this.controller});

  final Widget child;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (_, sinir) => SingleChildScrollView(
        controller: controller,
        physics: const AlwaysScrollableScrollPhysics(),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: sinir.hasBoundedHeight ? sinir.maxHeight : 0,
          ),
          child: child,
        ),
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
//  Yer tutucular
// ═════════════════════════════════════════════════════════════════════════════

/// İçindeki [IskeletKutu]ları hafifçe nabız gibi attırır. Kısa beklemede
/// göz kırpmasın diye birkaç yüz milisaniye sonra belirir.
class IskeletNabzi extends StatefulWidget {
  const IskeletNabzi({super.key, required this.child});

  final Widget child;

  @override
  State<IskeletNabzi> createState() => _IskeletNabziState();
}

class _IskeletNabziState extends State<IskeletNabzi>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  late final Animation<double> _opaklik =
      Tween(begin: 0.5, end: 1.0).animate(_c);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.value = 0.7;
    } else if (!_c.isAnimating) {
      _c.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Yükleniyor',
      child: ExcludeSemantics(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 360),
          curve: const Interval(0.35, 1, curve: Curves.easeOut),
          builder: (_, t, child) => Opacity(opacity: t, child: child),
          child: FadeTransition(opacity: _opaklik, child: widget.child),
        ),
      ),
    );
  }
}

class IskeletKutu extends StatelessWidget {
  const IskeletKutu({
    super.key,
    this.en,
    required this.boy,
    this.yaricap = 7,
    this.daire = false,
  });

  final double? en;
  final double boy;
  final double yaricap;
  final bool daire;

  @override
  Widget build(BuildContext context) => Container(
        width: daire ? boy : en,
        height: boy,
        decoration: BoxDecoration(
          color: context.isDark ? const Color(0xFF262626) : const Color(0xFFE8EBF4),
          shape: daire ? BoxShape.circle : BoxShape.rectangle,
          borderRadius: daire ? null : BorderRadius.circular(yaricap),
        ),
      );
}

/// Akıştaki ilan kartının biçiminde yer tutucu.
class IlanIskeleti extends StatelessWidget {
  const IlanIskeleti({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.kcSurf,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: context.kcBord.withValues(alpha: 0.6)),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IskeletKutu(boy: 42, daire: true),
              SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    IskeletKutu(en: 130, boy: 13),
                    SizedBox(height: 8),
                    IskeletKutu(en: 84, boy: 10),
                  ],
                ),
              ),
              IskeletKutu(en: 64, boy: 24, yaricap: 12),
            ],
          ),
          SizedBox(height: 14),
          AspectRatio(
            aspectRatio: 1.35,
            child: IskeletKutu(boy: double.infinity, yaricap: 16),
          ),
          SizedBox(height: 14),
          IskeletKutu(en: 110, boy: 18),
          SizedBox(height: 10),
          IskeletKutu(boy: 12, en: double.infinity),
          SizedBox(height: 8),
          IskeletKutu(en: 210, boy: 12),
        ],
      ),
    );
  }
}

/// Avatar + iki satır yazıdan oluşan listeler (mesajlar, engellenenler).
class SatirIskeleti extends StatelessWidget {
  const SatirIskeleti({
    super.key,
    this.avatar = 52,
    this.dolgu = const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
  });

  final double avatar;
  final EdgeInsetsGeometry dolgu;

  @override
  Widget build(BuildContext context) => Padding(
        padding: dolgu,
        child: Row(
          children: [
            IskeletKutu(boy: avatar, daire: true),
            const SizedBox(width: 14),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  IskeletKutu(en: 140, boy: 14),
                  SizedBox(height: 9),
                  IskeletKutu(en: 200, boy: 11),
                ],
              ),
            ),
          ],
        ),
      );
}

/// Yüklenirken [adet] yer tutucuyu alt alta dizer; kaydırılmaz.
class IskeletListesi extends StatelessWidget {
  const IskeletListesi({
    super.key,
    required this.satir,
    this.adet = 6,
    this.dolgu = EdgeInsets.zero,
  });

  final Widget satir;
  final int adet;
  final EdgeInsetsGeometry dolgu;

  @override
  Widget build(BuildContext context) => IskeletNabzi(
        child: ListView.builder(
          padding: dolgu,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: adet,
          itemBuilder: (_, _) => satir,
        ),
      );
}
