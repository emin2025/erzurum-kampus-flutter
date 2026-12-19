import 'package:erzurum_kampus/services/owner_name_extractor.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('OwnerNameExtractor.cikar — yapısal kanıt (otomatik doldurulabilir)', () {
    test('aynı satırdaki "Adı Soyadı:" etiketi', () {
      final adaylar = OwnerNameExtractor.cikar('Adı Soyadı: Nihat Doğan');

      expect(adaylar, hasLength(1));
      expect(adaylar.single.isim, 'Nihat Doğan');
      expect(adaylar.single.kaynak, IsimKaynagi.etiket);
      expect(adaylar.single.kesin, isTrue);
    });

    test('etiketten sonra gelen gürültü isme karışmaz', () {
      final adaylar = OwnerNameExtractor.cikar('Adı Soyadı: Nihat Doğan 2. Sınıf');

      expect(adaylar.first.isim, 'Nihat Doğan');
    });

    test('etiket bir satırda, isim alt satırda', () {
      final adaylar = OwnerNameExtractor.cikar('AD SOYAD\nNİHAT DOĞAN');

      expect(adaylar, hasLength(1), reason: 'aynı kişi tek kez listelenmeli');
      expect(adaylar.single.isim, 'Nihat Doğan');
      expect(adaylar.single.kesin, isTrue);
    });

    test('kimlik kartı ön yüzü (Soyadı / Adı alanları ayrı)', () {
      const kimlik = '''
TÜRKİYE CUMHURİYETİ KİMLİK KARTI
REPUBLIC OF TURKEY IDENTITY CARD
T.C. Kimlik No / TR Identity No
12345678901
Soyadı / Surname
DOĞAN
Adı / Given Name(s)
NİHAT
Doğum Tarihi / Date of Birth
01.01.2000
''';
      final adaylar = OwnerNameExtractor.cikar(kimlik);

      expect(adaylar, hasLength(1));
      expect(adaylar.single.isim, 'Nihat Doğan');
      expect(adaylar.single.kaynak, IsimKaynagi.kimlikKarti);
      expect(adaylar.single.kesin, isTrue);
    });

    test('kimlik kartı arka yüzü (MRZ satırı)', () {
      const mrz = 'I<TURA123456789<1234567890<<<\n'
          '0001015M3001012TUR<<<<<<<<<<<6\n'
          'DOGAN<<NIHAT<<<<<<<<<<<<<<<<<<<';
      final adaylar = OwnerNameExtractor.cikar(mrz);

      expect(adaylar, hasLength(1));
      // MRZ'de Türkçe harf yoktur: büyük I, noktalı i okunmalı ("Nıhat" değil).
      expect(adaylar.single.isim, 'Nihat Dogan');
      expect(adaylar.single.kaynak, IsimKaynagi.mrz);
      expect(adaylar.single.kesin, isTrue);
    });

    test('MRZ\'de ikinci ad', () {
      final adaylar = OwnerNameExtractor.cikar('YILMAZ<<AYSE<NUR<<<<<<<<<<<<<<');

      expect(adaylar.single.isim, 'Ayse Nur Yilmaz');
    });

    test('sürücü belgesi ("1. SOYAD" / "2. AD")', () {
      const ehliyet = '''
TÜRKİYE CUMHURİYETİ
SÜRÜCÜ BELGESİ
DRIVING LICENCE
1. DOĞAN
2. NİHAT
3. 01.01.2000 ERZURUM
4a. 01.01.2020
''';
      final adaylar = OwnerNameExtractor.cikar(ehliyet);

      expect(adaylar, hasLength(1));
      expect(adaylar.single.isim, 'Nihat Doğan');
      expect(adaylar.single.kaynak, IsimKaynagi.ehliyet);
    });
  });

  group('OwnerNameExtractor.cikar — tahminler yalnızca öneri', () {
    test('etiketsiz satır otomatik doldurulmaz (ör. kitaptaki yazar adı)', () {
      final adaylar = OwnerNameExtractor.cikar('Ahmet Ümit\nBEYOĞLU RAPSODİSİ');

      expect(adaylar, hasLength(1));
      expect(adaylar.single.isim, 'Ahmet Ümit');
      expect(adaylar.single.guven, IsimGuveni.orta);
      expect(adaylar.single.kesin, isFalse);
    });

    test('banka kartındaki ASCII isim düzgün yazılır', () {
      const kart = 'ZIRAAT BANKASI\n5355 1234 5678 9012\nNIHAT DOGAN\nVALID THRU 12/28';
      final adaylar = OwnerNameExtractor.cikar(kart);

      expect(adaylar, hasLength(1));
      expect(adaylar.single.isim, 'Nihat Dogan');
      expect(adaylar.single.kesin, isFalse);
    });

    test('kesin aday, tahminin önünde sıralanır', () {
      final adaylar = OwnerNameExtractor.cikar('Ahmet Yılmaz\nAdı Soyadı: Nihat Doğan');

      expect(adaylar.map((a) => a.isim), ['Nihat Doğan', 'Ahmet Yılmaz']);
      expect(adaylar.first.kesin, isTrue);
      expect(adaylar.last.kesin, isFalse);
    });
  });

  group('OwnerNameExtractor.cikar — isim olmayan metinler', () {
    test('boş metin', () {
      expect(OwnerNameExtractor.cikar(''), isEmpty);
      expect(OwnerNameExtractor.cikar('   \n  '), isEmpty);
    });

    test('marka ve ürün yazıları isim sanılmaz', () {
      expect(OwnerNameExtractor.cikar('SAMSUNG GALAXY\nMade in China'), isEmpty);
    });

    test('kurum adı isim sanılmaz', () {
      expect(
        OwnerNameExtractor.cikar('ERZURUM TEKNİK ÜNİVERSİTESİ\nÖĞRENCİ KİMLİK KARTI'),
        isEmpty,
      );
    });
  });

  group('OwnerNameExtractor.birlestir', () {
    test('aynı kişi tek kez; en yüksek güven ve Türkçe yazım korunur', () {
      final sonuc = OwnerNameExtractor.birlestir(const [
        IsimAdayi(isim: 'Nihat Dogan', guven: IsimGuveni.yuksek, kaynak: IsimKaynagi.mrz),
        IsimAdayi(isim: 'Nihat Doğan', guven: IsimGuveni.orta, kaynak: IsimKaynagi.satir),
      ]);

      expect(sonuc, hasLength(1));
      expect(sonuc.single.isim, 'Nihat Doğan');
      expect(sonuc.single.guven, IsimGuveni.yuksek);
      expect(sonuc.single.kaynak, IsimKaynagi.mrz);
    });

    test('eşit öncelikte bulunma sırası korunur', () {
      final sonuc = OwnerNameExtractor.birlestir(const [
        IsimAdayi(isim: 'Ahmet Yılmaz', guven: IsimGuveni.orta, kaynak: IsimKaynagi.satir),
        IsimAdayi(isim: 'Zeynep Kaya', guven: IsimGuveni.orta, kaynak: IsimKaynagi.satir),
        IsimAdayi(isim: 'Mehmet Demir', guven: IsimGuveni.orta, kaynak: IsimKaynagi.satir),
      ]);

      expect(sonuc.map((a) => a.isim), ['Ahmet Yılmaz', 'Zeynep Kaya', 'Mehmet Demir']);
    });

    test('en fazla 4 aday döner', () {
      final sonuc = OwnerNameExtractor.birlestir([
        for (final ad in ['Ali', 'Veli', 'Ayşe', 'Fatma', 'Zeynep', 'Mert'])
          IsimAdayi(isim: '$ad Yılmaz', guven: IsimGuveni.orta, kaynak: IsimKaynagi.satir),
      ]);

      expect(sonuc, hasLength(4));
    });
  });
}
