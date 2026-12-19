// ─────────────────────────────────────────────────────────────────────────────
//  hassas_veri.dart — kayıp eşya fotoğrafındaki yazıda kişisel veri arar
//
//  Saf Dart'tır; görüntü işleme lib/services/hassas_gorsel_gizleyici.dart
//  içindedir. Burada yalnızca "hangi satır gizlenmeli, hangi kelime isim,
//  bu hangi kart" kararları verilir; kurallar birim testleriyle doğrulanır
//  (test/hassas_veri_test.dart).
//
//  İlanda asla okunmaması gerekenler:
//   • T.C. kimlik no   : 11 hane + resmi doğrulama algoritması
//   • Banka kartı no   : 13–19 hane + Luhn, ya da 4'lü gruplar (OCR hatasına karşı)
//   • IBAN / hesap no  : 20+ hane
//   • Cep telefonu     : 5xx xxx xx xx (başında 0, 90 ya da +90 olabilir)
//   • MRZ satırı       : kimlik/pasaport arkasındaki "<<" dolgulu satırlar
// ─────────────────────────────────────────────────────────────────────────────

import 'package:erzurum_kampus/core/turkce.dart';

/// Bir kayıp eşya fotoğrafına uygulanacak gizleme.
enum GizlemeModu {
  /// Hiçbir şey yapılmaz (ikinci el, bağış).
  yok,

  /// Fotoğraf olduğu gibi kalır; yalnızca kimlik no, kart no, IBAN, telefon
  /// ve MRZ satırları bulanıklaştırılır.
  guvenlik,

  /// Kimlik, banka kartı, ehliyet: fotoğrafın tamamı bulanık, yalnızca isim
  /// okunur kalır (isim bulunamazsa tamamı bulanık).
  tam,
}

/// Fotoğraftaki yazıdan anlaşılan kart türü (kategori önerisi için).
enum KartTuru { ogrenci, kimlik, ehliyet, banka }

abstract final class HassasVeri {
  static const kartKategorisi = 'Kimlik / Kart';
  static const ogrenciKarti   = 'Öğrenci Kartı';

  /// Kart türünün "Kimlik / Kart" altındaki alt kategori karşılığı.
  static String altKategori(KartTuru tur) => switch (tur) {
        KartTuru.ogrenci => 'Öğrenci Kartı',
        KartTuru.kimlik  => 'Kimlik / Pasaport',
        KartTuru.ehliyet => 'Ehliyet',
        KartTuru.banka   => 'Banka Kartı',
      };

  /// İlanın seçimlerine göre fotoğraflara uygulanacak gizleme.
  ///
  /// Kart kategorisinde öğrenci kartı dışındaki her şey (alt kategori
  /// seçilmemişse de) tam gizlenir: emin olamadığımızda korumayı seçeriz.
  static GizlemeModu mod({
    required bool kayip,
    String? kategori,
    String? altKategori,
  }) {
    if (!kayip) return GizlemeModu.yok;
    if (kategori == kartKategorisi && altKategori != ogrenciKarti) {
      return GizlemeModu.tam;
    }
    return GizlemeModu.guvenlik;
  }

  // ── Hassas satır ───────────────────────────────────────────────────────────

  /// Rakam grupları arasında tek bir boşluk, nokta, tire ya da eğik çizgi
  /// olabilir: "5400 1234 5678 9012", "TR12 0006 …", "0555-123-45-67".
  static final RegExp _rakamDizisi = RegExp(r'\d(?:[ .\-/]?\d)*');
  static final RegExp _dortluGruplar =
      RegExp(r'\d{4}[ \-]\d{4}[ \-]\d{4}[ \-]\d{1,7}');
  static final RegExp _mrzSatiri = RegExp(r'^[A-Z0-9<«]{20,}$');
  static final RegExp _rakam     = RegExp(r'\d');
  static final RegExp _rakamDisi = RegExp(r'\D');
  static final RegExp _cep       = RegExp(r'^(?:90)?0?5\d{9}$');

  /// OCR'nin okuduğu bir satır ilanda görünmemesi gereken bir bilgi mi?
  static bool hassasSatir(String satir) {
    final sikisik = satir.toUpperCase().replaceAll(' ', '');
    // OCR, MRZ dolgusunu "<<" yerine "«" ya da "K" okuyabilir.
    if (sikisik.contains('<<') || sikisik.contains('«')) return true;
    if (_mrzSatiri.hasMatch(sikisik)) {
      final rakamlar = _rakam.allMatches(sikisik).length;
      final mrz = sikisik.contains('<')
          ? rakamlar >= 6
          : sikisik.length >= 25 && rakamlar >= 8;
      if (mrz) return true;
    }
    if (_dortluGruplar.hasMatch(satir)) return true;
    for (final m in _rakamDizisi.allMatches(satir)) {
      if (hassasNumara(m.group(0)!.replaceAll(_rakamDisi, ''))) return true;
    }
    return false;
  }

  /// Yalnızca rakamlardan oluşan [d] kişisel bir numara mı?
  static bool hassasNumara(String d) {
    final n = d.length;
    if (n == 11 && tcKimlikNoGecerli(d)) return true;
    if (n >= 13 && n <= 19 && luhnGecerli(d)) return true;
    if (n >= 20) return true; // IBAN gövdesi, hesap numarası
    return _cep.hasMatch(d);
  }

