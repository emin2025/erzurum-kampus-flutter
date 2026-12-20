// Dalga geçişlerinin akıcılığı: 60 fps'de kare kare ekran hızı.
// Hız sonda sıfıra inmeli (ani durma "tık" diye görünür) ve iki kare
// arasında sıçramamalı (duraksayıp hızlanma takılma gibi okunur).
import 'dart:math' as math;

import 'package:erzurum_kampus/giris/dalga/dalga.dart';
import 'package:erzurum_kampus/giris/giris_tasarimi.dart';
import 'package:flutter/animation.dart';
import 'package:flutter_test/flutter_test.dart';

// 390×844 ekranda referans birimden piksele.
const _sx = 390 / kRefGenislik;
const _sy = 354 / kRefYukseklik;

/// Pozdaki tüm sınır noktalarının bir karede ortalama yer değiştirmesi (px).
double _adim(DalgaPozu a, DalgaPozu b) {
  var t = 0.0;
  var n = 0;
  for (var k = 0; k < kSinirSayisi; k++) {
    for (var i = 0; i < kEgriNoktasi; i++) {
      final d = b.sinirlar[k][i] - a.sinirlar[k][i];
      t += math.sqrt(d.dx * d.dx * _sx * _sx + d.dy * d.dy * _sy * _sy);
      n++;
    }
  }
  return t / n;
}

List<double> _profil(DalgaPozu Function(double t) poz, int ms) {
  final kare = (ms / 16.667).round();
  final hizlar = <double>[];
  var onceki = poz(0);
  for (var i = 1; i <= kare; i++) {
    final simdiki = poz(i / kare);
    hizlar.add(_adim(onceki, simdiki));
    onceki = simdiki;
  }
  return hizlar;
}

void _denetle(String ad, List<double> h, {required double sicrama}) {
  final metin = h.map((v) => v.toStringAsFixed(1)).join(' ');
  printOnFailure('$ad: $metin');
  // Son karelerde neredeyse durmuş olmalı (eski sürüm tepe hızın %11'iyle
  // birden duruyordu).
  final tepe = h.reduce(math.max);
  expect(h.last, lessThan(tepe * 0.02), reason: '$ad son kare hızı');
  expect(h[h.length - 2], lessThan(tepe * 0.05), reason: '$ad sondan önceki');
  // Ani hız değişimi (ivme sıçraması) olmamalı.
  for (var i = 1; i < h.length - 1; i++) {
    final ivmeFarki = (h[i + 1] - 2 * h[i] + h[i - 1]).abs();
    expect(ivmeFarki, lessThan(sicrama), reason: '$ad kare $i');
  }
}

void main() {
  test('açılış dalgası sıfır hızla oturur, yolda sıçramaz', () {
    final h = _profil(
      (t) => DalgaPozlari.acilis(GirisHareket.dalgaAcilisi.transform(t)).$1,
      1100,
    );
    _denetle('açılış', h, sicrama: 12);
  });

  test('giriş → kayıt dalgası sıfır hızla oturur', () {
    final h = _profil(
      (t) => DalgaPozlari.kayitGecisi(GirisHareket.kayitGelisi.transform(t)).$1,
      (760 * 0.86).round(),
    );
    _denetle('kayıt gelişi', h, sicrama: 12);
  });

  test('uç pozlar değişmedi', () {
    expect(identical(DalgaPozlari.acilis(1).$1, DalgaPozlari.giris), isTrue);
    expect(
      identical(DalgaPozlari.kayitGecisi(1).$1, DalgaPozlari.kayit),
      isTrue,
    );
    // Yolun son on binde biri gözle ayırt edilmez (<0.5 px): son pozda
    // sıçrama olmaz.
    expect(
      _adim(DalgaPozlari.acilis(0.9999).$1, DalgaPozlari.giris),
      lessThan(0.5),
    );
    expect(
      _adim(DalgaPozlari.kayitGecisi(0.9999).$1, DalgaPozlari.kayit),
      lessThan(0.5),
    );
  });

  test('sayfa yükselişi sıfır hızla biter', () {
    const egri = GirisHareket.sayfaYukselisi;
    const mesafe = 519.0; // 390×844'te sayfanın kat ettiği yol (px)
    const kare = 55;
    final son = (egri.transform(1) - egri.transform(1 - 1 / kare)) * mesafe;
    expect(son, lessThan(0.3));
  });

  test('hassas eğri Flutter Cubic ile aynı şekli verir, titremez', () {
    const hassas = HassasKubik(0.35, 0.75, 0.6, 1);
    const flutter = Cubic(0.35, 0.75, 0.6, 1);
    var onceki = 0.0;
    var oncekiAdim = 0.0;
    for (var i = 1; i <= 1000; i++) {
      final t = i / 1000;
      final v = hassas.transform(t);
      expect(v, closeTo(flutter.transform(t), 0.003));
      final adim = v - onceki;
      // Komşu adımlar arasında sıçrama yok (Cubic'te ~%5 titreme vardı).
      if (i > 1) expect((adim - oncekiAdim).abs(), lessThan(3e-5));
      onceki = v;
      oncekiAdim = adim;
    }
  });

  group('kare adımlı ilerleme', () {
    // Kareleri verilen aralıklarla (sn) sürer, her karedeki değeri döndürür.
    List<double> sur(AdimliIlerleme s, Iterable<double> araliklar) {
      var t = 0.0;
      final degerler = [s.x(0)];
      for (final a in araliklar) {
        t += a;
        degerler.add(s.x(t));
      }
      return degerler;
    }

    AdimliIlerleme yeni() => AdimliIlerleme(
      bas: 0,
      son: 1,
      sure: const Duration(milliseconds: 1000),
    );

    test('60 Hz düzgün karelerde saatle birebir ilerler', () {
      final d = sur(yeni(), List.filled(30, 1 / 60));
      expect(d.last, closeTo(0.5, 1e-9));
    });

    test('takılan kare ileri sıçramaz, bir kare kadar ilerler', () {
      final d = sur(yeni(), [...List.filled(10, 1 / 60), 0.25, 1 / 60]);
      final takilma = d[11] - d[10];
      expect(takilma, lessThanOrEqualTo(1.2 / 60 / 1 + 1e-9));
      expect(takilma, greaterThan(0.9 / 60));
      // Takılmadan sonra hareket olağan hızla sürer.
      expect(d[12] - d[11], closeTo(1 / 60, 1e-9));
    });

    test('sürekli 30 Hz karelerde hız düşmez', () {
      final s = yeni();
      final d = sur(s, List.filled(30, 1 / 30));
      // İlk pencere dolana kadar kısılır, sonra 30 Hz aralığa uyar.
      expect(d.last - d[d.length - 2], closeTo(1 / 30, 1e-9));
      expect(s.isDone(1.0 + 0.5), isFalse);
    });

    test('sonunda tam hedefte durur', () {
      final s = yeni();
      final d = sur(s, List.filled(70, 1 / 60));
      expect(d.last, 1);
      expect(s.isDone(70 / 60), isTrue);
    });
  });
}
