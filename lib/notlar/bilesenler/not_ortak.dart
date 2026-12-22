import 'package:cached_network_image/cached_network_image.dart';
import 'package:erzurum_kampus/core/fiyat_formatter.dart';
import 'package:erzurum_kampus/core/turkce.dart';
import 'package:erzurum_kampus/core/zaman.dart';
import 'package:erzurum_kampus/theme/app_colors.dart';
import 'package:erzurum_kampus/widgets/kampus_onay.dart';
import 'package:flutter/material.dart';

import '../ders_notu.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  Ders notları ekranlarının ortak görsel parçaları
// ─────────────────────────────────────────────────────────────────────────────

abstract final class NotRenkleri {
  static const marka = [
    Color(0xFF312E81),
    Color(0xFF6366F1),
    Color(0xFF8B5CF6),
  ];

  static const ucretsiz = Color(0xFF047857);
  static const satilik = Color(0xFF4F46E5);
  static const yildiz = Color(0xFFF59E0B);

  static Color ucretsizZemin(BuildContext c) =>
      c.isDark ? const Color(0xFF0B2A22) : const Color(0xFFECFDF5);
  static Color satilikZemin(BuildContext c) =>
      c.isDark ? const Color(0xFF1E1B4B) : AppColors.accentSoft;
  static Color ucretsizYazi(BuildContext c) =>
      c.isDark ? const Color(0xFF6EE7B7) : ucretsiz;
  static Color satilikYazi(BuildContext c) =>
      c.isDark ? const Color(0xFFA5B4FC) : satilik;

  /// Kapağı olmayan notlara ders adından türetilen, her seferinde aynı renk.
  static const _kapakPaleti = <List<Color>>[
    [Color(0xFF312E81), Color(0xFF6366F1)],
    [Color(0xFF115E59), Color(0xFF14B8A6)],
    [Color(0xFF9A3412), Color(0xFFF97316)],
    [Color(0xFF1E3A8A), Color(0xFF3B82F6)],
    [Color(0xFF6B21A8), Color(0xFFA855F7)],
    [Color(0xFF9F1239), Color(0xFFF43F5E)],
    [Color(0xFF065F46), Color(0xFF10B981)],
    [Color(0xFF334155), Color(0xFF64748B)],
  ];

  static List<Color> kapak(String anahtar) {
    var h = 0;
    for (final c in anahtar.codeUnits) {
      h = (h * 31 + c) & 0x7fffffff;
    }
    return _kapakPaleti[h % _kapakPaleti.length];
  }
}

abstract final class NotBicim {
  /// 150 → "150 ₺", 1250 → "1.250 ₺", 12.5 → "12,50 ₺"
  ///
  /// İlanlardaki yazımla aynı: tutar önce, ₺ sonra.
  static String fiyat(double? f) {
    if (f == null) return '';
    final toplam = (f * 100).round();
    final kurus = toplam % 100;
    final lira = BinlikAyiriciFormatter.bicimle('${toplam ~/ 100}');
    return kurus == 0
        ? '$lira ₺'
        : '$lira,${kurus.toString().padLeft(2, '0')} ₺';
  }

  /// 950 → "950", 1200 → "1,2B"
  static String sayi(int n) {
    if (n < 1000) return '$n';
    final b = n / 1000;
    final s = b >= 10 ? b.toStringAsFixed(0) : b.toStringAsFixed(1);
    return '${s.replaceAll('.', ',').replaceAll(',0', '')}B';
  }

  static String puan(double p) => p.toStringAsFixed(1).replaceAll('.', ',');

  static String zaman(DateTime? t) => Zaman.once(t);

  /// "Fizik I · 3. Dönem" gibi kısa satır.
  static String dersSatiri(DersNotu n) =>
      [n.ders, n.donem].where((s) => s.trim().isNotEmpty).join(' · ');
}

/// Notun kapağı: yüklenen görsel; yoksa dersin baş harfleriyle defter
/// görünümlü bir kapak üretilir.
class NotKapagi extends StatelessWidget {
  const NotKapagi({
    super.key,
    required this.not,
    this.yaricap = 14,
    this.kucuk = false,
  });

  final DersNotu not;
  final double yaricap;
  final bool kucuk;

  @override
  Widget build(BuildContext context) {
    final url = not.kapak;
    final uretilen = UretilenKapak(
      anahtar: not.ders.isNotEmpty ? not.ders : not.baslik,
      tur: not.tur,
      kucuk: kucuk,
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(yaricap),
      child: url == null
          ? uretilen
          : CachedNetworkImage(
              imageUrl: url,
              fit: BoxFit.cover,
              fadeInDuration: const Duration(milliseconds: 180),
              memCacheWidth: kucuk ? 300 : 900,
              placeholder: (_, _) => uretilen,
              errorWidget: (_, _, _) => uretilen,
            ),
    );
  }
}

