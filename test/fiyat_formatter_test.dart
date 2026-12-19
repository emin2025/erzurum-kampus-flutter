import 'package:erzurum_kampus/core/fiyat_formatter.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

TextEditingValue _deger(String metin, [int? imlec]) => TextEditingValue(
      text: metin,
      selection: TextSelection.collapsed(offset: imlec ?? metin.length),
    );

void main() {
  group('BinlikAyiriciFormatter.bicimle', () {
    test('binlik ayıracı ekler', () {
      expect(BinlikAyiriciFormatter.bicimle(''), '');
      expect(BinlikAyiriciFormatter.bicimle('5'), '5');
      expect(BinlikAyiriciFormatter.bicimle('100'), '100');
      expect(BinlikAyiriciFormatter.bicimle('1000'), '1.000');
      expect(BinlikAyiriciFormatter.bicimle('1500'), '1.500');
      expect(BinlikAyiriciFormatter.bicimle('1234567'), '1.234.567');
    });
  });

  group('BinlikAyiriciFormatter yazarken', () {
    const formatter = BinlikAyiriciFormatter();

    test('yazılan rakamları biçimler, imleç sonda kalır', () {
      final sonuc = formatter.formatEditUpdate(_deger('150'), _deger('1500'));

      expect(sonuc.text, '1.500');
      expect(sonuc.selection.baseOffset, 5);
    });

    test('rakam dışı karakterleri ve baştaki sıfırları atar', () {
      expect(formatter.formatEditUpdate(_deger(''), _deger('0015')).text, '15');
      expect(formatter.formatEditUpdate(_deger(''), _deger('1a5b0₺0')).text, '1.500');
    });

    test('hane sınırını aşan girişi kabul etmez', () {
      final eski = _deger('1.234.567');
      final sonuc = formatter.formatEditUpdate(eski, _deger('1.234.5678'));

      expect(sonuc, eski);
    });

    test('ortaya rakam eklenince imlecin sağındaki rakamlar korunur', () {
      // "1.500" → kullanıcı "1"den sonra "2" yazdı: "12.500", imleç 2'de.
      final sonuc = formatter.formatEditUpdate(_deger('1.500', 1), _deger('12.500', 2));

      expect(sonuc.text, '12.500');
      final sagdaki = sonuc.text.substring(sonuc.selection.baseOffset).replaceAll('.', '');
      expect(sagdaki, '500');
    });

    test('her şey silinince alan boşalır', () {
      expect(formatter.formatEditUpdate(_deger('5'), _deger('')).text, '');
    });
  });
}
