import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../giris_tasarimi.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  Dalga geometrisi
//
//  Başlık bölgesi bir referans çerçevede tanımlanır: 306 × 284 birim (videodaki
//  telefonun genişliği × giriş ekranındaki beyaz sayfanın ortalama üst kenarı).
//  Ekranda çizerken yatayda genişliğe, dikeyde başlık yüksekliğine ölçeklenir.
//
//  Her sahnede 6 sınır eğrisi ve aralarında 5 bant vardır. b0 en dıştaki
//  (giriş ekranında en üstteki), b5 en içteki sınırdır; b5'in iç tarafı sahnenin
//  zeminidir. Geçişlerde pozlar döndürülüp ölçeklenerek taşınır (bkz.
//  [DalgaPozlari.acilis], [DalgaPozlari.kayitGecisi]).
// ─────────────────────────────────────────────────────────────────────────────

const double kRefGenislik = 306;
const double kRefYukseklik = 284;
const int kEgriNoktasi = 8;
const int kSinirSayisi = 6;

/// Bir dalga sahnesinin anlık şekli: [kSinirSayisi] eğri × [kEgriNoktasi] nokta.
@immutable
class DalgaPozu {
  const DalgaPozu(this.sinirlar);

  final List<List<Offset>> sinirlar;
}

abstract final class DalgaPozlari {
  /// Giriş ekranı: başlığın üstünde yatay katmanlı dalgalar.
  static const giris = DalgaPozu([
    [
      Offset(-40, 99),
      Offset(5, 112),
      Offset(40, 122),
      Offset(80, 108),
      Offset(140, 65),
      Offset(200, 14),
      Offset(260, -4),
      Offset(340, -14),
    ],
    [
      Offset(-40, 104),
      Offset(5, 120),
      Offset(40, 132),
      Offset(80, 126),
      Offset(140, 92),
      Offset(200, 50),
      Offset(260, 20),
      Offset(340, 10),
    ],
    [
      Offset(-40, 108),
      Offset(5, 128),
      Offset(40, 145),
      Offset(80, 146),
      Offset(140, 122),
      Offset(200, 87),
      Offset(260, 61),
      Offset(340, 50),
    ],
    [
      Offset(-40, 118),
      Offset(5, 146),
      Offset(40, 168),
      Offset(80, 164),
      Offset(140, 150),
      Offset(200, 124),
      Offset(260, 101),
      Offset(340, 90),
    ],
    [
      Offset(-40, 121),
      Offset(5, 149),
      Offset(40, 171),
      Offset(80, 182),
      Offset(140, 175),
      Offset(200, 158),
      Offset(260, 140),
      Offset(340, 130),
    ],
    [
      Offset(-40, 130),
      Offset(5, 162),
      Offset(40, 187),
      Offset(80, 200),
      Offset(140, 200),
      Offset(200, 190),
      Offset(260, 182),
      Offset(340, 187),
    ],
  ]);

  /// Kayıt ekranı: sağ üst köşeden akıp sağ kenardan inen şeritler.
  static const kayit = DalgaPozu([
    [
      Offset(265, -40),
      Offset(292, -14),
      Offset(306, 8),
      Offset(318, 30),
      Offset(335, 60),
      Offset(355, 95),
      Offset(375, 130),
      Offset(395, 170),
    ],
    [
      Offset(240, -40),
      Offset(268, -8),
      Offset(281, 12),
      Offset(293, 35),
      Offset(305, 59),
      Offset(320, 90),
      Offset(340, 130),
      Offset(360, 170),
    ],
    [
      Offset(165, -25),
      Offset(213, 12),
      Offset(244, 35),
      Offset(272, 70),
      Offset(294, 110),
      Offset(306, 140),
      Offset(325, 190),
      Offset(345, 250),
    ],
    [
      Offset(85, -20),
      Offset(150, 18),
      Offset(198, 35),
      Offset(226, 50),
      Offset(262, 90),
      Offset(290, 150),
      Offset(302, 182),
      Offset(318, 240),
    ],
    [
      Offset(62, -20),
      Offset(90, 20),
      Offset(150, 46),
      Offset(200, 62),
      Offset(240, 96),
      Offset(270, 144),
      Offset(302, 230),
      Offset(325, 300),
    ],
    [
      Offset(45, -20),
      Offset(76, 35),
      Offset(125, 70),
      Offset(193, 90),
      Offset(241, 130),
      Offset(273, 190),
      Offset(294, 250),
      Offset(315, 320),
    ],
  ]);

