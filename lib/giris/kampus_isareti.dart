import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'giris_tasarimi.dart';

/// Erzurum Kampüs "EK" işaretinin bir parçası. Köşeler, uygulama ikonundan
/// (assets/icon/app_icon.png) ölçülüp yüksekliğe bölünerek alındı.
@immutable
class _Parca {
  const _Parca(this.koseler, this.ton, this.gelis, this.gecikme);

  final List<Offset> koseler;
  final _Ton ton;

  /// Parçanın uçarak geldiği yön (işaret yüksekliği cinsinden).
  final Offset gelis;

  /// Birleşme zaman çizelgesindeki başlangıcı (0..1).
  final double gecikme;

  Offset get merkez {
    var t = Offset.zero;
    for (final k in koseler) {
      t += k;
    }
    return t / koseler.length.toDouble();
  }
}

enum _Ton { acik, orta, ortaAcik, koyu }

/// İşaretin renk düzeni.
@immutable
class KampusIsaretiRenkleri {
  const KampusIsaretiRenkleri({
    required this.acik,
    required this.orta,
    required this.ortaAcik,
    required this.koyu,
  });

  final Color acik;
  final Color orta;
  final Color ortaAcik;

  /// Koyu parçalar soldan sağa geçişlidir.
  final List<Color> koyu;

  /// Uygulama ikonundaki özgün mavi tonlar (açık zemin için).
  static const ozgun = KampusIsaretiRenkleri(
    acik: Color(0xFF46C2FA),
    orta: Color(0xFF0EADF2),
    ortaAcik: Color(0xFF26B4F4),
    koyu: [Color(0xFF0471BF), Color(0xFF0C85D8)],
  );

  /// Koyu/mavi zemin için: beyaz, buz mavisi ve lila-pembe geçiş.
  static const koyuZemin = KampusIsaretiRenkleri(
    acik: Color(0xFFFFFFFF),
    orta: Color(0xFFA9DCFF),
    ortaAcik: Color(0xFFCBE8FF),
    koyu: [Color(0xFFB4A2FF), Color(0xFFE79CF5)],
  );
}

/// "EK" işareti. [birlesme] 0 iken parçalar dağınık ve görünmez, 1 iken
/// işaret tamamdır. Genişlik = yükseklik × [oran].
class KampusIsareti extends StatelessWidget {
  const KampusIsareti({
    super.key,
    required this.yukseklik,
    this.birlesme = 1,
    this.renkler = KampusIsaretiRenkleri.koyuZemin,
  });

  static const double oran = 885 / 596;

  final double yukseklik;
  final double birlesme;
  final KampusIsaretiRenkleri renkler;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: yukseklik * oran,
      height: yukseklik,
      child: CustomPaint(
        painter: _IsaretBoyacisi(birlesme: birlesme, renkler: renkler),
      ),
    );
  }
}

class _IsaretBoyacisi extends CustomPainter {
  _IsaretBoyacisi({required this.birlesme, required this.renkler});

  final double birlesme;
  final KampusIsaretiRenkleri renkler;

  static const _parcaSuresi = 0.64;