  /// T.C. kimlik numarası doğrulaması (11 hane, ilk hane 0 değil,
  /// 10. ve 11. haneler kontrol hanesi).
  static bool tcKimlikNoGecerli(String d) {
    if (d.length != 11 || d.codeUnitAt(0) == 0x30) return false;
    final r = <int>[];
    for (final c in d.codeUnits) {
      if (c < 0x30 || c > 0x39) return false;
      r.add(c - 0x30);
    }
    final tekler  = r[0] + r[2] + r[4] + r[6] + r[8];
    final ciftler = r[1] + r[3] + r[5] + r[7];
    if ((tekler * 7 - ciftler) % 10 != r[9]) return false;
    var ilkOn = 0;
    for (var i = 0; i < 10; i++) {
      ilkOn += r[i];
    }
    return ilkOn % 10 == r[10];
  }

  /// Luhn (mod 10) doğrulaması: banka/kredi kartı numaraları.
  static bool luhnGecerli(String d) {
    if (d.isEmpty) return false;
    var toplam = 0;
    var ikile  = false;
    var sifirDisi = false;
    for (var i = d.length - 1; i >= 0; i--) {
      final c = d.codeUnitAt(i);
      if (c < 0x30 || c > 0x39) return false;
      var r = c - 0x30;
      if (r != 0) sifirDisi = true;
      if (ikile) {
        r *= 2;
        if (r > 9) r -= 9;
      }
      toplam += r;
      ikile = !ikile;
    }
    return sifirDisi && toplam % 10 == 0;
  }

  // ── İsim penceresi ─────────────────────────────────────────────────────────

  /// İsimlerin karşılaştırma parçaları: "Nihat Doğan" → {nihat, dogan}.
  static Set<String> isimParcalari(Iterable<String?> isimler) {
    final parcalar = <String>{};
    for (final isim in isimler) {
      if (isim == null) continue;
      for (final p in Turkce.aramaAnahtari(isim).split(' ')) {
        if (p.length >= 2 && !_rakam.hasMatch(p)) parcalar.add(p);
      }
    }
    return parcalar;
  }

  /// OCR'nin okuduğu tek kelime ([yazi]) ismin bir parçası mı?
  /// "DOĞAN", "Dogan," ve banka kartındaki "DOGAN" aynı parçaya çıkar;
  /// 4+ harfli parçalarda tek harflik OCR hatası ("NlHAT") tolere edilir.
  /// Rakam içeren ya da MRZ'deki "DOGAN<<NIHAT" gibi kelimeler asla isim
  /// sayılmaz.
  static bool isimParcasi(String yazi, Set<String> parcalar) {
    if (parcalar.isEmpty || yazi.contains('<') || _rakam.hasMatch(yazi)) {
      return false;
    }
    final anahtar = Turkce.aramaAnahtari(yazi);
    if (anahtar.isEmpty) return false;
    return anahtar
        .split(' ')
        .every((p) => parcalar.any((q) => _birHarfFarkli(p, q)));
  }

  /// İki kelime aynı mı, ya da (4+ harfliyse) en fazla bir harf mi farklı?
  static bool _birHarfFarkli(String a, String b) {
    if (a == b) return true;
    if (a.length < 4 || b.length < 4 || (a.length - b.length).abs() > 1) {
      return false;
    }
    var i = 0, j = 0, fark = 0;
    while (i < a.length && j < b.length) {
      if (a.codeUnitAt(i) == b.codeUnitAt(j)) {
        i++;
        j++;
        continue;
      }
      if (++fark > 1) return false;
      if (a.length > b.length) {
        i++;
      } else if (a.length < b.length) {
        j++;
      } else {
        i++;
        j++;
      }
    }
    return fark + (a.length - i) + (b.length - j) <= 1;
  }

  // ── Kart türü ──────────────────────────────────────────────────────────────

  static const _kartMarkalari = ['visa', 'mastercard', 'maestro', 'troy', 'amex', 'american express'];
  static const _kartIzleri    = ['bank', 'banka', 'valid', 'thru', 'debit', 'credit', 'kredi', 'card', 'kart'];

  /// Fotoğraftaki yazıdan kartın türünü tahmin eder; emin değilse null.
  static KartTuru? kartTuru(String metin) {
    if (metin.trim().isEmpty) return null;
    final a = ' ${Turkce.aramaAnahtari(metin)} ';
    bool kelime(String k) => a.contains(' $k');
    bool tamKelime(String k) => a.contains(' $k ');

    // Öğrenci kartlarında "ÖĞRENCİ KİMLİK KARTI" yazar; önce bakılır.
    if (kelime('ogrenci') || kelime('student')) return KartTuru.ogrenci;
    if (kelime('surucu belges') || kelime('driving licen')) return KartTuru.ehliyet;

    final buyuk = metin.toUpperCase().replaceAll(' ', '');
    if (kelime('kimlik kart') ||
        kelime('identity card') ||
        kelime('nufus cuzdan') ||
        kelime('pasaport') ||
        kelime('passport') ||
        buyuk.contains('I<TUR') ||
        buyuk.contains('P<TUR')) {
      return KartTuru.kimlik;
    }

    for (final m in _dortluGruplar.allMatches(metin)) {
      if (luhnGecerli(m.group(0)!.replaceAll(_rakamDisi, ''))) return KartTuru.banka;
    }
    if (_kartMarkalari.any(tamKelime) && _kartIzleri.any(kelime)) return KartTuru.banka;
    return null;
  }
}