  // ── Açılış süpürmesi ───────────────────────────────────────────────────
  //
  // Videoda açılış iki evrelidir:
  //  1) Düz, geniş şeritler ~60° eğimle sol alttan girip ekranı sağ üste doğru
  //     süpürür: önde lacivert zemin, ardından mavi bantlar.
  //  2) Şerit demeti saat yönünün tersine dönüp küçülerek dalga şekline
  //     bürünür ve başlığın üstüne oturur.
  // Giriş pozu (önce düzleştirilmiş hali) bir benzerlik dönüşümüyle (döndür,
  // ölçekle, taşı) ekrana konur; dönüşüm anahtar karelerle kimliğe iner.
  // Kare değerleri videodan ölçüldü (390×844 ekranda, referans birim).
  //
  // Akıcılık: kareler [_Kanal] ile yumuşatılır (kare geçişlerinde ivme
  // sıçramaz) ve hareket [_Yol] ile yola göre yeniden zamanlanır. Ekrandaki
  // hız böylece yalnızca çağıranın verdiği eğriye bağlıdır
  // ([GirisHareket.dalgaAcilisi]): arada duraksayıp hızlanmaz, sonda sıfır
  // hızla oturur.

  static const _pivot = Offset(153, 150);

  /// Düzleştirilmiş pozda sınırların yüksekliği (yerel birim).
  static const List<double> _duzSiralar = [60, 95, 125, 160, 185, 210];
  static const _duzKavis = 0.0006;

  static const List<(double, double)> _aciKareleri = [
    (0, 38),
    (0.12, 58),
    (0.33, 62),
    (0.43, 33),
    (0.53, 5),
    (0.72, -2),
    (1, 0),
  ];
  static const List<(double, double)> _olcekKareleri = [
    (0, 3),
    (0.33, 3),
    (0.53, 2),
    (0.76, 1.3),
    (1, 1),
  ];
  static const List<(double, double)> _xKareleri = [
    (0, -420),
    (0.12, -160),
    (0.3, 120),
    (0.5, 150),
    (1, 153),
  ];
  static const List<(double, double)> _yKareleri = [
    (0, 960),
    (0.12, 750),
    (0.3, 470),
    (0.5, 330),
    (0.75, 210),
    (1, 150),
  ];

  /// Öndeki lacivert şeridin genişliği (ekran referans birimi).
  static const List<(double, double)> _onculukKareleri = [
    (0, 130),
    (0.3, 140),
    (0.42, 700),
    (1, 900),
  ];

  /// b5 (ve yarısı kadar b4) içeri itilir: başlığın lacivert zemini, bantlar
  /// yerine oturana kadar görünmez (videoda en son belirir).
  static const List<(double, double)> _icKareleri = [
    (0, 420),
    (0.7, 360),
    (0.93, 30),
    (1, 0),
  ];

  /// Düz şeritten dalga şekline geçiş.
  static const List<(double, double)> _duzdenKareleri = [
    (0, 0),
    (0.33, 0),
    (0.53, 0.8),
    (0.8, 1),
    (1, 1),
  ];

  /// Kareler bu ekran boyunda ölçüldü (390×844'te ekranın dibi).
  static const _olculenAlt = 676.0;

  /// Bu ilerlemeden sonra kırpma gerekmez: lacivert ekranı kaplamıştır.
  static const _kirpmaBitisi = 0.44;

  /// Yumuşatma genişliği (anahtar kare zamanı cinsinden, ~45 ms).
  static const _acilisYumusatma = 0.04;
  static final _aci = _Kanal(_aciKareleri, _acilisYumusatma);
  static final _olcek = _Kanal(_olcekKareleri, _acilisYumusatma);
  static final _x = _Kanal(_xKareleri, _acilisYumusatma);
  static final _y = _Kanal(_yKareleri, _acilisYumusatma);
  static final _onculuk = _Kanal(_onculukKareleri, _acilisYumusatma);
  static final _ic = _Kanal(_icKareleri, _acilisYumusatma);
  static final _duzden = _Kanal(_duzdenKareleri, _acilisYumusatma);
  static final _acilisYolu = _Yol(
    (u) => _acilisAni(u, _olculenAlt, kirpmali: false).$1.sinirlar,
  );