  static const _parcalar = [
    // E üst çubuk
    _Parca(
      [
        Offset(0.3574, 0),
        Offset(0.9497, 0),
        Offset(0.7064, 0.2366),
        Offset(0.1225, 0.2366),
      ],
      _Ton.acik,
      Offset(-0.45, -0.75),
      0.0,
    ),
    // K kolu
    _Parca(
      [
        Offset(1.1661, 0),
        Offset(1.4849, 0),
        Offset(0.7718, 0.6980),
        Offset(0.6225, 0.5369),
      ],
      _Ton.acik,
      Offset(0.75, -0.7),
      0.05,
    ),
    // E orta çubuk
    _Parca(
      [
        Offset(0.2131, 0.3876),
        Offset(0.6275, 0.3876),
        Offset(0.4010, 0.6057),
        Offset(0, 0.6057),
      ],
      _Ton.acik,
      Offset(-0.95, -0.1),
      0.12,
    ),
    // K bacağı (üst)
    _Parca(
      [
        Offset(0.9362, 0.5336),
        Offset(1.0856, 0.6930),
        Offset(0.9211, 0.8574),
        Offset(0.7718, 0.6980),
      ],
      _Ton.ortaAcik,
      Offset(0.95, 0.15),
      0.17,
    ),
    // E alt eğik
    _Parca(
      [
        Offset(0, 0.6057),
        Offset(0.2483, 0.6057),
        Offset(0.6107, 1),
        Offset(0.3456, 1),
      ],
      _Ton.orta,
      Offset(-0.7, 0.7),
      0.24,
    ),
    // K bacağı (alt)
    _Parca(
      [
        Offset(1.0856, 0.6930),
        Offset(1.3708, 1),
        Offset(1.0537, 1),
        Offset(0.9211, 0.8574),
      ],
      _Ton.koyu,
      Offset(0.6, 0.8),
      0.29,
    ),
    // E alt çubuk
    _Parca(
      [
        Offset(0.4010, 0.7718),
        Offset(0.6829, 0.7718),
        Offset(0.8893, 1),
        Offset(0.6124, 1),
      ],
      _Ton.koyu,
      Offset(-0.1, 0.95),
      0.36,
    ),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final h = size.height;
    if (h <= 0 || birlesme <= 0) return;
    for (final p in _parcalar) {
      final ham = ((birlesme - p.gecikme) / _parcaSuresi).clamp(0.0, 1.0);
      if (ham <= 0) continue;
      final t = GirisHareket.girisEgrisi.transform(ham);
      final opaklik = (ham / 0.5).clamp(0.0, 1.0);
      final kayma = p.gelis * (0.9 * (1 - t));
      final olcek = ui.lerpDouble(0.82, 1, t)!;
      final merkez = p.merkez;

      final yol = Path();
      for (var i = 0; i < p.koseler.length; i++) {
        final k = merkez + (p.koseler[i] - merkez) * olcek + kayma;
        final nokta = Offset(k.dx * h, k.dy * h);
        if (i == 0) {
          yol.moveTo(nokta.dx, nokta.dy);
        } else {
          yol.lineTo(nokta.dx, nokta.dy);
        }
      }
      yol.close();

      final boya = Paint()..isAntiAlias = true;
      switch (p.ton) {
        case _Ton.acik:
          boya.color = renkler.acik.withValues(alpha: opaklik);
        case _Ton.orta:
          boya.color = renkler.orta.withValues(alpha: opaklik);
        case _Ton.ortaAcik:
          boya.color = renkler.ortaAcik.withValues(alpha: opaklik);
        case _Ton.koyu:
          boya.shader = ui.Gradient.linear(
            Offset(0.4 * h, 0.77 * h),
            Offset(1.37 * h, h),
            [for (final c in renkler.koyu) c.withValues(alpha: opaklik)],
          );
      }
      canvas.drawPath(yol, boya);
    }
  }

  @override
  bool shouldRepaint(_IsaretBoyacisi eski) =>
      eski.birlesme != birlesme || eski.renkler != renkler;
}

/// İşaret + "Erzurum Kampüs" yazısı. Açılışta harfler sırayla, her biri kısa
/// bir solmayla belirir; imleç yazının ucunda kesintisiz kayar. Yazı her
/// zaman tam genişlikte yerleşir (görünmeyen harfler saydamdır), böylece
/// harf eklendikçe logo zıplamaz; ortalamayı çağıran yumuşakça yapar.
class KampusLogosu extends StatelessWidget {
  const KampusLogosu({
    super.key,
    this.birlesme = 1,
    this.yazi = 1,
    this.imlec = 0,
    this.isaretYuksekligi = 40,
    this.onIsitma = false,
    this.yaziOpakligi = 1,
  });

  static const ad = 'Erzurum Kampüs';

  /// Bir harfin solarak belirmesi kaç harflik ilerleme sürer.
  static const _solma = 1.8;

  /// İşaretin toplanma ilerlemesi.
  final double birlesme;

  /// Yazının ilerlemesi (0..1).
  final double yazi;

  /// İmlecin görünürlüğü (0..1).
  final double imlec;
  final double isaretYuksekligi;

  /// Açılışta yazı, harfler belirmeden de neredeyse saydam çizilir: GPU
  /// harfleri önceden hazırlar, ilk harf belirdiğinde kare takılmaz.
  final bool onIsitma;

  /// Yalnızca yazının (ve imlecin) saydamlığı; işaret etkilenmez. Kod
  /// ekranına geçerken yazı söner, işaret zarfa taşınır.
  final double yaziOpakligi;

