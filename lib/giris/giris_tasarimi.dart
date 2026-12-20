import 'dart:math' as math;

import 'package:flutter/animation.dart';
import 'package:flutter/painting.dart';

/// Giriş, kayıt ve açılış ekranlarının renkleri.
///
/// Değerler referans videodan piksel ölçümüyle alındı; marka mavisi
/// uygulamanın indigo tonuyla aynı aileden seçildi.
abstract final class GirisRenkleri {
  // ── Açılış ──────────────────────────────────────────────
  /// Açılışta logonun toplandığı düz mavi (yerel açılış ekranıyla aynı).
  static const acilis = Color(0xFF3C44D9);

  // ── Giriş sahnesi (lacivert) ─────────────────────────────
  static const geceUst = Color(0xFF0A1158);
  static const geceOnUst = Color(0xFF1B0F6E);
  static const geceOnAlt = Color(0xFF0A0F52);

  // ── Kayıt sahnesi (mavi) ─────────────────────────────────
  static const kayitUst = Color(0xFF4851EA);
  static const kayitAlt = Color(0xFF4348D8);

  // ── Form ────────────────────────────────────────────────
  static const ikon = Color(0xFF6C63E6);
  static const vurgu = Color(0xFF4F46E5);
  static const butonSol = Color(0xFF5B53EE);
  static const butonSag = Color(0xFF4045DB);
  static const metin = Color(0xFF17162B);
  static const ipucu = Color(0xFF8E8CA3);
  static const ikincil = Color(0xFF6E6C84);
  static const cizgi = Color(0xFFE6E5EE);
  static const kenarlik = Color(0xFFE7E6EF);
  static const hata = Color(0xFFE5484D);

  // ── Karanlık mod ─────────────────────────────────────────
  static const koyuSayfa = Color(0xFF0E0F1A);
  static const koyuMetin = Color(0xFFF1F0F7);
  static const koyuIpucu = Color(0xFF8A88A0);
  static const koyuCizgi = Color(0xFF26263A);
  static const koyuKenarlik = Color(0xFF2B2B40);
  static const koyuIkon = Color(0xFF8F88F5);
}

/// Outfit yazı tipiyle metin stilleri.
///
/// Outfit değişken bir yazı tipidir ve varsayılan kalınlığı 100'dür; bu yüzden
/// her stilde [FontVariation] ile kalınlık açıkça verilir.
abstract final class GirisYazi {
  static const aile = 'Outfit';

  static TextStyle stil(
    double boyut, {
    double kalinlik = 400,
    Color? renk,
    double? yukseklik,
    double? harfAraligi,
  }) {
    return TextStyle(
      fontFamily: aile,
      fontSize: boyut,
      fontWeight: _agirlik(kalinlik),
      fontVariations: [FontVariation.weight(kalinlik)],
      color: renk,
      height: yukseklik,
      letterSpacing: harfAraligi,
    );
  }

  static FontWeight _agirlik(double k) {
    final i = ((k / 100).round()).clamp(1, 9);
    return FontWeight.values[i - 1];
  }

  /// "Tekrar hoş geldin" gibi büyük, ince başlık.
  static TextStyle baslik(Color renk) =>
      stil(34, kalinlik: 300, renk: renk, yukseklik: 1.12, harfAraligi: -0.6);

  static TextStyle altBaslik(Color renk) =>
      stil(14, kalinlik: 400, renk: renk, yukseklik: 1.4);

  static TextStyle markaAdi(Color renk) =>
      stil(30, kalinlik: 600, renk: renk, harfAraligi: -0.3);

  static TextStyle alan(Color renk) => stil(15.5, kalinlik: 400, renk: renk);

  static TextStyle buton(Color renk) =>
      stil(16, kalinlik: 500, renk: renk, harfAraligi: 0.1);

  static TextStyle kucuk(Color renk, {double kalinlik = 400}) =>
      stil(13, kalinlik: kalinlik, renk: renk, yukseklik: 1.4);

  static TextStyle baglanti(Color renk) =>
      stil(13.5, kalinlik: 600, renk: renk);
}

/// Ortak süreler ve eğriler (ui-craft: girişler ease-out, yer değiştirmeler
/// ease-in-out, çıkışlar daha kısa).
abstract final class GirisHareket {
  static const acilis = Duration(milliseconds: 3000);

  /// Giriş → kayıt (videoda ~0.65 sn) ve kayıt → giriş (~0.52 sn).
  static const modDegisimi = Duration(milliseconds: 760);
  static const modDonusu = Duration(milliseconds: 600);
  static const klavye = Duration(milliseconds: 260);
  static const kisaGiris = Duration(milliseconds: 1100);