class UretilenKapak extends StatelessWidget {
  const UretilenKapak({
    super.key,
    required this.anahtar,
    required this.tur,
    this.kucuk = false,
  });

  final String anahtar;
  final NotTuru tur;
  final bool kucuk;

  String get _harfler {
    final kelimeler = anahtar
        .trim()
        .split(RegExp(r'\s+'))
        .where((k) => k.isNotEmpty)
        .toList();
    if (kelimeler.isEmpty) return 'N';
    if (kelimeler.length == 1) {
      return Turkce.buyuk(kelimeler.first.characters.take(2).toString());
    }
    return Turkce.buyuk(
      kelimeler[0].characters.first + kelimeler[1].characters.first,
    );
  }

  @override
  Widget build(BuildContext context) {
    final renk = NotRenkleri.kapak(anahtar);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: renk,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: CustomPaint(
        painter: _DefterCizgileri(),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _harfler,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: kucuk ? 22 : 40,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                  height: 1.05,
                ),
              ),
              SizedBox(height: kucuk ? 4 : 8),
              Icon(
                tur == NotTuru.pdf
                    ? Icons.picture_as_pdf_rounded
                    : Icons.photo_library_rounded,
                color: Colors.white.withValues(alpha: 0.75),
                size: kucuk ? 14 : 22,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DefterCizgileri extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final cizgi = Paint()
      ..color = Colors.white.withValues(alpha: 0.08)
      ..strokeWidth = 1;
    for (var y = 14.0; y < size.height; y += 14) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), cizgi);
    }
    final kenar = Paint()
      ..color = Colors.white.withValues(alpha: 0.14)
      ..strokeWidth = 1.2;
    final x = size.width * 0.16;
    canvas.drawLine(Offset(x, 0), Offset(x, size.height), kenar);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Küçük bilgi rozeti: "Ücretsiz", "₺150", "PDF · 24 sf"…
class NotRozeti extends StatelessWidget {
  const NotRozeti({
    super.key,
    required this.metin,
    required this.renk,
    required this.zemin,
    this.ikon,
    this.buyuk = false,
  });

  final String metin;
  final Color renk;
  final Color zemin;
  final IconData? ikon;
  final bool buyuk;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: buyuk ? 10 : 8,
        vertical: buyuk ? 5 : 3,
      ),
      decoration: BoxDecoration(
        color: zemin,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (ikon != null) ...[
            Icon(ikon, size: buyuk ? 14 : 12, color: renk),
            const SizedBox(width: 4),
          ],
          Text(
            metin,
            style: TextStyle(
              color: renk,
              fontSize: buyuk ? 12.5 : 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.1,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

/// Fiyat ya da "Ücretsiz" rozeti.
class NotFiyatRozeti extends StatelessWidget {
  const NotFiyatRozeti({super.key, required this.not, this.buyuk = false});
  final DersNotu not;
  final bool buyuk;

  @override
  Widget build(BuildContext context) => not.satilik
      ? NotRozeti(
          metin: NotBicim.fiyat(not.fiyat),
          renk: NotRenkleri.satilikYazi(context),
          zemin: NotRenkleri.satilikZemin(context),
          ikon: Icons.sell_rounded,
          buyuk: buyuk,
        )
      : NotRozeti(
          metin: 'Ücretsiz',
          renk: NotRenkleri.ucretsizYazi(context),
          zemin: NotRenkleri.ucretsizZemin(context),
          ikon: Icons.volunteer_activism_rounded,
          buyuk: buyuk,
        );
}

/// Kesirli puanı gösteren yıldız sırası.
class NotYildizlari extends StatelessWidget {
  const NotYildizlari({super.key, required this.puan, this.boyut = 14});
  final double puan;
  final double boyut;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(5, (i) {
        final kalan = puan - i;
        final ikon = kalan >= 0.75
            ? Icons.star_rounded
            : kalan >= 0.25
            ? Icons.star_half_rounded
            : Icons.star_outline_rounded;
        return Icon(ikon, size: boyut, color: NotRenkleri.yildiz);
      }),
    );
  }
}

/// Bölüm başlığı: "Değerlendirmeler  (12)"
class NotBolumBasligi extends StatelessWidget {
  const NotBolumBasligi(this.metin, {super.key, this.sag});
  final String metin;
  final Widget? sag;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Expanded(
            child: Text(
              metin,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: context.kcText,
                letterSpacing: -0.2,
              ),
            ),
          ),
          ?sag,
        ],
      ),
    );
  }
}

