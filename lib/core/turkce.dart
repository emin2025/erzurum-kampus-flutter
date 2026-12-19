// ─────────────────────────────────────────────────────────────────────────────
//  turkce.dart — Türkçe'ye duyarlı metin yardımcıları
//
//  Dart'ın toLowerCase / toUpperCase metotları Türkçe'deki İ/ı ayrımını bilmez:
//    'İ'.toLowerCase()  → 'i̇'  (i + birleşik nokta, görünmez bir karakter daha)
//    'i'.toUpperCase()  → 'I'  (doğrusu 'İ')
//  İsim eşleştirme, etiket ve arama anahtarı üretilen her yerde bu sınıf
//  kullanılır; böylece "NİHAT DOĞAN", "nihat dogan" ve "Nihat Doğan" aynı
//  kişiye çıkar.
// ─────────────────────────────────────────────────────────────────────────────

abstract final class Turkce {
  static final RegExp _turkceHarf = RegExp('[çÇğĞıİöÖşŞüÜ]');
  static final RegExp _bosluklar  = RegExp(r'\s+');
  static final RegExp _anahtarKarakteri = RegExp(r'[a-z0-9]');

  static const Map<String, String> _asciiKarsilik = {
    'ç': 'c', 'ğ': 'g', 'ı': 'i', 'ö': 'o', 'ş': 's', 'ü': 'u',
    'â': 'a', 'î': 'i', 'û': 'u', 'é': 'e', 'è': 'e', 'ë': 'e',
    'ä': 'a', 'á': 'a', 'à': 'a', 'í': 'i', 'ó': 'o', 'ú': 'u',
  };

  /// Türkçe kurallarına göre küçük harf: "İSTANBUL" → "istanbul", "IŞIK" → "ışık".
  static String kucuk(String s) =>
      s.replaceAll('İ', 'i').replaceAll('I', 'ı').toLowerCase();

  /// Türkçe kurallarına göre büyük harf: "istanbul" → "İSTANBUL", "ışık" → "IŞIK".
  static String buyuk(String s) =>
      s.replaceAll('i', 'İ').replaceAll('ı', 'I').toUpperCase();

  /// Metin Türkçe'ye özgü bir harf içeriyor mu?
  static bool turkceHarfVar(String s) => _turkceHarf.hasMatch(s);

  /// Boşlukları tekilleştirip kırpar: "  Nihat   Doğan " → "Nihat Doğan".
  static String sadelestir(String s) => s.trim().replaceAll(_bosluklar, ' ');

  /// İsmi düzgün biçimlendirir: "NİHAT DOĞAN" / "nihat doğan" → "Nihat Doğan".
  ///
  /// [asciiKaynak] true ise metin Türkçe karakter kullanmayan bir kaynaktan
  /// gelmiştir (ör. banka kartı: "NIHAT DOGAN"). Bu durumda büyük "I" noktalı
  /// "i" kabul edilir; aksi hâlde Türkçe kuralıyla "ı" olur ("IŞIK" → "Işık").
  static String isimFormatla(String s, {bool asciiKaynak = false}) {
    final sade = sadelestir(s);
    if (sade.isEmpty) return '';
    return sade
        .split(' ')
        .map((kelime) => _kelimeFormatla(kelime, asciiKaynak))
        .join(' ');
  }

  static String _kelimeFormatla(String kelime, bool asciiKaynak) {
    final kucukHal = asciiKaynak
        ? kelime.replaceAll('İ', 'i').toLowerCase()
        : kucuk(kelime);
    // "AYŞE-NUR" gibi tireli isimlerde her parçanın baş harfi büyür.
    return kucukHal
        .split('-')
        .map((p) => p.isEmpty ? p : buyuk(p[0]) + p.substring(1))
        .join('-');
  }

  /// Karşılaştırma ve arama için sade anahtar:
  /// "Nihat DOĞAN" → "nihat dogan", "IŞIK" → "isik", "  Ayşe-Nur " → "ayse nur".
  ///
  /// Harf ve rakam dışındaki her şey boşluğa dönüşür, birleşik aksan
  /// işaretleri (U+0300–U+036F) atılır.
  static String aramaAnahtari(String s) {
    final kucukHal = kucuk(s);
    final buf = StringBuffer();
    for (final rune in kucukHal.runes) {
      if (rune >= 0x0300 && rune <= 0x036F) continue; // birleşik aksan
      final ch  = String.fromCharCode(rune);
      final asc = _asciiKarsilik[ch] ?? ch;
      buf.write(_anahtarKarakteri.hasMatch(asc) ? asc : ' ');
    }
    return sadelestir(buf.toString());
  }
}
