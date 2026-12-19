import 'dart:async';
import 'dart:ui' show PlatformDispatcher;

import 'package:erzurum_kampus/widgets/kampus_ton.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  KampusIpucu — ekranın içinde duran tatlı bilgi / ipucu kartı
//
//  • 6 ton (bilgi, ipucu, başarı, uyarı, hata, sihir) — kampus_ton.dart
//  • İsteğe bağlı kapatma; [hatirlaAnahtari] verilirse kapatılan ipucu bir daha
//    gösterilmez (cihazda saklanır).
//  • Aksiyon butonları (ör. "Tekrar Dene" ya da isim önerisi çipleri).
//  • [yukleniyor] true iken ikonun yerinde küçük bir gösterge döner.
//  • Ekran temadan bağımsız hep açık renkliyse [parlaklik] ile sabitlenir.
// ─────────────────────────────────────────────────────────────────────────────

class KampusIpucuAksiyonu {
  const KampusIpucuAksiyonu({
    required this.etiket,
    required this.onTap,
    this.ikon,
    this.vurgulu = false,
  });

  final String etiket;
  final VoidCallback onTap;
  final IconData? ikon;

  /// true ise dolu (renkli) buton; değilse sade.
  final bool vurgulu;
}

class KampusIpucu extends StatefulWidget {
  const KampusIpucu({
    super.key,
    required this.baslik,
    this.mesaj,
    this.ton = KampusTon.ipucu,
    this.ikon,
    this.kapatilabilir = false,
    this.hatirlaAnahtari,
    this.aksiyonlar = const [],
    this.yukleniyor = false,
    this.parlaklik,
    this.yogun = false,
    this.onKapat,
  });

  final String baslik;
  final String? mesaj;
  final KampusTon ton;
  final IconData? ikon;
  final bool kapatilabilir;

  /// Verilirse kart kapatıldığında bu anahtar saklanır ve kart bir daha
  /// gösterilmez. ([kapatilabilir] otomatik olarak true kabul edilir.)
  final String? hatirlaAnahtari;
  final List<KampusIpucuAksiyonu> aksiyonlar;
  final bool yukleniyor;
  final Brightness? parlaklik;
  final bool yogun;
  final VoidCallback? onKapat;

  @override
  State<KampusIpucu> createState() => _KampusIpucuState();
}