  static const girisEgrisi = Cubic(0.33, 1, 0.68, 1); // ease-out-cubic
  static const yumusakGiris = Cubic(0.25, 1, 0.5, 1); // ease-out-quart
  static const gecis = HassasKubik(0.65, 0, 0.35, 1); // ease-in-out-cubic
  static const sayfa = Cubic(0.32, 0.72, 0, 1); // drawer

  /// Açılışta beyaz sayfanın yükselişi: videodan kare kare ölçülen konumlara
  /// oturtulmuş eğri (yavaş başlar, hızla çıkar, uzun ve yumuşak oturur).
  /// Son kontrol noktası y = 1: sayfa yerine sıfır hızla oturur, durduğu an
  /// "tık" diye kesilmez.
  static const sayfaYukselisi = HassasKubik(0.5, 0.55, 0.3, 1);

  /// Açılış dalgasının yol üzerindeki ilerlemesi (bkz. [DalgaPozlari.acilis]).
  /// Videodaki zamanlamaya oturtuldu; sıfır hızla biter.
  static const dalgaAcilisi = HassasKubik(0.05, 0.05, 0.5, 1);

  /// Kayıt dalgasının gelişi: ekran dışından hızlı girer, uzun süzülerek
  /// oturur (ease-out-cubic; videoya en yakın, hızı hiç sıçramayan eğri).
  static const kayitGelisi = KuvvetCikisi(3);

  /// Kayıt dalgasının geri çekilişi (yol üzerinde, geri yönde): yerinden
  /// yumuşakça kalkar, hızlanarak sol alta çekilir. Videodaki zamanlamaya
  /// oturtuldu.
  static const kayitDonusu = HassasKubik(1, 0.35, 0.7, 1);

  /// Kesin ease-out-cubic (logonun yerleşmesi gibi uzun kaymalar için).
  static const kubikCikis = KuvvetCikisi(3);

  /// [t] değerinin [bas]–[son] aralığındaki ilerlemesi (0..1), eğriyle.
  static double aralik(
    double t,
    double bas,
    double son, [
    Curve egri = Curves.linear,
  ]) {
    if (t <= bas) return 0;
    if (t >= son) return 1;
    return egri.transform((t - bas) / (son - bas));
  }

  /// Anahtar karelerden ([zaman, değer] çiftleri, zamana göre sıralı) yumuşak
  /// ara değer: monoton kübik Hermite (Fritsch–Carlson). Hız kare
  /// geçişlerinde kesilmez; değer iki kare arasında taşmaz (düz bölümler düz
  /// kalır, tepe noktaları aşılmaz). Kareler eşit aralıklı olmak zorunda değil.
  static double anahtar(List<(double, double)> kareler, double t) {
    final n = kareler.length;
    if (t <= kareler.first.$1) return kareler.first.$2;
    if (t >= kareler.last.$1) return kareler.last.$2;
    var i = 0;
    while (kareler[i + 1].$1 <= t) {
      i++;
    }
    // Eğimler (birim zamanda): komşu bölümlerin ortalaması; yön değişiminde 0.
    double egim(int k) =>
        (kareler[k + 1].$2 - kareler[k].$2) /
        (kareler[k + 1].$1 - kareler[k].$1);
    double teget(int k) {
      if (k == 0) return egim(0);
      if (k == n - 1) return egim(n - 2);
      final a = egim(k - 1);
      final b = egim(k);
      return a * b <= 0 ? 0 : (a + b) / 2;
    }

    final d = egim(i);
    var m1 = teget(i);
    var m2 = teget(i + 1);
    if (d == 0) {
      m1 = 0;
      m2 = 0;
    } else {
      var a = m1 / d;
      var b = m2 / d;
      if (a < 0) a = m1 = 0;
      if (b < 0) b = m2 = 0;
      final r = a * a + b * b;
      if (r > 9) {
        final tau = 3 / math.sqrt(r);
        m1 = tau * a * d;
        m2 = tau * b * d;
      }
    }
    final (t1, v1) = kareler[i];
    final (t2, v2) = kareler[i + 1];
    final h = t2 - t1;
    final s = (t - t1) / h;
    final s2 = s * s;
    final s3 = s2 * s;
    return (2 * s3 - 3 * s2 + 1) * v1 +
        (s3 - 2 * s2 + s) * h * m1 +
        (-2 * s3 + 3 * s2) * v2 +
        (s3 - s2) * h * m2;
  }
}

/// Kesin ease-out: 1 − (1 − t)ⁿ. Flutter'ın [Curves.easeOutQuart] gibi
/// eğrileri bunun Bézier yaklaşığıdır; dalga zamanlaması bu formüle göre
/// ölçüldü.
class KuvvetCikisi extends Curve {
  const KuvvetCikisi(this.us);

  final int us;