/// Ekranların alt sayfası: tutamak + başlık + açıklama + içerik.
Future<T?> notSayfasiAc<T>(
  BuildContext context, {
  required String baslik,
  String? aciklama,
  required Widget Function(BuildContext) icerik,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: context.kcSurf,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (c) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(c).bottom),
      child: SingleChildScrollView(
        // Alt boşluk telefonun gezinme çubuğunu da hesaba katar.
        padding: EdgeInsets.fromLTRB(
          20,
          10,
          20,
          20 + MediaQuery.paddingOf(c).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: c.kcBord,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              baslik,
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: c.kcText,
                letterSpacing: -0.3,
                height: 1.25,
              ),
            ),
            if (aciklama != null) ...[
              const SizedBox(height: 6),
              Text(
                aciklama,
                style: TextStyle(fontSize: 14, color: c.kcSub, height: 1.45),
              ),
            ],
            const SizedBox(height: 18),
            icerik(c),
          ],
        ),
      ),
    ),
  );
}

/// Onay penceresi (uygulamanın ortak penceresi). Onaylanırsa true.
Future<bool> notOnayi(
  BuildContext context, {
  required String baslik,
  required String mesaj,
  required String onay,
  String vazgec = 'Vazgeç',
  bool tehlikeli = false,
  IconData? ikon,
}) => kampusOnay(
  context,
  baslik: baslik,
  mesaj: mesaj,
  onay: onay,
  vazgec: vazgec,
  tehlikeli: tehlikeli,
  ikon: ikon,
);

/// Ekranlarda kullanılan geniş ana buton (gradyan) ve ikincil buton.
class NotButonu extends StatelessWidget {
  const NotButonu({
    super.key,
    required this.etiket,
    required this.onPressed,
    this.ikon,
    this.ikincil = false,
    this.yukleniyor = false,
    this.renk,
  });

  final String etiket;
  final VoidCallback? onPressed;
  final IconData? ikon;
  final bool ikincil;
  final bool yukleniyor;

  /// Ana butonun düz rengi (verilmezse marka gradyanı).
  final Color? renk;

  @override
  Widget build(BuildContext context) {
    final aktif = onPressed != null && !yukleniyor;
    final icerik = yukleniyor
        ? SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2.2,
              color: ikincil ? context.kcVurgu : Colors.white,
            ),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (ikon != null) ...[
                Icon(ikon, size: 19),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    etiket,
                    maxLines: 1,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          );

    if (ikincil) {
      return OutlinedButton(
        onPressed: aktif ? onPressed : null,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(52),
          foregroundColor: context.kcVurgu,
          side: BorderSide(color: context.kcBord),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        child: icerik,
      );
    }

    return Opacity(
      opacity: aktif || yukleniyor ? 1 : 0.5,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: renk,
          gradient: renk == null
              ? const LinearGradient(
                  colors: [Color(0xFF4F46E5), Color(0xFF7C3AED)],
                )
              : null,
          borderRadius: BorderRadius.circular(16),
          boxShadow: aktif && !context.isDark
              ? [
                  BoxShadow(
                    color: (renk ?? AppColors.accent).withValues(alpha: 0.28),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ]
              : null,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: aktif ? onPressed : null,
            borderRadius: BorderRadius.circular(16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52),
              child: Center(
                // Verilmezse düğme alt çubukta bütün ekranı kaplar.
                heightFactor: 1,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: IconTheme(
                    data: const IconThemeData(color: Colors.white),
                    child: DefaultTextStyle.merge(
                      style: const TextStyle(color: Colors.white),
                      child: icerik,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Metin alanının ortak süslemesi.
InputDecoration notAlanSusu(
  BuildContext context, {
  required String etiket,
  String? ipucu,
  IconData? ikon,
  String? sonEk,
  String? sayac,
}) {
  OutlineInputBorder kenar(Color r, [double k = 1]) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: BorderSide(color: r, width: k),
  );
  return InputDecoration(
    labelText: etiket,
    hintText: ipucu,
    prefixIcon: ikon == null ? null : Icon(ikon, size: 20),
    suffixText: sonEk,
    counterText: sayac,
    filled: true,
    fillColor: context.kcAlan,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    border: kenar(context.kcBord),
    enabledBorder: kenar(context.kcBord.withValues(alpha: 0.7)),
    focusedBorder: kenar(AppColors.accent, 1.6),
    errorBorder: kenar(AppColors.error),
    focusedErrorBorder: kenar(AppColors.error, 1.6),
  );
}
