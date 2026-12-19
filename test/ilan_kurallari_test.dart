import 'package:erzurum_kampus/core/ilan_kurallari.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Alan doğrulamaları', () {
    test('konum', () {
      expect(IlanKurallari.konumHatasi(''), isNotNull);
      expect(IlanKurallari.konumHatasi('ab'), isNotNull);
      expect(IlanKurallari.konumHatasi('ETÜ Kütüphane'), isNull);
      expect(IlanKurallari.konumHatasi('  a   b '), isNull, reason: 'boşluklar sadeleşince "a b" kalır');
      expect(IlanKurallari.konumHatasi('x' * 81), isNotNull);
    });

    test('açıklama', () {
      expect(IlanKurallari.aciklamaHatasi('   '), isNotNull);
      expect(IlanKurallari.aciklamaHatasi('kısa'), isNotNull);
      expect(IlanKurallari.aciklamaHatasi('Temiz kullanılmış bir laptop.'), isNull);
      expect(IlanKurallari.aciklamaHatasi('a' * 351), isNotNull);
    });

    test('fiyat biçimli metinden okunur ve sınırları korunur', () {
      expect(IlanKurallari.fiyatHatasi(''), isNotNull);
      expect(IlanKurallari.fiyatHatasi('0'), isNotNull);
      expect(IlanKurallari.fiyatHatasi('1.500'), isNull);
      expect(IlanKurallari.fiyatHatasi('1.000.000'), isNull);
      expect(IlanKurallari.fiyatHatasi('1.000.001'), isNotNull);
    });

    test('eşya sahibinin adı isteğe bağlıdır ama yazılırsa düzgün olmalı', () {
      expect(IlanKurallari.sahipAdiHatasi(''), isNull, reason: 'boş bırakılabilir');
      expect(IlanKurallari.sahipAdiHatasi('Nihat Doğan'), isNull);
      expect(IlanKurallari.sahipAdiHatasi("Ayşe-Nur O'Brien"), isNull);
      expect(IlanKurallari.sahipAdiHatasi('Nihat123'), isNotNull);
      expect(IlanKurallari.sahipAdiHatasi('a'), isNotNull);
      expect(IlanKurallari.sahipAdiHatasi('a' * 51), isNotNull);
    });
  });

  group('Fiyat dönüştürücüleri', () {
    test('fiyatSayi yalnızca rakamları okur', () {
      expect(IlanKurallari.fiyatSayi('1.500'), 1500);
      expect(IlanKurallari.fiyatSayi('1 500 ₺'), 1500);
      expect(IlanKurallari.fiyatSayi('abc'), isNull);
      expect(IlanKurallari.fiyatSayi('1234567890'), isNull, reason: 'taşma önlenir');
    });

    test('kayitliFiyatiOku eski kayıtları tam TL\'ye çevirir', () {
      expect(IlanKurallari.kayitliFiyatiOku('1500'), 1500);
      expect(IlanKurallari.kayitliFiyatiOku('1.500'), 1500);
      expect(IlanKurallari.kayitliFiyatiOku('12.000.000'), 12000000);
      expect(IlanKurallari.kayitliFiyatiOku('250.50'), 251);
      expect(IlanKurallari.kayitliFiyatiOku('250,50'), 251);
      expect(IlanKurallari.kayitliFiyatiOku('₺1500'), 1500);
      expect(IlanKurallari.kayitliFiyatiOku('1500 TL'), 1500);
      expect(IlanKurallari.kayitliFiyatiOku('-'), isNull);
      expect(IlanKurallari.kayitliFiyatiOku(''), isNull);
      expect(IlanKurallari.kayitliFiyatiOku(null), isNull);
      expect(IlanKurallari.kayitliFiyatiOku('Pazarlıklı'), isNull);
    });
  });

  group('Etiketler', () {
    test('temizlenir, küçültülür ve tekrarlar atılır', () {
      expect(
        IlanKurallari.etiketleriAyikla('#Samsung, laptop , ,Oyun   Konsolu, samsung'),
        ['samsung', 'laptop', 'oyun konsolu'],
      );
    });

    test('Türkçe büyük harfler doğru küçülür', () {
      expect(IlanKurallari.etiketleriAyikla('İPHONE, IŞIKLI'), ['iphone', 'ışıklı']);
    });

    test('en fazla 10 etiket ve etiket başına 24 karakter', () {
      final cok = List.generate(12, (i) => 'etiket$i').join(',');
      expect(IlanKurallari.etiketleriAyikla(cok), hasLength(IlanKurallari.etiketEnFazla));

      final uzun = IlanKurallari.etiketleriAyikla('a' * 40).single;
      expect(uzun.length, IlanKurallari.etiketUzunlukEnFazla);
    });
  });
}
