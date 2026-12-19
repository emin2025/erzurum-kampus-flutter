import 'package:flutter/services.dart';

/// Fiyat alanı için binlik ayıracı: kullanıcı "1500" yazar, alanda "1.500"
/// görünür. Yalnızca rakam kabul eder, baştaki sıfırları atar ve imlecin
/// yerini rakam sayısına göre korur.
///
/// Not: Firestore'a biçimli metin DEĞİL, saf rakam ("1500") yazılır; teklif
/// ekranı fiyatı double.tryParse ile okuduğu için "1.500" orada 1,5 olurdu.
class BinlikAyiriciFormatter extends TextInputFormatter {
  const BinlikAyiriciFormatter({this.enFazlaHane = 7});

  /// 7 hane → en fazla 9.999.999 (kural sınırı ayrıca IlanKurallari'nda).
  final int enFazlaHane;

  static bool _rakamMi(int birim) => birim >= 0x30 && birim <= 0x39;

  /// "1500" → "1.500", "1234567" → "1.234.567"
  static String bicimle(String rakamlar) {
    final buf = StringBuffer();
    for (var i = 0; i < rakamlar.length; i++) {
      if (i > 0 && (rakamlar.length - i) % 3 == 0) buf.write('.');
      buf.write(rakamlar[i]);
    }
    return buf.toString();
  }

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final metin = newValue.text;
    var rakamlar = metin.replaceAll(RegExp(r'[^0-9]'), '');
    rakamlar = rakamlar.replaceFirst(RegExp(r'^0+'), '');
    if (rakamlar.length > enFazlaHane) return oldValue;

    final bicimli = bicimle(rakamlar);

    // İmleçten sonra kaç rakam vardı? Biçimli metinde aynı sayıda rakamı
    // imlecin sağında bırak.
    final imlec = newValue.selection.end.clamp(0, metin.length);
    var sagdakiRakam = 0;
    for (var i = imlec; i < metin.length; i++) {
      if (_rakamMi(metin.codeUnitAt(i))) sagdakiRakam++;
    }
    var konum = bicimli.length;
    var sayac = 0;
    while (konum > 0 && sayac < sagdakiRakam) {
      konum--;
      if (_rakamMi(bicimli.codeUnitAt(konum))) sayac++;
    }

    return TextEditingValue(
      text: bicimli,
      selection: TextSelection.collapsed(offset: konum),
    );
  }
}
