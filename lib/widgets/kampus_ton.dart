import 'package:flutter/material.dart';

/// Bildirim ve ipucu kartlarının duygu tonu. Renkler uygulamanın kendi
/// gradyanlarından gelir (ilan türü kartları, medya seçenekleri, ana buton):
///
///  • bilgi  — nötr bilgilendirme          (indigo → menekşe, fotoğraf seçeneği)
///  • ipucu  — yol gösteren küçük tavsiye  (bal → turuncu)
///  • basari — tamamlanan iş               (zümrüt → gök, bağış kartı)
///  • uyari  — kolayca düzelecek bir eksik (turuncu → kırmızı, kayıp eşya kartı)
///  • hata   — işlem başarısız             (kırmızı → gül)
///  • sihir  — uygulamanın kendiliğinden yaptığı akıllı şeyler, ör. görselden
///             isim okuma                  (indigo → mor, ana buton / ikinci el)
enum KampusTon { bilgi, ipucu, basari, uyari, hata, sihir }

@immutable
class KampusTonRenkleri {
  const KampusTonRenkleri({
    required this.gradyan,
    required this.koyu,
    required this.vurgu,
    required this.zemin,
    required this.zeminGradyan,
    required this.kenar,
    required this.baslik,
    required this.metin,
    required this.ikon,
  });

  /// İkon rozeti ve ilerleme çizgisi gradyanı.
  final List<Color> gradyan;

  /// Beyaz yazının üstünde durabildiği koyu ton (dolu buton, bağlantı yazısı).
  /// Beyazla kontrastı ≥ 4.5:1.
  final Color koyu;

  /// İnce vurgular (yükleme göstergesi, çizgiler).
  final Color vurgu;

  /// Kartın düz zemin rengi.
  final Color zemin;

  /// Kartın çok hafif iki tonlu zemini.
  final List<Color> zeminGradyan;

  /// Yarı saydam kenar çizgisi.
  final Color kenar;

  /// Başlık rengi (zemin üzerinde yüksek kontrast).
  final Color baslik;

  /// Gövde metni rengi.
  final Color metin;

  /// Tonun varsayılan ikonu.
  final IconData ikon;
}

extension KampusTonRenk on KampusTon {
  KampusTonRenkleri renkler(Brightness parlaklik) {
    final (List<Color> gradyan, Color koyu, Color koyuMetin, IconData ikon) = switch (this) {
      KampusTon.bilgi  => (const [Color(0xFF6366F1), Color(0xFF8B5CF6)], const Color(0xFF4F46E5), const Color(0xFF312E81), Icons.info_rounded),
      KampusTon.ipucu  => (const [Color(0xFFF59E0B), Color(0xFFF97316)], const Color(0xFFB45309), const Color(0xFF78350F), Icons.lightbulb_rounded),
      KampusTon.basari => (const [Color(0xFF10B981), Color(0xFF0EA5E9)], const Color(0xFF047857), const Color(0xFF064E3B), Icons.check_circle_rounded),
      KampusTon.uyari  => (const [Color(0xFFF97316), Color(0xFFEF4444)], const Color(0xFFC2410C), const Color(0xFF7C2D12), Icons.priority_high_rounded),
      KampusTon.hata   => (const [Color(0xFFEF4444), Color(0xFFE11D48)], const Color(0xFFDC2626), const Color(0xFF7F1D1D), Icons.error_rounded),
      KampusTon.sihir  => (const [Color(0xFF4F46E5), Color(0xFF7C3AED)], const Color(0xFF6D28D9), const Color(0xFF4C1D95), Icons.auto_awesome_rounded),
    };
    final ilk = gradyan.first;
    final son = gradyan.last;

    if (parlaklik == Brightness.light) {
      return KampusTonRenkleri(
        gradyan     : gradyan,
        koyu        : koyu,
        vurgu       : ilk,
        zemin       : Color.alphaBlend(ilk.withValues(alpha: 0.08), Colors.white),
        zeminGradyan: [
          Color.alphaBlend(ilk.withValues(alpha: 0.09), Colors.white),
          Color.alphaBlend(son.withValues(alpha: 0.05), Colors.white),
        ],
        kenar       : ilk.withValues(alpha: 0.2),
        baslik      : koyuMetin,
        metin       : koyuMetin.withValues(alpha: 0.8),
        ikon        : ikon,
      );
    }

    // Koyu tema: yüzeyi gölgeyle değil hafif aydınlatılmış zeminle ayır,
    // doygun renkleri biraz yumuşat.
    const yuzey = Color(0xFF141414);
    final yumusak = Color.lerp(ilk, Colors.white, 0.28)!;
    return KampusTonRenkleri(
      gradyan     : gradyan,
      koyu        : koyu,
      vurgu       : yumusak,
      zemin       : Color.alphaBlend(ilk.withValues(alpha: 0.16), yuzey),
      zeminGradyan: [
        Color.alphaBlend(ilk.withValues(alpha: 0.18), yuzey),
        Color.alphaBlend(son.withValues(alpha: 0.10), yuzey),
      ],
      kenar       : yumusak.withValues(alpha: 0.22),
      baslik      : Color.lerp(yumusak, Colors.white, 0.6)!,
      metin       : Colors.white.withValues(alpha: 0.74),
      ikon        : ikon,
    );
  }
}

/// Uygulamanın ikon kutusu dili: gradyan dolgu, beyaz ikon, rengin kendi
/// gölgesi (ilan türü kartlarındaki seçili ikonlar gibi).
class KampusIkonRozeti extends StatelessWidget {
  const KampusIkonRozeti({
    super.key,
    required this.renkler,
    this.ikon,
    this.boyut = 40,
    this.yukleniyor = false,
  });

  final KampusTonRenkleri renkler;
  final IconData? ikon;
  final double boyut;
  final bool yukleniyor;

  @override
  Widget build(BuildContext context) {
    final ikonBoyutu = boyut * 0.5;
    return Container(
      width: boyut,
      height: boyut,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: renkler.gradyan,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(boyut * 0.3),
        boxShadow: [
          BoxShadow(
            color: renkler.gradyan.first.withValues(alpha: 0.32),
            blurRadius: boyut * 0.3,
            offset: Offset(0, boyut * 0.1),
          ),
        ],
      ),
      child: Center(
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          child: yukleniyor
              ? SizedBox(
                  key: const ValueKey('yukleniyor'),
                  width: ikonBoyutu * 0.85,
                  height: ikonBoyutu * 0.85,
                  child: const CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                )
              : Icon(
                  ikon ?? renkler.ikon,
                  key: ValueKey(ikon ?? renkler.ikon),
                  size: ikonBoyutu,
                  color: Colors.white,
                ),
        ),
      ),
    );
  }
}
