import 'package:erzurum_kampus/core/hassas_veri.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('gizleme modu', () {
    GizlemeModu mod(String? kategori, String? alt, {bool kayip = true}) =>
        HassasVeri.mod(kayip: kayip, kategori: kategori, altKategori: alt);

    test('ikinci el ve bağışta hiçbir şey yapılmaz', () {
      expect(mod('Kimlik / Kart', 'Banka Kartı', kayip: false), GizlemeModu.yok);
    });

    test('kimlik, banka kartı, ehliyet ve diğer kartlar tam gizlenir', () {
      for (final alt in ['Banka Kartı', 'Kimlik / Pasaport', 'Ehliyet', 'Diğer', null]) {
        expect(mod('Kimlik / Kart', alt), GizlemeModu.tam, reason: '$alt');
      }
    });

    test('öğrenci kartı ve diğer kategoriler olduğu gibi kalır (yalnızca güvenlik ağı)', () {
      expect(mod('Kimlik / Kart', 'Öğrenci Kartı'), GizlemeModu.guvenlik);
      expect(mod('Cüzdan', null), GizlemeModu.guvenlik);
      expect(mod(null, null), GizlemeModu.guvenlik);
    });
  });

  group('T.C. kimlik no', () {
    test('geçerli numaralar', () {
      expect(HassasVeri.tcKimlikNoGecerli('10000000146'), isTrue);
      expect(HassasVeri.tcKimlikNoGecerli('12345678950'), isTrue);
    });

    test('geçersiz numaralar', () {
      expect(HassasVeri.tcKimlikNoGecerli('12345678901'), isFalse);
      expect(HassasVeri.tcKimlikNoGecerli('02345678950'), isFalse); // 0 ile başlayamaz
      expect(HassasVeri.tcKimlikNoGecerli('20190101001'), isFalse); // öğrenci no
      expect(HassasVeri.tcKimlikNoGecerli('1234567895'), isFalse);
    });
  });

  group('Luhn', () {
    test('kart numaraları', () {
      expect(HassasVeri.luhnGecerli('4111111111111111'), isTrue);
      expect(HassasVeri.luhnGecerli('5500000000000004'), isTrue);
      expect(HassasVeri.luhnGecerli('4111111111111112'), isFalse);
      expect(HassasVeri.luhnGecerli('0000000000000'), isFalse);
    });
  });

  group('hassas satır', () {
    test('kimlik no, kart no, IBAN ve telefon gizlenir', () {
      for (final satir in [
        'T.C. Kimlik No 12345678950',
        '4111 1111 1111 1111',
        '5500-0000-0000-0004',
        '4111 1111 1111 1112', // Luhn tutmasa da 4'lü gruplar kart numarasıdır
        'TR33 0006 1005 1978 6457 8413 26',
        'Tel: 0555 123 45 67',
        '+90 555 123 45 67',
        '555 123 45 67',
      ]) {
        expect(HassasVeri.hassasSatir(satir), isTrue, reason: satir);
      }
    });

    test('MRZ satırları gizlenir (OCR "<" yerine « ya da K okusa da)', () {
      for (final satir in [
        'I<TURA12B34567<12345678950<<<',
        '9001017M3001017TUR<<<<<<<<<<<4',
        'DOGAN<<NIHAT<<<<<<<<<<<<<<<<<<',
        'DOGAN«NIHAT',
        'IKTURA12B345678K12345678950KKK',
      ]) {
        expect(HassasVeri.hassasSatir(satir), isTrue, reason: satir);
      }
    });

    test('sıradan yazılar olduğu gibi kalır', () {
      for (final satir in [
        'ETÜ Mühendislik Fakültesi',
        'Doğum Tarihi 01.01.2000',
        'Son Kullanma 12/27',
        'Öğrenci No: 190101001',
        'Öğrenci No: 20190101001',
        'NİHAT DOĞAN',
        '2023-2024 Güz Dönemi',
      ]) {
        expect(HassasVeri.hassasSatir(satir), isFalse, reason: satir);
      }
    });
  });

  group('isim penceresi', () {
    final parcalar = HassasVeri.isimParcalari(['Nihat Doğan', null, '']);

    test('isim parçalara ayrılır', () {
      expect(parcalar, {'nihat', 'dogan'});
      expect(HassasVeri.isimParcalari(['Ayşe-Nur K.']), {'ayse', 'nur'});
    });

    test('kartta yazdığı her biçimde eşleşir', () {
      for (final yazi in ['DOĞAN', 'Doğan', 'DOGAN,', 'NİHAT', 'NIHAT', 'NlHAT']) {
        expect(HassasVeri.isimParcasi(yazi, parcalar), isTrue, reason: yazi);
      }
    });

    test('isim dışındaki kelimeler ve numaralar eşleşmez', () {
      for (final yazi in ['Soyadı', 'Surname', 'DOGAN<<NIHAT', '12345', 'N1HAT', 'DOĞANLAR', 'TC']) {
        expect(HassasVeri.isimParcasi(yazi, parcalar), isFalse, reason: yazi);
      }
      expect(HassasVeri.isimParcasi('DOĞAN', const {}), isFalse);
    });

    test('kısa isimlerde harf hatası tolere edilmez', () {
      final ali = HassasVeri.isimParcalari(['Ali Can']);
      expect(HassasVeri.isimParcasi('ALİ', ali), isTrue);
      expect(HassasVeri.isimParcasi('ALE', ali), isFalse);
    });
  });

  group('kart türü', () {
    test('öğrenci kartı (üzerinde "kimlik kartı" yazsa da)', () {
      expect(HassasVeri.kartTuru('T.C. ATATÜRK ÜNİVERSİTESİ\nÖĞRENCİ KİMLİK KARTI\nNİHAT DOĞAN'),
          KartTuru.ogrenci);
    });

    test('kimlik, pasaport ve ehliyet', () {
      expect(HassasVeri.kartTuru('TÜRKİYE CUMHURİYETİ KİMLİK KARTI\nREPUBLIC OF TÜRKİYE IDENTITY CARD'),
          KartTuru.kimlik);
      expect(HassasVeri.kartTuru('I<TURA12B34567<12345678950<<<'), KartTuru.kimlik);
      expect(HassasVeri.kartTuru('PASAPORT / PASSPORT'), KartTuru.kimlik);
      expect(HassasVeri.kartTuru('SÜRÜCÜ BELGESİ\nDRIVING LICENCE\n1. DOĞAN'), KartTuru.ehliyet);
    });

    test('banka kartı (numaradan ya da markadan)', () {
      expect(HassasVeri.kartTuru('ZİRAAT BANKASI\n4111 1111 1111 1111\nNIHAT DOGAN'), KartTuru.banka);
      expect(HassasVeri.kartTuru('VISA\nDEBIT\nNIHAT DOGAN'), KartTuru.banka);
    });

    test('kart olmayan yazılar', () {
      expect(HassasVeri.kartTuru('Suç ve Ceza\nDostoyevski'), isNull);
      expect(HassasVeri.kartTuru(''), isNull);
    });

    test('her kart türünün bir alt kategorisi var', () {
      for (final tur in KartTuru.values) {
        expect(HassasVeri.altKategori(tur), isNotEmpty);
      }
    });
  });
}