  @override
  double transformInternal(double t) {
    var k = 1.0;
    for (var i = 0; i < us; i++) {
      k *= 1 - t;
    }
    return 1 - k;
  }
}

/// Kübik Bézier eğrisi, yüksek hassasiyetle. Flutter'ın [Cubic]'i zamanı
/// 0.001 hassasiyetle çözer; dalga gibi binlerce piksellik yollarda bu,
/// karede birkaç piksellik ileri-geri titremeye dönüşür (gözde takılma).
/// Burada Newton–Raphson ile 1e-7'ye inilir; yakınsamazsa ikiye bölme.
class HassasKubik extends Curve {
  const HassasKubik(this.a, this.b, this.c, this.d);

  final double a, b, c, d;

  static double _deger(double p1, double p2, double s) {
    final r = 1 - s;
    return 3 * p1 * r * r * s + 3 * p2 * r * s * s + s * s * s;
  }

  static double _turev(double p1, double p2, double s) {
    final r = 1 - s;
    return 3 * p1 * r * r + 6 * (p2 - p1) * r * s + 3 * (1 - p2) * s * s;
  }

  @override
  double transformInternal(double t) {
    var s = t;
    for (var i = 0; i < 8; i++) {
      final fark = _deger(a, c, s) - t;
      if (fark.abs() < 1e-7) return _deger(b, d, s);
      final egim = _turev(a, c, s);
      if (egim.abs() < 1e-6) break;
      s = (s - fark / egim).clamp(0.0, 1.0);
    }
    var alt = 0.0;
    var ust = 1.0;
    s = t;
    for (var i = 0; i < 40; i++) {
      final x = _deger(a, c, s);
      if ((x - t).abs() < 1e-7) break;
      if (x < t) {
        alt = s;
      } else {
        ust = s;
      }
      s = (alt + ust) / 2;
    }
    return _deger(b, d, s);
  }
}

/// Kare başına adımı sınırlı, doğrusal ilerleme. [AnimationController]
/// `animateWith` / `animateBackWith` ile sürülür; eğri, değeri okuyan
/// tarafta uygulanır.
///
/// Uygulamanın Dart kodu Android'in ana iş parçacığında çalışır. Açılışta
/// eklentiler (Firebase, bildirim, reklam) o iş parçacığını bir an tutunca
/// kare gecikir; saate bağlı bir animasyon gecikmenin ardından ileri sıçrar
/// ve gözde "tık" diye okunur. Burada bir kare en çok bir kare süresi kadar
/// (küçük bir payla) ilerler: takılma sıçrama yerine kısa bir duraksama
/// olarak kalır, hareket video gibi kesintisiz akar. Olağan kare aralığı son
/// karelerden ölçülür; ekran 30 Hz'de dönse bile hız düşmez.
class AdimliIlerleme extends Simulation {
  AdimliIlerleme({required this.bas, required this.son, required Duration sure})
    : _sure = math.max(
        sure.inMicroseconds / Duration.microsecondsPerSecond,
        1e-6,
      );

  /// Testler büyük zaman adımlarıyla ilerler; orada sınır kapatılır.
  static bool sinirli = true;

  final double bas;
  final double son;
  final double _sure;

  /// Olağan kare aralığının alt sınırı (60 Hz). Ekran daha hızlıysa adımlar
  /// zaten bunun altında kalır.
  static const _enKisaKare = 1 / 60;

  /// Bir karede en çok olağan aralığın bu katı kadar ilerlenir.
  static const _pay = 1.2;
  static const _pencere = 8;

  double _gercek = 0;
  double _sanal = 0;
  final _araliklar = <double>[];

  double _ilerle(double zaman) {
    final dt = zaman - _gercek;
    if (dt <= 0) return _sanal;
    _gercek = zaman;
    if (!sinirli) return _sanal += dt;
    // Olağan aralık: son karelerin en kısası, en az 60 Hz karesi. Tek tük
    // uzun kareler kısılır; aralıklar sürekli uzunsa (30 Hz) sınır onlara
    // uyar ve hız düşmez.
    var olagan = _enKisaKare;
    if (_araliklar.length == _pencere) {
      olagan = math.max(olagan, _araliklar.reduce(math.min));
    }
    _sanal += math.min(dt, olagan * _pay);
    _araliklar.add(dt);
    if (_araliklar.length > _pencere) _araliklar.removeAt(0);
    return _sanal;
  }

  double _oran(double zaman) => (_ilerle(zaman) / _sure).clamp(0.0, 1.0);

  @override
  double x(double time) => bas + (son - bas) * _oran(time);

  @override
  double dx(double time) => (son - bas) / _sure;

  @override
  bool isDone(double time) => _ilerle(time) >= _sure;
}