class _KampusIpucuState extends State<KampusIpucu> with TickerProviderStateMixin {
  late final AnimationController _giris = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
  );
  // Kapanırken yükseklik yumuşakça toplanır (alttaki içerik zıplamasın).
  late final AnimationController _cikis = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
    value: 1,
  );

  // Eğriler bir kez kurulur; build içinde oluşturulsaydı her yeniden çizimde
  // denetleyiciye yeni bir dinleyici eklenirdi.
  late final CurvedAnimation _girisEgrisi =
      CurvedAnimation(parent: _giris, curve: const Cubic(0.25, 1, 0.5, 1));
  late final CurvedAnimation _cikisEgrisi =
      CurvedAnimation(parent: _cikis, curve: Curves.easeInCubic);
  late final Animation<Offset> _kayma =
      Tween(begin: const Offset(0, 0.06), end: Offset.zero).animate(_girisEgrisi);

  bool _gizli = false;

  bool get _azHareket =>
      PlatformDispatcher.instance.accessibilityFeatures.disableAnimations;

  @override
  void initState() {
    super.initState();
    final anahtar = widget.hatirlaAnahtari;
    if (anahtar == null) {
      _goster();
      return;
    }
    final durum = KapatilanIpuclari.durum(anahtar);
    if (durum == true) {
      _gizli = true;
    } else if (durum == false) {
      _goster();
    } else {
      // Tercihler henüz yüklenmediyse, yüklenince karar ver (titreme olmasın).
      KapatilanIpuclari.yukle().then((_) {
        if (!mounted) return;
        if (KapatilanIpuclari.durum(anahtar) == true) {
          setState(() => _gizli = true);
        } else {
          _goster();
        }
      });
    }
  }

  void _goster() {
    if (_azHareket) {
      _giris.value = 1;
    } else {
      _giris.forward();
    }
  }

  @override
  void dispose() {
    _girisEgrisi.dispose();
    _cikisEgrisi.dispose();
    _giris.dispose();
    _cikis.dispose();
    super.dispose();
  }

  Future<void> _kapat() async {
    HapticFeedback.selectionClick();
    if (_azHareket) {
      _cikis.value = 0;
    } else {
      await _cikis.reverse();
    }
    if (!mounted) return;
    setState(() => _gizli = true);
    final anahtar = widget.hatirlaAnahtari;
    if (anahtar != null) unawaited(KapatilanIpuclari.kapat(anahtar));
    widget.onKapat?.call();
  }

  @override
  Widget build(BuildContext context) {
    if (_gizli) return const SizedBox.shrink();

    final parlaklik = widget.parlaklik ?? Theme.of(context).brightness;
    final r = widget.ton.renkler(parlaklik);
    final y = widget.yogun;
    final kapatilabilir = widget.kapatilabilir || widget.hatirlaAnahtari != null;

    final kart = Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(
        y ? 11 : 13,
        y ? 10 : 12,
        kapatilabilir ? 4 : (y ? 12 : 14),
        y ? 11 : 13,
      ),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: r.zeminGradyan,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(y ? 14 : 16),
        border: Border.all(color: r.kenar),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          KampusIkonRozeti(
            renkler: r,
            ikon: widget.ikon,
            yukleniyor: widget.yukleniyor,
            boyut: y ? 30 : 34,
          ),
          SizedBox(width: y ? 10 : 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: EdgeInsets.only(top: y ? 6 : 8),
                  child: Text(
                    widget.baslik,
                    style: TextStyle(
                      fontSize: y ? 12.5 : 13.5,
                      fontWeight: FontWeight.w800,
                      height: 1.3,
                      color: r.baslik,
                    ),
                  ),
                ),
                if (widget.mesaj != null && widget.mesaj!.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    widget.mesaj!,
                    style: TextStyle(
                      fontSize: y ? 12 : 12.5,
                      height: 1.45,
                      color: r.metin,
                    ),
                  ),
                ],
                if (widget.aksiyonlar.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final a in widget.aksiyonlar)
                        _AksiyonButonu(aksiyon: a, renkler: r, parlaklik: parlaklik),
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (kapatilabilir)
            SizedBox(
              width: 36,
              height: 36,
              child: IconButton(
                onPressed: _kapat,
                tooltip: 'Kapat',
                padding: EdgeInsets.zero,
                icon: Icon(Icons.close_rounded, size: 17, color: r.metin.withValues(alpha: 0.6)),
              ),
            ),
        ],
      ),
    );

    return SizeTransition(
      sizeFactor: _cikisEgrisi,
      axisAlignment: -1,
      child: FadeTransition(
        opacity: _cikis,
        child: FadeTransition(
          opacity: _girisEgrisi,
          child: SlideTransition(
            position: _kayma,
            child: Semantics(container: true, liveRegion: true, child: kart),
          ),
        ),
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
//  Parçalar
// ═════════════════════════════════════════════════════════════════════════════

class _AksiyonButonu extends StatefulWidget {
  const _AksiyonButonu({
    required this.aksiyon,
    required this.renkler,
    required this.parlaklik,
  });

  final KampusIpucuAksiyonu aksiyon;
  final KampusTonRenkleri renkler;
  final Brightness parlaklik;

  @override
  State<_AksiyonButonu> createState() => _AksiyonButonuState();
}

class _AksiyonButonuState extends State<_AksiyonButonu> {
  bool _basili = false;

  @override
  Widget build(BuildContext context) {
    final a = widget.aksiyon;
    final r = widget.renkler;
    final koyu = widget.parlaklik == Brightness.dark;
    // Dolu buton koyu tonla dolar: beyaz yazı her temada ≥ 4.5:1 kontrast.
    final zemin = a.vurgulu
        ? r.koyu
        : (koyu ? Colors.white.withValues(alpha: 0.06) : Colors.white);
    final yazi = a.vurgulu ? Colors.white : (koyu ? r.baslik : r.koyu);

    return Semantics(
      button: true,
      label: a.etiket,
      child: GestureDetector(
        onTapDown: (_) => setState(() => _basili = true),
        onTapUp: (_) => setState(() => _basili = false),
        onTapCancel: () => setState(() => _basili = false),
        onTap: () {
          HapticFeedback.selectionClick();
          a.onTap();
        },
        child: AnimatedScale(
          scale: _basili ? 0.97 : 1,
          duration: const Duration(milliseconds: 100),
          curve: Curves.easeOut,
          child: Container(
            constraints: const BoxConstraints(minHeight: 36),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: zemin,
              borderRadius: BorderRadius.circular(10),
              border: a.vurgulu ? null : Border.all(color: r.kenar),
              boxShadow: a.vurgulu
                  ? [
                      BoxShadow(
                        color: r.koyu.withValues(alpha: 0.28),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ]
                  : null,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (a.ikon != null) ...[
                  Icon(a.ikon, size: 15, color: yazi),
                  const SizedBox(width: 6),
                ],
                Flexible(
                  child: Text(
                    a.etiket,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: yazi),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
//  Kapatılan ipuçlarının cihazdaki kaydı
// ═════════════════════════════════════════════════════════════════════════════

abstract final class KapatilanIpuclari {
  static const String _tercihAnahtari = 'kapatilan_ipuclari';
  static Set<String>? _kume;
  static Future<void>? _yukleme;

  /// null: henüz yüklenmedi, true: kapatılmış, false: gösterilebilir.
  static bool? durum(String anahtar) => _kume?.contains(anahtar);

  /// main() içinde erken çağrılırsa ipuçları ilk karede doğru görünür.
  static Future<void> yukle() => _yukleme ??= () async {
        try {
          final tercihler = await SharedPreferences.getInstance();
          _kume = (tercihler.getStringList(_tercihAnahtari) ?? const <String>[]).toSet();
        } catch (_) {
          _kume = <String>{};
        }
      }();

  static Future<void> kapat(String anahtar) async {
    await yukle();
    if (!_kume!.add(anahtar)) return;
    try {
      final tercihler = await SharedPreferences.getInstance();
      await tercihler.setStringList(_tercihAnahtari, _kume!.toList());
    } catch (_) {}
  }

  /// Tüm ipuçlarını yeniden göster (ör. ayarlardaki "İpuçlarını sıfırla").
  static Future<void> sifirla() async {
    await yukle();
    _kume!.clear();
    try {
      final tercihler = await SharedPreferences.getInstance();
      await tercihler.remove(_tercihAnahtari);
    } catch (_) {}
  }
}