  /// Yol ilerlemesine karşılık gelen anahtar kare zamanı (videodaki zaman
  /// oranı). Zaman eğrilerini videoya oturtmak ve test için.
  @visibleForTesting
  static double acilisZamani(double yol) => _acilisYolu.zaman(yol);

  @visibleForTesting
  static double kayitZamani(double yol) => _kayitYolu.zaman(yol);

  /// Tabloları önceden kurar; ilk dalga karesi beklemesin.
  static void hazirla() {
    acilis(0.5);
    kayitGecisi(0.5);
  }

  /// Açılışta giriş sahnesinin pozu ve kırpma eğrisi (gerekmiyorsa null).
  /// [ilerleme]: yol üzerindeki ilerleme (0..1); zaman eğrisini çağıran verir
  /// ([GirisHareket.dalgaAcilisi]). [alt]: ekranın dibi (referans birim).
  static (DalgaPozu, List<Offset>?) acilis(
    double ilerleme, {
    double alt = _olculenAlt,
  }) {
    final s = ilerleme.clamp(0.0, 1.0);
    if (s >= 1) return (giris, null);
    return _acilisAni(_acilisYolu.zaman(s), alt);
  }

  /// Anahtar kare zamanı [u] anındaki açılış pozu.
  static (DalgaPozu, List<Offset>?) _acilisAni(
    double u,
    double alt, {
    bool kirpmali = true,
  }) {
    final aci = _aci(u) * math.pi / 180;
    final olcek = _olcek(u);
    // Uzun ya da kısa ekranda şeritler yine ekranın dibinden girsin.
    final uzama =
        (alt - _olculenAlt) *
        (1 - GirisHareket.aralik(u, 0.3, 0.6, Curves.easeInOut));
    final merkez = Offset(_x(u), _y(u) + uzama);
    final donustur = _benzerlik(
      pivot: _pivot,
      merkez: merkez,
      aci: aci,
      olcek: olcek,
    );

    final duzden = _duzden(u);
    final ic = _ic(u);
    double yerelY(int k, Offset p) {
      final fark = p.dx - _pivot.dx;
      final duz = _duzSiralar[k] + _duzKavis * fark * fark;
      return ui.lerpDouble(duz, p.dy, duzden)!;
    }

    final poz = DalgaPozu([
      for (var k = 0; k < kSinirSayisi; k++)
        [
          for (final p in giris.sinirlar[k])
            donustur(
              Offset(
                p.dx,
                yerelY(k, p) + (k == 5 ? ic : (k == 4 ? ic * 0.45 : 0)),
              ),
            ),
        ],
    ]);
    if (!kirpmali || u >= _kirpmaBitisi) return (poz, null);
    final onculuk = _onculuk(u) / olcek;
    return (
      poz,
      [
        for (final p in giris.sinirlar[0])
          donustur(Offset(p.dx, yerelY(0, p) - onculuk)),
      ],
    );
  }

  // ── Giriş → kayıt geçişi ───────────────────────────────────────────────
  //
  // Videoda kayıt sahnesinin bantları sol alttan bir dalga tepesi gibi
  // yuvarlanarak gelir (önde açık mavi, ardından lila ve pembe), başlığın
  // üstünden çapraz geçer, sonra dönüp sağ üst köşede şerit olarak oturur.
  // Kayıt pozu yine bir benzerlik dönüşümüyle taşınır; kırpma b2'yi izler,
  // böylece koyu dış bantlar (s0, s1) dalga tepesinde görünmez.

  static const _kayitPivot = Offset(200, 100);
  static const List<(double, double)> _kayitAci = [
    (0, -14),
    (0.17, -12),
    (0.3, -2),
    (0.42, 5),
    (0.7, 2),
    (1, 0),
  ];
  static const List<(double, double)> _kayitOlcek = [
    (0, 1.45),
    (0.3, 1.5),
    (0.55, 1.38),
    (0.8, 1.08),
    (1, 1),
  ];
  static const List<(double, double)> _kayitX = [
    (0, -20),
    (0.12, 150),
    (0.28, 200),
    (0.5, 215),
    (0.75, 210),
    (1, 200),
  ];
  static const List<(double, double)> _kayitY = [
    (0, 470),
    (0.12, 270),
    (0.28, 160),
    (0.5, 130),
    (0.75, 105),
    (1, 100),
  ];
  static const List<(double, double)> _kayitOnculuk = [
    (0, 0),
    (0.25, 0),
    (0.4, 250),
    (0.55, 800),
  ];
  static const _kayitKirpmaBitisi = 0.55;

