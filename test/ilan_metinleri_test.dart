import 'package:erzurum_kampus/core/ilan_metinleri.dart';
import 'package:erzurum_kampus/screens/Post.dart';
import 'package:flutter_test/flutter_test.dart';

Post _ilan(Map<String, dynamic> alanlar) => Post.fromMap(alanlar, 'test-ilan')!;

void main() {
  group('IlanMetinleri.fiyat', () {
    test('kayıtlı rakamı okunur fiyata çevirir', () {
      expect(IlanMetinleri.fiyat('1500'), '1.500 ₺');
      expect(IlanMetinleri.fiyat('1.500'), '1.500 ₺');
      expect(IlanMetinleri.fiyat('250.50'), '251 ₺');
      expect(IlanMetinleri.fiyat('750'), '750 ₺');
    });

    test('fiyat yoksa null döner', () {
      expect(IlanMetinleri.fiyat(null), isNull);
      expect(IlanMetinleri.fiyat(''), isNull);
      expect(IlanMetinleri.fiyat('-'), isNull);
    });

    test('okunamayan eski kayıtlar olduğu gibi gösterilir', () {
      expect(IlanMetinleri.fiyat('Pazarlıklı'), 'Pazarlıklı');
      expect(IlanMetinleri.fiyat('1500-2000'), '1500-2000 ₺');
    });
  });

  group('IlanMetinleri.maskeliIsim', () {
    test('soyadın yalnızca baş harfi görünür', () {
      expect(IlanMetinleri.maskeliIsim('Nihat Doğan'), 'Nihat D.');
      expect(IlanMetinleri.maskeliIsim('Ayşe Nur Yılmaz'), 'Ayşe Nur Y.');
    });

    test('yazım biçimi ne olursa olsun düzgün gösterilir', () {
      expect(IlanMetinleri.maskeliIsim('NİHAT DOĞAN'), 'Nihat D.');
      expect(IlanMetinleri.maskeliIsim('şule öz'), 'Şule Ö.');
      expect(IlanMetinleri.maskeliIsim('NIHAT DOGAN'), 'Nihat D.', reason: 'Türkçe harfsiz kaynak');
    });

    test('tek kelime ya da boş isim', () {
      expect(IlanMetinleri.maskeliIsim('Ali'), 'Ali');
      expect(IlanMetinleri.maskeliIsim(''), '');
      expect(IlanMetinleri.maskeliIsim(null), '');
    });
  });

  group('IlanMetinleri.ilkMesaj', () {
    test('bulunan eşyada sahibin ağzından yazar', () {
      final ilan = _ilan({'paylasimTuru': 'Kayıp Eşya', 'kayipTuru': 'buldum'});
      expect(IlanMetinleri.ilkMesaj(ilan), contains('bu eşya benim'));
    });

    test('kaybolan eşyada görenin ağzından yazar', () {
      final ilan = _ilan({'paylasimTuru': 'Kayıp Eşya', 'kayipTuru': 'kaybettim'});
      expect(IlanMetinleri.ilkMesaj(ilan), contains('gördüm'));
    });

    test('bağışta eşyanın durup durmadığını sorar', () {
      final ilan = _ilan({'paylasimTuru': 'Bağış'});
      expect(IlanMetinleri.ilkMesaj(ilan), contains('duruyor mu'));
    });

    test('ikinci elde ve yönü bilinmeyen eski kayıp ilanında hazır mesaj yok', () {
      expect(IlanMetinleri.ilkMesaj(_ilan({'paylasimTuru': 'İkinci El Eşya'})), isNull);
      expect(IlanMetinleri.ilkMesaj(_ilan({'paylasimTuru': 'Kayıp Eşya'})), isNull);
    });
  });

  group('Sohbetteki ilan kartı', () {
    test('fiyat türe göre yazılır', () {
      expect(IlanMetinleri.sohbetFiyati(_ilan({'paylasimTuru': 'Bağış', 'fiyat': '-'})), 'Ücretsiz');
      expect(IlanMetinleri.sohbetFiyati(_ilan({'paylasimTuru': 'Kayıp Eşya', 'fiyat': '-'})), isNull);
      expect(
        IlanMetinleri.sohbetFiyati(_ilan({'paylasimTuru': 'İkinci El Eşya', 'fiyat': '1500'})),
        '1.500 ₺',
      );
    });

    test('kapak görseli ilk fotoğraftır', () {
      final ilan = _ilan({
        'paylasimTuru': 'İkinci El Eşya',
        'resimler': ['https://ornek/1.jpg', 'https://ornek/2.jpg'],
      });
      expect(IlanMetinleri.kapakResmi(ilan), 'https://ornek/1.jpg');
      expect(IlanMetinleri.kapakResmi(_ilan({'paylasimTuru': 'Bağış'})), isNull);
    });
  });
}
