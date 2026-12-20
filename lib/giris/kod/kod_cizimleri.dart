import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../giris_tasarimi.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  Kod ekranının çizimleri: zarf, başlığın zarfa katlanması, kod kutuları
//  (kutu → hapçık → halka) ve doğrulama rozeti. Renkler ve oranlar referans
//  videodan piksel örneklenerek alındı.
// ─────────────────────────────────────────────────────────────────────────────

abstract final class KodRenkleri {
  // Zarf
  static const zarf = Color(0xFF4A4FE6);
  static const zarfKoyu = Color(0xFF4247DC);
  static const zarfKapak = Color(0xFF7A80FF);
  static const zarfKapakAlt = Color(0xFF5A60F0);

  // Hapçıklar: pembe-mor → çivit
  static const hapcik = [
    Color(0xFFC44EF0),
    Color(0xFFB352F1),
    Color(0xFF9C52F4),
    Color(0xFF834EF5),
    Color(0xFF7249F5),
    Color(0xFF6447F3),
  ];

  // Rozet (yukarıdan aşağı)
  static const rozetUst = Color(0xFFCB50EA);
  static const rozetAlt = Color(0xFF6947F5);

  /// Kontrol başında kutuların aldığı lavanta tonu.
  static const lavanta = Color(0xFFEEE8FD);
  static const lavantaKenar = Color(0xFFD9CCFA);

  /// "Bu kod doğru değil" — kırık bordo.
  static const hata = Color(0xFFB4365E);
  static const koyuHata = Color(0xFFF07A9B);
}

// ── Zarf ─────────────────────────────────────────────────────────────────────

/// Düz zarf: gövde, üst kapak ve alt kat çizgileri. [kapak] 1 iken kapak
/// kapalı (ucu ortada), 0 iken kapak üst kenara katlanmış (görünmez).
void zarfCiz(Canvas canvas, Rect r, {double kapak = 1, double opaklik = 1}) {
  if (opaklik <= 0 || r.isEmpty) return;
  final a = opaklik.clamp(0.0, 1.0);
  final kose = Radius.circular(r.height * 0.07);
  final govde = RRect.fromRectAndRadius(r, kose);
  final ucY = ui.lerpDouble(r.top, r.top + r.height * 0.56, kapak)!;
  final uc = Offset(r.center.dx, ucY);

  canvas.drawRRect(
    govde,
    Paint()
      ..shader = ui.Gradient.linear(r.topCenter, r.bottomCenter, [
        KodRenkleri.zarf.withValues(alpha: a),
        KodRenkleri.zarfKoyu.withValues(alpha: a),
      ]),
  );

  // Alt kat çizgileri (köşelerden ortaya).
  canvas.save();
  canvas.clipRRect(govde);
  final orta = Offset(r.center.dx, r.top + r.height * 0.52);
  canvas.drawPath(
    Path()
      ..moveTo(r.left, r.bottom)
      ..lineTo(orta.dx, orta.dy)
      ..lineTo(r.right, r.bottom),
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1, r.height * 0.022)
      ..color = Colors.white.withValues(alpha: 0.16 * a),
  );

  // Kapak: açık tonlu üçgen.
  if (ucY > r.top + 0.5) {
    final on = Path()
      ..moveTo(r.left, r.top)
      ..lineTo(uc.dx, uc.dy)
      ..lineTo(r.right, r.top)
      ..close();
    canvas.drawPath(
      on,
      Paint()
        ..shader = ui.Gradient.linear(r.topCenter, uc, [
          KodRenkleri.zarfKapak.withValues(alpha: a),
          KodRenkleri.zarfKapakAlt.withValues(alpha: a),
        ]),
    );
    // Kapağın altına ince gölge: kâğıt katı okunur.
    canvas.drawPath(
      Path()
        ..moveTo(r.left, r.top)
        ..lineTo(uc.dx, uc.dy)
        ..lineTo(r.right, r.top),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1, r.height * 0.03)
        ..color = const Color(0xFF2E2FA8).withValues(alpha: 0.22 * a),
    );
  }
  canvas.restore();
}