  static const _kayitYumusatma = 0.03;
  static final _kAci = _Kanal(_kayitAci, _kayitYumusatma);
  static final _kOlcek = _Kanal(_kayitOlcek, _kayitYumusatma);
  static final _kX = _Kanal(_kayitX, _kayitYumusatma);
  static final _kY = _Kanal(_kayitY, _kayitYumusatma);
  static final _kOnculuk = _Kanal(_kayitOnculuk, _kayitYumusatma);
  static final _kayitYolu = _Yol((u) {
    final d = _kayitDonusumu(u);
    return [
      for (final egri in kayit.sinirlar) [for (final p in egri) d(p)],
    ];
  });

  static Offset Function(Offset) _kayitDonusumu(double u) => _benzerlik(
    pivot: _kayitPivot,
    merkez: Offset(_kX(u), _kY(u)),
    aci: _kAci(u) * math.pi / 180,
    olcek: _kOlcek(u),
  );

  /// Kayıt sahnesinin geçişteki pozu ve kırpma eğrisi. [ilerleme] yol
  /// üzerindeki ilerlemedir: 0'da sahne görünmez, 1'de yerindedir; geri
  /// dönüşte aynı yol tersinden izlenir. Zaman eğrisini çağıran verir
  /// ([GirisHareket.kayitGelisi], [GirisHareket.kayitDonusu]).
  static (DalgaPozu, List<Offset>?) kayitGecisi(double ilerleme) {
    final s = ilerleme.clamp(0.0, 1.0);
    if (s >= 1) return (kayit, null);
    final u = _kayitYolu.zaman(s);
    final olcek = _kOlcek(u);
    final donustur = _kayitDonusumu(u);
    final poz = DalgaPozu([
      for (final egri in kayit.sinirlar) [for (final p in egri) donustur(p)],
    ]);
    if (u >= _kayitKirpmaBitisi) return (poz, null);
    // Öncü, b2'den yerel sağ üst yöne (bantların dış yanı) kayar.
    final kayma = _kOnculuk(u) / olcek * 0.7;
    return (
      poz,
      [for (final p in kayit.sinirlar[2]) donustur(p + Offset(kayma, -kayma))],
    );
  }

