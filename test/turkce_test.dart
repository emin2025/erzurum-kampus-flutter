import 'package:erzurum_kampus/core/turkce.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Turkce.kucuk / buyuk', () {
    test('İ ve I harflerini Türkçe kuralıyla çevirir', () {
      expect(Turkce.kucuk('İSTANBUL'), 'istanbul');
      expect(Turkce.kucuk('IŞIK'), 'ışık');
      expect(Turkce.buyuk('istanbul'), 'İSTANBUL');
      expect(Turkce.buyuk('ışık'), 'IŞIK');
    });

    test('küçültürken görünmez birleşik nokta üretmez', () {
      // Dart'ın kendi toLowerCase'i 'İ' için iki karakter ('i' + U+0307) üretir.
      expect(Turkce.kucuk('İ'), 'i');
      expect(Turkce.kucuk('İ').length, 1);
    });

    test('Türkçe harf algılama', () {
      expect(Turkce.turkceHarfVar('Doğan'), isTrue);
      expect(Turkce.turkceHarfVar('DOGAN'), isFalse);
    });
  });

  group('Turkce.sadelestir', () {
    test('boşlukları tekilleştirir ve kırpar', () {
      expect(Turkce.sadelestir('  Nihat   Doğan '), 'Nihat Doğan');
      expect(Turkce.sadelestir('\tAyşe\n Nur '), 'Ayşe Nur');
      expect(Turkce.sadelestir('   '), '');
    });
  });

  group('Turkce.isimFormatla', () {
    test('büyük ya da küçük harfle yazılmış ismi düzgün yazar', () {
      expect(Turkce.isimFormatla('NİHAT DOĞAN'), 'Nihat Doğan');
      expect(Turkce.isimFormatla('nihat doğan'), 'Nihat Doğan');
      expect(Turkce.isimFormatla('  nİhAt   DOĞAN '), 'Nihat Doğan');
    });

    test('Türkçe kaynakta büyük I, noktasız ı olur', () {
      expect(Turkce.isimFormatla('IŞIK YILMAZ'), 'Işık Yılmaz');
    });

    test('ASCII kaynakta (banka kartı) büyük I, noktalı i olur', () {
      expect(Turkce.isimFormatla('NIHAT DOGAN', asciiKaynak: true), 'Nihat Dogan');
    });

    test('tireli isimlerde her parça büyük harfle başlar', () {
      expect(Turkce.isimFormatla('AYŞE-NUR YILMAZ'), 'Ayşe-Nur Yılmaz');
    });

    test('boş metin boş döner', () {
      expect(Turkce.isimFormatla('   '), '');
    });
  });

  group('Turkce.aramaAnahtari', () {
    test('aynı kişinin farklı yazımları aynı anahtara çıkar', () {
      const beklenen = 'nihat dogan';
      expect(Turkce.aramaAnahtari('Nihat DOĞAN'), beklenen);
      expect(Turkce.aramaAnahtari('NİHAT DOĞAN'), beklenen);
      expect(Turkce.aramaAnahtari('nihat dogan'), beklenen);
      expect(Turkce.aramaAnahtari('  Nihat   Doğan '), beklenen);
    });

    test('Türkçe harfler ASCII karşılığına iner', () {
      expect(Turkce.aramaAnahtari('IŞIK'), 'isik');
      expect(Turkce.aramaAnahtari('Çağrı Gümüş Öztürk'), 'cagri gumus ozturk');
    });

    test('noktalama ve tire boşluğa dönüşür', () {
      expect(Turkce.aramaAnahtari('  Ayşe-Nur '), 'ayse nur');
      expect(Turkce.aramaAnahtari('Ali, Veli.'), 'ali veli');
    });

    test('birleşik aksan işaretleri atılır', () {
      expect(Turkce.aramaAnahtari('i̇stanbul'), 'istanbul');
    });

    test('boş metin boş anahtar verir', () {
      expect(Turkce.aramaAnahtari(''), '');
      expect(Turkce.aramaAnahtari(' .,- '), '');
    });
  });
}