/// Zarfın içindeki işaretin kutusu (zarf ölçüsüne oranla).
Rect zarfIsaretAlani(Rect zarf, double isaretOrani) {
  final h = zarf.height * 0.30;
  final w = h * isaretOrani;
  return Rect.fromCenter(
    center: Offset(zarf.center.dx, zarf.top + zarf.height * 0.54),
    width: w,
    height: h,
  );
}

// ── Başlığın zarfa katlanması ────────────────────────────────────────────────

/// Katlanmada bir köşe noktasının kaynağı, hedefi ve zamanlaması.
class _KatNoktasi {
  const _KatNoktasi(this.kaynak, this.hedef, this.bas, this.son);
  final Offset kaynak;
  final Offset hedef;
  final double bas;
  final double son;

  Offset an(double u) {
    final t = GirisHareket.aralik(u, bas, son, GirisHareket.gecis);
    return Offset.lerp(kaynak, hedef, t)!;
  }
}

/// Giriş ekranının dalgalı başlığını büyük bir zarfa katlar. Videodaki gibi:
/// önce yan ortalar içe çekilir (kenarlarda beyaz üçgenler açılır), alt kenar
/// yükselir, köşeler en son toplanır; yanlarda açık tonlu kat panelleri
/// görünür, sonra desen düz zarfa döner ve kapak kapanır.
class KatlanmaBoyacisi extends CustomPainter {
  KatlanmaBoyacisi({
    required this.baslik,
    required this.pikselOrani,
    required this.kenar,
    required this.hedef,
    required this.u,
  });

  /// Başlığın görüntüsü (sayfanın altında kalan kısmı saydam).
  final ui.Image baslik;
  final double pikselOrani;

  /// Başlığın alt kenarı (soldan sağa, ekran koordinatı).
  final List<Offset> kenar;

  /// Katlanmanın bittiği büyük zarf.
  final Rect hedef;
  final double u;

  List<_KatNoktasi> _noktalar(Size size) {
    final w = size.width;
    final h = hedef;
    final altSol = kenar.first;
    final altSag = kenar.last;
    final n = kenar.length;
    return [
      // Üst kenar: köşeler, orta en son.
      _KatNoktasi(Offset.zero, h.topLeft, 0.10, 0.78),
      _KatNoktasi(Offset(w / 2, 0), h.topCenter, 0.22, 0.86),
      _KatNoktasi(Offset(w, 0), h.topRight, 0.10, 0.78),
      // Sağ yan ortası: erken ve hızlı içe çekilir.
      _KatNoktasi(Offset(w, altSag.dy * 0.48), h.centerRight, 0.0, 0.52),
      // Alt kenar (sağdan sola): ortası önce yükselir.
      for (var i = n - 1; i >= 0; i--)
        _KatNoktasi(
          kenar[i],
          Offset(h.left + h.width * i / (n - 1), h.bottom),
          0.04 + 0.10 * ((i / (n - 1)) - 0.5).abs() * 2,
          0.62 + 0.14 * ((i / (n - 1)) - 0.5).abs() * 2,
        ),
      // Sol yan ortası.
      _KatNoktasi(Offset(0, altSol.dy * 0.48), h.centerLeft, 0.0, 0.52),
    ];
  }