  /// Isınmadaki harf saydamlığı (çizilir ama görünmez).
  static const _isinma = 1 / 255;

  static TextStyle _stil(double h) =>
      GirisYazi.markaAdi(Colors.white).copyWith(fontSize: h * 0.75);

  static double _bosluk(double h) => h * 0.32;

  /// Logonun genişliği: [yazili] false ise yalnızca işaret, true ise işaret
  /// + tam yazı (çizimle birebir aynı ölçüler).
  static double genislik({
    required double isaretYuksekligi,
    bool yazili = true,
  }) {
    final g = isaretYuksekligi * KampusIsareti.oran;
    if (!yazili) return g;
    return g + _bosluk(isaretYuksekligi) + _olcu(isaretYuksekligi).genislik;
  }

  static final _olculer = <double, _YaziOlcusu>{};
  static _YaziOlcusu _olcu(double h) =>
      _olculer.putIfAbsent(h, () => _YaziOlcusu.olc(_stil(h)));

  @override
  Widget build(BuildContext context) {
    final h = isaretYuksekligi;
    final stil = _stil(h);
    final olcu = _olcu(h);
    final n = ad.length;
    // Belirme cephesi: harf i, cephe i'ye gelince solmaya başlar.
    final cephe = yazi.clamp(0.0, 1.0) * (n + _solma);
    final yaziVar = yazi > 0 || imlec > 0 || onIsitma;
    final enAzOpaklik = onIsitma ? _isinma : 0.0;
    final imlecX = olcu.imlecX(math.min(cephe, n.toDouble()));
    final imlecG = math.max(2.0, h * 0.05);

    return Semantics(
      label: ad,
      container: true,
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            KampusIsareti(yukseklik: h, birlesme: birlesme),
            if (yaziVar) ...[
              SizedBox(width: _bosluk(h)),
              SizedBox(
                width: olcu.genislik,
                child: Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.centerLeft,
                  children: [
                    // Logo bir bütün: yazı boyutu erişilebilirlik ayarıyla
                    // büyümez, böylece işaretle oranı bozulmaz.
                    Text.rich(
                      TextSpan(
                        style: stil,
                        children: [
                          for (var i = 0; i < n; i++)
                            TextSpan(
                              text: ad[i],
                              style: TextStyle(
                                color: Colors.white.withValues(
                                  alpha:
                                      ((cephe - i) / _solma).clamp(
                                        enAzOpaklik,
                                        1.0,
                                      ) *
                                      yaziOpakligi.clamp(0.0, 1.0),
                                ),
                              ),
                            ),
                        ],
                      ),
                      maxLines: 1,
                      softWrap: false,
                      textScaler: TextScaler.noScaling,
                    ),
                    if (imlec > 0)
                      Positioned(
                        left: imlecX + h * 0.06,
                        child: Opacity(
                          opacity:
                              imlec.clamp(0.0, 1.0) *
                              yaziOpakligi.clamp(0.0, 1.0),
                          child: Container(
                            width: imlecG,
                            height: h * 0.72,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Marka yazısının ölçüleri: toplam genişlik ve her harf sınırındaki imleç
/// konumu (bir kez ölçülür).
class _YaziOlcusu {
  const _YaziOlcusu(this.genislik, this._sinirlar);

  final double genislik;
  final List<double> _sinirlar;

  /// [k] harf sonrasındaki imleç konumu; ara değerler doğrusal kayar.
  double imlecX(double k) {
    final i = k.floor().clamp(0, _sinirlar.length - 2);
    final f = (k - i).clamp(0.0, 1.0);
    return _sinirlar[i] + (_sinirlar[i + 1] - _sinirlar[i]) * f;
  }

  static _YaziOlcusu olc(TextStyle stil) {
    const ad = KampusLogosu.ad;
    final tp = TextPainter(
      text: TextSpan(text: ad, style: stil),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
      maxLines: 1,
    )..layout();
    final sinirlar = [
      for (var i = 0; i <= ad.length; i++)
        tp.getOffsetForCaret(TextPosition(offset: i), Rect.zero).dx,
    ];
    final olcu = _YaziOlcusu(tp.width, sinirlar);
    tp.dispose();
    return olcu;
  }
}