  /// [pivot] noktası etrafında ölçekleyip döndüren ve [merkez]e taşıyan
  /// dönüşüm.
  static Offset Function(Offset) _benzerlik({
    required Offset pivot,
    required Offset merkez,
    required double aci,
    required double olcek,
  }) {
    final c = math.cos(aci) * olcek;
    final s = math.sin(aci) * olcek;
    return (p) {
      final dx = p.dx - pivot.dx;
      final dy = p.dy - pivot.dy;
      return Offset(merkez.dx + dx * c - dy * s, merkez.dy + dx * s + dy * c);
    };
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  Akıcılık: yumuşatılmış kanallar ve yol tablosu
// ─────────────────────────────────────────────────────────────────────────────

const int _tabloAdimi = 256;

/// Anahtar karelerden örneklenip Gauss çekirdeğiyle yumuşatılmış bir hareket
/// kanalı (açı, ölçek, konum...). Monoton Hermite kare geçişlerinde ivmeyi
/// sıçratır; gözde bu bir "tık" olarak görünür. Yumuşatma ivmeyi sürekli
/// kılar. Uçlarda tek yansıtma kullanılır: ilk ve son değer aynen korunur.
class _Kanal {
  _Kanal(List<(double, double)> kareler, double sigma)
    : _d = _tablo(kareler, sigma);

  final Float64List _d;

  double call(double u) {
    final x = u.clamp(0.0, 1.0) * _tabloAdimi;
    final i = math.min(x.floor(), _tabloAdimi - 1);
    return _d[i] + (_d[i + 1] - _d[i]) * (x - i);
  }

  static Float64List _tablo(List<(double, double)> kareler, double sigma) {
    const n = _tabloAdimi;
    final ham = Float64List(n + 1);
    for (var i = 0; i <= n; i++) {
      ham[i] = GirisHareket.anahtar(kareler, i / n);
    }
    if (sigma <= 0) return ham;
    double deger(int j) {
      if (j < 0) return 2 * ham[0] - ham[-j];
      if (j > n) return 2 * ham[n] - ham[2 * n - j];
      return ham[j];
    }

    final s = sigma * n;
    final r = (3 * s).ceil();
    final agirlik = [
      for (var k = -r; k <= r; k++) math.exp(-0.5 * k * k / (s * s)),
    ];
    final toplam = agirlik.fold<double>(0, (a, b) => a + b);
    final sonuc = Float64List(n + 1);
    for (var i = 0; i <= n; i++) {
      var t = 0.0;
      for (var k = -r; k <= r; k++) {
        t += agirlik[k + r] * deger(i + k);
      }
      sonuc[i] = t / toplam;
    }
    return sonuc;
  }
}

/// Bir hareketin yol tablosu: pozdaki tüm sınır noktalarının kat ettiği
/// yolun birikimli uzunluğu (0..1), anahtar kare zamanına göre çizelgelenir.
/// Tersi alınınca hareket yola göre zamanlanır; ekrandaki ortalama hız
/// yalnızca verilen zaman eğrisine bağlı olur (kareler arasında yavaşlayıp
/// hızlanmaz, sonda sıfıra iner).
class _Yol {
  _Yol(List<List<Offset>> Function(double u) poz) : _l = _tablo(poz);

  final Float64List _l;

  /// Yol ilerlemesi [s] (0..1) için anahtar kare zamanı (0..1).
  double zaman(double s) {
    if (s <= 0) return 0;
    if (s >= 1) return 1;
    var alt = 0;
    var ust = _tabloAdimi;
    while (ust - alt > 1) {
      final orta = (alt + ust) >> 1;
      if (_l[orta] <= s) {
        alt = orta;
      } else {
        ust = orta;
      }
    }
    final aralik = _l[ust] - _l[alt];
    final f = aralik <= 0 ? 0.0 : (s - _l[alt]) / aralik;
    return (alt + f) / _tabloAdimi;
  }

  static Float64List _tablo(List<List<Offset>> Function(double) poz) {
    const n = _tabloAdimi;
    final l = Float64List(n + 1);
    var onceki = poz(0);
    for (var i = 1; i <= n; i++) {
      final simdiki = poz(i / n);
      var yol = 0.0;
      for (var k = 0; k < simdiki.length; k++) {
        for (var j = 0; j < simdiki[k].length; j++) {
          yol += (simdiki[k][j] - onceki[k][j]).distance;
        }
      }
      l[i] = l[i - 1] + yol;
      onceki = simdiki;
    }
    final toplam = l[n];
    if (toplam > 0) {
      for (var i = 0; i <= n; i++) {
        l[i] /= toplam;
      }
    }
    return l;
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  Eğri → Path
// ─────────────────────────────────────────────────────────────────────────────

const double _uzatma = 2400;

/// Noktalardan geçen Catmull-Rom eğrisinin kübik Bézier parçaları.
List<(Offset, Offset, Offset)> _parcalar(List<Offset> p) {
  final n = p.length;
  Offset at(int i) {
    if (i < 0) return p[0] * 2 - p[1];
    if (i >= n) return p[n - 1] * 2 - p[n - 2];
    return p[i];
  }

  return [
    for (var i = 0; i < n - 1; i++)
      (
        at(i) + (at(i + 1) - at(i - 1)) / 6,
        at(i + 1) - (at(i + 2) - at(i)) / 6,
        at(i + 1),
      ),
  ];
}

Offset _yon(Offset a, Offset b) {
  final d = b - a;
  final u = d.distance;
  return u < 1e-6 ? const Offset(1, 0) : d / u;
}

/// Eğrinin iç tarafını (sol alt) kaplayan kapalı yol. Uçlar teğet boyunca
/// ekran dışına uzatılır, böylece yol hiçbir pozda ekranda kesilmez.
Path icBolgeYolu(List<Offset> egri) {
  final bas = egri.first - _yon(egri.first, egri[1]) * _uzatma;
  final son = egri.last + _yon(egri[egri.length - 2], egri.last) * _uzatma;
  final yol = Path()
    ..moveTo(bas.dx, bas.dy)
    ..lineTo(egri.first.dx, egri.first.dy);
  for (final (c1, c2, p) in _parcalar(egri)) {
    yol.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, p.dx, p.dy);
  }
  return yol
    ..lineTo(son.dx, son.dy)
    ..lineTo(-_uzatma * 1.6, _uzatma * 1.6)
    ..close();
}

// ─────────────────────────────────────────────────────────────────────────────
//  Sahne renkleri
// ─────────────────────────────────────────────────────────────────────────────

@immutable
class DalgaSahnesi {
  const DalgaSahnesi({
    required this.arka,
    required this.on,
    required this.onBaslangic,
    required this.onBitis,
    required this.bantlar,
    required this.bantBaslangic,
    required this.bantBitis,
  });

  /// b0'ın dışında kalan zemin (yukarıdan aşağı).
  final List<Color> arka;

  /// b5'in içinde kalan zemin; başlık bu bölgede durur.
  final List<Color> on;
  final Offset onBaslangic;
  final Offset onBitis;

  /// 5 bandın renkleri (her biri en az iki duraklı geçiş).
  final List<List<Color>> bantlar;
  final Offset bantBaslangic;
  final Offset bantBitis;

  static const giris = DalgaSahnesi(
    arka: [GirisRenkleri.geceUst, GirisRenkleri.geceUst],
    on: [GirisRenkleri.geceOnUst, GirisRenkleri.geceOnAlt],
    onBaslangic: Offset(0, 165),
    onBitis: Offset(0, 250),
    bantlar: [
      [Color(0xFF181E80), Color(0xFF2830C0)],
      [Color(0xFF2E33BC), Color(0xFF4B5DF6)],
      [Color(0xFF5066F4), Color(0xFF6283FF), Color(0xFF74CCFF)],
      [Color(0xFF7A60F3), Color(0xFFA6ACFE)],
      [Color(0xFFA06AFA), Color(0xFFE092F6)],
    ],
    bantBaslangic: Offset(0, 0),
    bantBitis: Offset(kRefGenislik, 0),
  );

  static const kayit = DalgaSahnesi(
    arka: [GirisRenkleri.kayitUst, GirisRenkleri.kayitAlt],
    on: [GirisRenkleri.kayitUst, GirisRenkleri.kayitAlt],
    onBaslangic: Offset(0, 0),
    onBitis: Offset(0, kRefYukseklik),
    bantlar: [
      [Color(0xFF3A42D0), Color(0xFF3A42D0)],
      [Color(0xFF4F6AE9), Color(0xFF5675EE)],
      [Color(0xFF6E98FE), Color(0xFF78A8FF)],
      [Color(0xFF9A8BFB), Color(0xFF8E8FFD)],
      [Color(0xFFC084FC), Color(0xFFC47FF6)],
    ],
    bantBaslangic: Offset(60, 0),
    bantBitis: Offset(kRefGenislik, 250),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
//  Boyacı
// ─────────────────────────────────────────────────────────────────────────────

/// Bir sahneyi ([DalgaSahnesi] + [DalgaPozu]) çizer. [kirpma] verilirse sahne
/// yalnızca o halkanın içinde görünür (süpürme sırasında).
class DalgaBoyacisi extends CustomPainter {
  DalgaBoyacisi({
    required this.sahne,
    required this.poz,
    required this.baslikYuksekligi,
    this.kirpma,
    this.altRenk,
    this.gorunurAlt = double.infinity,
  });

  final DalgaSahnesi sahne;
  final DalgaPozu poz;
  final double baslikYuksekligi;
  final List<Offset>? kirpma;

  /// Sahnenin altında kalan düz renk (açılıştaki mavi).
  final Color? altRenk;

  /// Bu yükseklikten (ekran pikseli) aşağısı başka bir katmanın (beyaz
  /// sayfa) altında kalır ve boyanmaz. Bantlar iç içe tam dolgulardır;
  /// görünmeyen alanı boyamamak GPU yükünü belirgin azaltır.
  final double gorunurAlt;

  @override
  void paint(Canvas canvas, Size size) {
    // Bant yolları ekran dışına uzatılır; çizim kendi alanında ve sayfanın
    // üstünde kalsın.
    final alt = gorunurAlt.clamp(0.0, size.height);
    if (alt <= 0) return;
    canvas.clipRect(Rect.fromLTWH(0, 0, size.width, alt));
    if (altRenk != null) {
      canvas.drawRect(Offset.zero & size, Paint()..color = altRenk!);
    }
    if (size.isEmpty || baslikYuksekligi <= 0) return;
    final sx = size.width / kRefGenislik;
    final sy = baslikYuksekligi / kRefYukseklik;

    canvas.save();
    canvas.scale(sx, sy);
    final alan = Rect.fromLTWH(
      -8,
      -8,
      kRefGenislik + 16,
      size.height / sy + 16,
    );
    if (kirpma != null) canvas.clipPath(icBolgeYolu(kirpma!));

    canvas.drawRect(
      alan,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, alan.top),
          Offset(0, kRefYukseklik),
          sahne.arka,
        ),
    );
    for (var k = 0; k < 5; k++) {
      final renkler = sahne.bantlar[k];
      canvas.drawPath(
        icBolgeYolu(poz.sinirlar[k]),
        Paint()
          ..isAntiAlias = true
          ..shader = ui.Gradient.linear(
            sahne.bantBaslangic,
            sahne.bantBitis,
            renkler,
            _duraklar(renkler.length),
          ),
      );
    }
    canvas.drawPath(
      icBolgeYolu(poz.sinirlar[5]),
      Paint()
        ..shader = ui.Gradient.linear(
          sahne.onBaslangic,
          sahne.onBitis,
          sahne.on,
        ),
    );
    canvas.restore();
  }

  static List<double>? _duraklar(int n) =>
      n <= 2 ? null : [for (var i = 0; i < n; i++) i / (n - 1)];

  @override
  bool shouldRepaint(DalgaBoyacisi eski) =>
      eski.poz != poz ||
      eski.kirpma != kirpma ||
      eski.sahne != sahne ||
      eski.baslikYuksekligi != baslikYuksekligi ||
      eski.altRenk != altRenk ||
      eski.gorunurAlt != gorunurAlt;
}

// ─────────────────────────────────────────────────────────────────────────────
//  Beyaz sayfanın üst kenarı
// ─────────────────────────────────────────────────────────────────────────────

abstract final class SayfaKenari {
  /// Kayıt ekranında düz kenarın yüksekliği ve köşe yarıçapı (referans birim).
  static const kayitY = 265.0;
  static const kayitKose = 24.0;

  /// [x] noktasındaki kenar yüksekliği (referans birim). [kayit] 0 iken
  /// girişin dalgalı kenarı, 1 iken kayıt ekranının düz kenarıdır.
  /// [salinim] geçiş sırasında kenarı hafifçe dalgalandırır. [sarkma]
  /// açılışta yükselen sayfanın kenarlarını aşağı çeker (videodaki gibi orta
  /// önde, sağ kenar en geride gelir).
  static double y(double x, double kayit, double salinim, [double sarkma = 0]) {
    final giris = 284 + 16 * math.cos(math.pi * x / kRefGenislik);
    final taban = ui.lerpDouble(giris, kayitY, kayit)!;
    final u = (x / kRefGenislik - _tepeX) / (1 - _tepeX);
    return taban +
        salinim * math.sin(2 * math.pi * x / kRefGenislik * 1.3 + 0.8) +
        sarkma * u * u;
  }

  /// Yükselen sayfanın tepe noktası (genişliğe oranla).
  static const _tepeX = 0.41;

  /// Sayfa yükselirken kenar sarkması: kalan yükselişle (referans birim)
  /// artar, en fazla ~85 birim. Videodan ölçüldü.
  static double acilisSarkmasi(double kalanYukselis) =>
      85 * (1 - math.exp(-math.max(kalanYukselis, 0) / 70));

  /// Kenarın en alçak noktası (form bunun altından başlar).
  static double enAlt(double kayit, double salinim) =>
      ui.lerpDouble(300, kayitY + kayitKose, kayit)! + salinim.abs();

  /// Ekran koordinatlarında sayfanın şekli.
  static Path yol(
    Size size,
    double baslikYuksekligi,
    double kayit,
    double salinim, {
    double sarkma = 0,
  }) {
    final sx = size.width / kRefGenislik;
    final sy = baslikYuksekligi / kRefYukseklik;
    final r = kayitKose * kayit;
    final yol = Path()..moveTo(0, size.height);
    final ilkY = y(0, kayit, salinim, sarkma) * sy;
    yol.lineTo(0, ilkY + r * sy);
    const adim = 24;
    for (var i = 0; i <= adim; i++) {
      final xr = r + (kRefGenislik - 2 * r) * i / adim;
      final nokta = Offset(xr * sx, y(xr, kayit, salinim, sarkma) * sy);
      if (i == 0 && r > 0) {
        yol.quadraticBezierTo(0, ilkY, nokta.dx, nokta.dy);
      } else {
        yol.lineTo(nokta.dx, nokta.dy);
      }
    }
    final sonY = y(kRefGenislik, kayit, salinim, sarkma) * sy;
    if (r > 0) {
      yol.quadraticBezierTo(size.width, sonY, size.width, sonY + r * sy);
    }
    return yol
      ..lineTo(size.width, size.height)
      ..close();
  }
}

class SayfaKirpici extends CustomClipper<Path> {
  SayfaKirpici({
    required this.baslikYuksekligi,
    required this.kayit,
    required this.salinim,
    this.sarkma = 0,
  });

  final double baslikYuksekligi;
  final double kayit;
  final double salinim;
  final double sarkma;

  @override
  Path getClip(Size size) =>
      SayfaKenari.yol(size, baslikYuksekligi, kayit, salinim, sarkma: sarkma);

  @override
  bool shouldReclip(SayfaKirpici eski) =>
      eski.baslikYuksekligi != baslikYuksekligi ||
      eski.kayit != kayit ||
      eski.salinim != salinim ||
      eski.sarkma != sarkma;
}

/// Açılışta yükselen sayfanın kenarına yapışık iki renkli şerit (üstte
/// maviden camgöbeğine, altta pembeden lilaya). Sayfa yerine oturdukça incelip
/// kaybolur. Sayfanın hemen arkasına, onunla aynı kaydırmayla çizilir.
class SayfaSeritleri extends CustomPainter {
  SayfaSeritleri({
    required this.baslikYuksekligi,
    required this.kalinlik,
    required this.sarkma,
  });

  final double baslikYuksekligi;

  /// Her şeridin kalınlığı (referans birim).
  final double kalinlik;
  final double sarkma;

  // Videodan ölçülen renkler (x = 10, 60, 150, 220, 290).
  static const _duraklar = [0.03, 0.2, 0.49, 0.72, 0.95];
  static const _ust = [
    Color(0xFF5366FF),
    Color(0xFF5A7AFB),
    Color(0xFF5DA2FB),
    Color(0xFF64BEFE),
    Color(0xFF6ADDFC),
  ];
  static const _alt = [
    Color(0xFFEF9BF3),
    Color(0xFFE59FF6),
    Color(0xFFD7A3F4),
    Color(0xFFCDA7FB),
    Color(0xFFC0AAFD),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (kalinlik <= 0 || size.isEmpty) return;
    final sy = baslikYuksekligi / kRefYukseklik;
    final sx = size.width / kRefGenislik;
    // Sayfa kenarı boyunca noktalar (ekran pikseli).
    const adim = 24;
    final kenar = [
      for (var i = 0; i <= adim; i++)
        Offset(
          kRefGenislik * i / adim * sx,
          SayfaKenari.y(kRefGenislik * i / adim, 0, 0, sarkma) * sy,
        ),
    ];
    // Kenarın [ust] piksel yukarısından [alt] piksel aşağısına uzanan bant.
    // Şeritlerin alt ucu sayfanın altına biraz girer: sayfa üstüne çizilir,
    // aralarında ince ışık sızmaz.
    Path bant(double ust, double alt) {
      final yol = Path()..moveTo(kenar.first.dx, kenar.first.dy - ust);
      for (final n in kenar.skip(1)) {
        yol.lineTo(n.dx, n.dy - ust);
      }
      for (final n in kenar.reversed) {
        yol.lineTo(n.dx, n.dy + alt);
      }
      return yol..close();
    }

    Paint boya(List<Color> renkler) => Paint()
      ..shader = ui.Gradient.linear(
        Offset.zero,
        Offset(size.width, 0),
        renkler,
        _duraklar,
      );
    final k = kalinlik * sy;
    canvas.drawPath(bant(2 * k, 3), boya(_ust));
    canvas.drawPath(bant(k, 3), boya(_alt));
  }

  @override
  bool shouldRepaint(SayfaSeritleri eski) =>
      eski.kalinlik != kalinlik ||
      eski.sarkma != sarkma ||
      eski.baslikYuksekligi != baslikYuksekligi;
}