  @override
  void paint(Canvas canvas, Size size) {
    final noktalar = [for (final k in _noktalar(size)) k.an(u)];
    final sekil = Path()..addPolygon(noktalar, true);
    final sinir = sekil.getBounds();

    // Desen: başlık görüntüsü şeklin sınırına sıkışır.
    final desen = 1 - GirisHareket.aralik(u, 0.62, 0.95, Curves.easeIn);
    final zarfG = GirisHareket.aralik(u, 0.60, 0.96, Curves.easeOut);

    canvas.save();
    canvas.clipPath(sekil);
    if (desen > 0) {
      final kaynak = Rect.fromLTWH(
        0,
        0,
        baslik.width.toDouble(),
        baslik.height.toDouble(),
      );
      final tamSinir = Rect.fromLTWH(
        0,
        0,
        baslik.width / pikselOrani,
        baslik.height / pikselOrani,
      );
      // Görüntü başta tam yerinde; şekil küçüldükçe onunla daralır.
      final hedefSinir = Rect.lerp(
        tamSinir,
        sinir,
        GirisHareket.aralik(u, 0.0, 0.9, GirisHareket.gecis),
      )!;
      canvas.drawImageRect(
        baslik,
        kaynak,
        hedefSinir,
        Paint()
          ..filterQuality = FilterQuality.low
          ..color = Color.fromRGBO(0, 0, 0, desen),
      );
    }

    // Yan kat panelleri: sağda ışık alan, solda gölgede kalan kat.
    final panel = math.sin(math.pi * GirisHareket.aralik(u, 0.12, 0.80));
    if (panel > 0.001) {
      final fw = sinir.width * 0.24 * panel;
      final egim = sinir.height * 0.10 * panel;
      final sag = Path()
        ..moveTo(sinir.right - fw, sinir.top + egim)
        ..lineTo(sinir.right, sinir.top)
        ..lineTo(sinir.right, sinir.bottom)
        ..lineTo(sinir.right - fw * 0.82, sinir.bottom - egim)
        ..close();
      canvas.drawPath(
        sag,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(sinir.right - fw, 0),
            Offset(sinir.right, 0),
            [
              Colors.white.withValues(alpha: 0.30 * panel),
              Colors.white.withValues(alpha: 0.08 * panel),
            ],
          ),
      );
      final sol = Path()
        ..moveTo(sinir.left + fw * 0.82, sinir.top + egim)
        ..lineTo(sinir.left, sinir.top)
        ..lineTo(sinir.left, sinir.bottom)
        ..lineTo(sinir.left + fw, sinir.bottom - egim)
        ..close();
      canvas.drawPath(
        sol,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(sinir.left, 0),
            Offset(sinir.left + fw, 0),
            [
              const Color(0xFF060A3A).withValues(alpha: 0.30 * panel),
              const Color(0xFF060A3A).withValues(alpha: 0.04 * panel),
            ],
          ),
      );
    }
    canvas.restore();

    // Düz zarf deseni örter; kapak en son kapanır.
    if (zarfG > 0) {
      zarfCiz(
        canvas,
        sinir,
        kapak: GirisHareket.aralik(u, 0.72, 1.0, GirisHareket.gecis),
        opaklik: zarfG,
      );
    }
  }

  @override
  bool shouldRepaint(KatlanmaBoyacisi eski) =>
      eski.u != u || eski.baslik != baslik || eski.hedef != hedef;
}

// ── Kod kutuları ─────────────────────────────────────────────────────────────

/// Kutunun içinde kayan bir rakam.
class RakamCizimi {
  const RakamCizimi(this.rakam, this.y, this.opaklik);
  final String rakam;

  /// Kutu ortasına göre dikey kayma (kutu yüksekliği cinsinden değil, piksel).
  final double y;
  final double opaklik;
}

/// Bir kutunun (ya da hapçığın) o anki görünümü.
class KutuCizimi {
  const KutuCizimi({
    required this.merkez,
    required this.boyut,
    required this.yaricap,
    this.aci = 0,
    this.dolgu = 0,
    this.renk = KodRenkleri.zarf,
    this.tonlama = 0,
    required this.kenar,
    this.kenarKalinlik = 1.2,
    this.rakamlar = const [],
    this.rakamRengi,
    this.opaklik = 1,
  });

  final Offset merkez;
  final Size boyut;

  /// Köşe yarıçapı; hapçıkta eliptik (boyutun yarısı) olur.
  final Radius yaricap;
  final double aci;

  /// 0: beyaz zemin ve çerçeve, 1: renkli hapçık.
  final double dolgu;
  final Color renk;

  /// Kontrol başındaki lavanta tonu.
  final double tonlama;
  final Color kenar;
  final double kenarKalinlik;
  final List<RakamCizimi> rakamlar;
  final Color? rakamRengi;
  final double opaklik;
}

/// Odak çerçevesi ve imleç.
class OdakCizimi {
  const OdakCizimi({
    required this.alan,
    required this.yaricap,
    required this.renk,
    required this.opaklik,
    required this.imlec,
  });
  final Rect alan;
  final double yaricap;
  final Color renk;
  final double opaklik;

  /// İmlecin görünürlüğü (0..1).
  final double imlec;
}

/// Doğrulama rozeti: hapçıklar çiçek olur, çiçek tırtıklı rozete kaynar,
/// üstüne onay işareti çizilir.
class RozetCizimi {
  const RozetCizimi({
    required this.merkez,
    required this.yaricap,
    required this.rozet,
    required this.nokta,
    required this.onay,
    this.opaklik = 1,
  });
  final Offset merkez;
  final double yaricap;
  final double opaklik;

  /// Rozetin görünürlüğü ve "kaynama" ilerlemesi (0..1).
  final double rozet;

  /// Ortadaki beyaz noktanın büyüklüğü (0..1).
  final double nokta;

  /// Onay çizgisinin çizilen oranı (0..1).
  final double onay;
}

/// Tırtıklı rozet şekli: [dilim] yumuşak tepe.
Path rozetYolu(Offset m, double r, {int dilim = 8, double genlik = 0.045}) {
  const adim = 96;
  final yol = Path();
  for (var i = 0; i <= adim; i++) {
    final a = 2 * math.pi * i / adim - math.pi / 2;
    final rr = r * (1 + genlik * math.cos(dilim * a));
    final p = Offset(m.dx + rr * math.cos(a), m.dy + rr * math.sin(a));
    i == 0 ? yol.moveTo(p.dx, p.dy) : yol.lineTo(p.dx, p.dy);
  }
  return yol..close();
}

/// Rozetteki onay işareti (merkez ve yarıçapa göre).
Path onayYolu(Offset m, double r) => Path()
  ..moveTo(m.dx - r * 0.30, m.dy + r * 0.02)
  ..lineTo(m.dx - r * 0.08, m.dy + r * 0.23)
  ..lineTo(m.dx + r * 0.32, m.dy - r * 0.20);

class KodBoyacisi extends CustomPainter {
  KodBoyacisi({
    required this.kutular,
    required this.odak,
    required this.rozet,
    required this.zemin,
    required this.metinRengi,
    required this.surum,
    this.tonRengi = KodRenkleri.lavanta,
    this.tonKenari = KodRenkleri.lavantaKenar,
  });

  final List<KutuCizimi> kutular;
  final OdakCizimi? odak;
  final RozetCizimi? rozet;
  final Color zemin;
  final Color metinRengi;

  /// Kontrol başında kutuların aldığı ton (karanlık modda koyu lavanta).
  final Color tonRengi;
  final Color tonKenari;

  /// Her karede artan sayı: liste içerikleri değişince yeniden çizilsin.
  final int surum;

  static final _rakamlar = <String, TextPainter>{};

  /// Rakam yazıcısı; saydamlık 16 basamağa yuvarlanıp önbelleğe alınır.
  static TextPainter _rakam(
    String r,
    Color renk,
    double opaklik,
    double boyut,
  ) {
    final seviye = (opaklik.clamp(0.0, 1.0) * 16).round();
    final anahtar = '$r|${renk.toARGB32()}|$seviye|$boyut';
    if (_rakamlar.length > 600 && !_rakamlar.containsKey(anahtar)) {
      for (final p in _rakamlar.values) {
        p.dispose();
      }
      _rakamlar.clear();
    }
    return _rakamlar.putIfAbsent(anahtar, () {
      final p = TextPainter(
        text: TextSpan(
          text: r,
          style: GirisYazi.stil(
            boyut,
            kalinlik: 500,
            renk: renk.withValues(alpha: renk.a * seviye / 16),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      return p;
    });
  }

  @override
  void paint(Canvas canvas, Size size) {
    for (final k in kutular) {
      _kutuCiz(canvas, k);
    }
    final o = odak;
    if (o != null && o.opaklik > 0) _odakCiz(canvas, o);
    final r = rozet;
    if (r != null) _rozetCiz(canvas, r);
  }

  void _kutuCiz(Canvas canvas, KutuCizimi k) {
    if (k.opaklik <= 0) return;
    final a = k.opaklik.clamp(0.0, 1.0);
    canvas.save();
    canvas.translate(k.merkez.dx, k.merkez.dy);
    if (k.aci != 0) canvas.rotate(k.aci);
    final alan = Rect.fromCenter(
      center: Offset.zero,
      width: k.boyut.width,
      height: k.boyut.height,
    );
    final rr = RRect.fromRectAndRadius(alan, k.yaricap);

    // Zemin: beyaz → lavanta → hapçık rengi.
    final zeminRengi = Color.lerp(zemin, tonRengi, k.tonlama)!;
    final dolgu = Color.lerp(zeminRengi, k.renk, k.dolgu)!;
    if (k.dolgu > 0.02) {
      // Hapçıkta hafif bir ışık: üst sol biraz açık.
      final acik = Color.lerp(dolgu, Colors.white, 0.10 * k.dolgu)!;
      canvas.drawRRect(
        rr,
        Paint()
          ..shader = ui.Gradient.linear(alan.topLeft, alan.bottomRight, [
            acik.withValues(alpha: a),
            dolgu.withValues(alpha: a),
          ]),
      );
    } else {
      canvas.drawRRect(rr, Paint()..color = dolgu.withValues(alpha: a));
    }

    final kenarA = (1 - k.dolgu).clamp(0.0, 1.0) * a;
    if (kenarA > 0 && k.kenarKalinlik > 0) {
      final kenar = Color.lerp(k.kenar, tonKenari, k.tonlama)!;
      canvas.drawRRect(
        rr.deflate(k.kenarKalinlik / 2),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = k.kenarKalinlik
          ..color = kenar.withValues(alpha: kenar.a * kenarA),
      );
    }

    if (k.rakamlar.isNotEmpty) {
      canvas.clipRRect(rr);
      final boyut = (k.boyut.height * 0.43).clamp(10.0, 30.0).roundToDouble();
      // Renk sekiz basamağa yuvarlanır: yazıcı önbelleği şişmez.
      final renk = Color.lerp(
        k.rakamRengi ?? metinRengi,
        Colors.white,
        (k.dolgu * 8).round() / 8,
      )!;
      for (final r in k.rakamlar) {
        final op = r.opaklik * a;
        if (op <= 0.01) continue;
        final tp = _rakam(r.rakam, renk, op, boyut);
        tp.paint(canvas, Offset(-tp.width / 2, r.y - tp.height / 2));
      }
    }
    canvas.restore();
  }

  void _odakCiz(Canvas canvas, OdakCizimi o) {
    final rr = RRect.fromRectAndRadius(o.alan, Radius.circular(o.yaricap));
    canvas.drawRRect(
      rr.deflate(0.8),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = o.renk.withValues(alpha: o.opaklik),
    );
    if (o.imlec > 0) {
      final h = o.alan.height * 0.40;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: o.alan.center, width: 2, height: h),
          const Radius.circular(1),
        ),
        Paint()..color = o.renk.withValues(alpha: o.opaklik * o.imlec),
      );
    }
  }

  void _rozetCiz(Canvas canvas, RozetCizimi r) {
    if (r.rozet <= 0 || r.opaklik <= 0) return;
    final a = r.opaklik.clamp(0.0, 1.0);
    final m = r.merkez;
    // Kaynarken hafif taşar, sonra oturur.
    final kabarma = 1 + 0.07 * math.sin(math.pi * r.rozet.clamp(0.0, 1.0));
    final yr = r.yaricap * (0.82 + 0.18 * r.rozet) * kabarma;
    final sekil = rozetYolu(m, yr);
    canvas.drawPath(
      sekil,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(m.dx, m.dy - yr),
          Offset(m.dx, m.dy + yr),
          [
            KodRenkleri.rozetUst.withValues(alpha: r.rozet.clamp(0.0, 1.0) * a),
            KodRenkleri.rozetAlt.withValues(alpha: r.rozet.clamp(0.0, 1.0) * a),
          ],
        ),
    );
    final cizgi = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = yr * 0.15
      ..color = Colors.white.withValues(alpha: a);
    final olcu = onayYolu(m, yr).computeMetrics().first;
    if (r.onay > 0) {
      // Çizgi, noktanın durduğu uçtan uzar.
      canvas.drawPath(
        olcu.extractPath(0, olcu.length * r.onay.clamp(0.0, 1.0)),
        cizgi,
      );
    } else if (r.nokta > 0) {
      canvas.drawCircle(
        olcu.getTangentForOffset(0)!.position,
        yr * 0.075 * r.nokta,
        Paint()..color = Colors.white.withValues(alpha: a),
      );
    }
  }

  @override
  bool shouldRepaint(KodBoyacisi eski) => eski.surum != surum;
}
