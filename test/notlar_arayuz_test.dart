import 'package:erzurum_kampus/notlar/bilesenler/not_bilgi_formu.dart';
import 'package:erzurum_kampus/notlar/bilesenler/not_karti.dart';
import 'package:erzurum_kampus/notlar/bilesenler/not_ortak.dart';
import 'package:erzurum_kampus/notlar/ders_notu.dart';
import 'package:erzurum_kampus/notlar/ekranlar/notlar_tanitim.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('Biçimler', () {
    test('fiyat binlik ayraçlı ve kuruşlu yazılır', () {
      expect(NotBicim.fiyat(150), '150 ₺');
      expect(NotBicim.fiyat(1250), '1.250 ₺');
      expect(NotBicim.fiyat(12.5), '12,50 ₺');
      expect(NotBicim.fiyat(12.999), '13 ₺');
      expect(NotBicim.fiyat(null), '');
    });

    test('büyük sayılar kısaltılır', () {
      expect(NotBicim.sayi(950), '950');
      expect(NotBicim.sayi(1000), '1B');
      expect(NotBicim.sayi(1200), '1,2B');
      expect(NotBicim.sayi(25000), '25B');
    });

    test('zaman göreli yazılır', () {
      final simdi = DateTime.now();
      expect(NotBicim.zaman(simdi), 'az önce');
      expect(NotBicim.zaman(simdi.subtract(const Duration(minutes: 5))), '5 dk önce');
      expect(NotBicim.zaman(simdi.subtract(const Duration(days: 1))), 'dün');
      expect(NotBicim.zaman(simdi.subtract(const Duration(days: 3))), '3 gün önce');
    });

    test('fiyat alanı biçimli metinden okunur ve sınırlanır', () {
      final b = NotBilgileri(fiyat: 1250);
      expect(b.fiyat.text, '1.250');
      expect(b.fiyatDegeri, 1250);
      expect(NotBilgileri.fiyatHatasi(b.fiyatDegeri), isNull);
      expect(NotBilgileri.fiyatHatasi(0), isNotNull);
      expect(NotBilgileri.fiyatHatasi(6000), isNotNull);
      expect(NotBilgileri.fiyatHatasi(null), 'Fiyat gir');
      b.dispose();
    });
  });

  group('Not kartı', () {
    DersNotu not({bool satilik = true, String durum = NotDurumu.yayinda}) => DersNotu(
          id: 'n1',
          userId: 'satici',
          userAd: 'Ayşe Yılmaz',
          baslik: 'Termodinamik vize özeti — bütün formüller ve çözümlü örnekler',
          ders: 'Termodinamik',
          donem: '3. Dönem',
          paylasim: satilik ? PaylasimTuru.satilik : PaylasimTuru.ucretsiz,
          fiyat: satilik ? 1250 : null,
          sayfaSayisi: 24,
          begeniSayisi: 1200,
          degerlendirmeOrt: 4.6,
          degerlendirmeSayisi: 8,
          talepSayisi: 2,
          durum: durum,
        );

    Future<void> kur(WidgetTester t, Widget w, {double olcek = 1}) => t.pumpWidget(MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(size: const Size(360, 800), textScaler: TextScaler.linear(olcek)),
            child: Scaffold(body: ListView(children: [w])),
          ),
        ));

    testWidgets('fiyat, puan, sayfa ve satıcı görünür', (t) async {
      await kur(t, NotKarti(not: not(), onTap: () {}));
      expect(find.text('1.250 ₺'), findsOneWidget);
      expect(find.text('4,6'), findsOneWidget);
      expect(find.text('1,2B'), findsOneWidget);
      expect(find.text('24 sf'), findsOneWidget);
      expect(find.text('Ayşe Yılmaz'), findsOneWidget);
      expect(find.text('SENİN NOTUN'), findsNothing);
    });

    testWidgets('sahibine kendi notu ve bekleyen talepler gösterilir', (t) async {
      await kur(t, NotKarti(not: not(), benimUid: 'satici', sahipGorunumu: true, onTap: () {}));
      expect(find.text('2 bekleyen talep'), findsOneWidget);
      expect(find.text('0 satış'), findsOneWidget);
    });

    testWidgets('yayından kaldırılan not işaretlenir, ücretsiz rozet çıkar', (t) async {
      await kur(t, NotKarti(not: not(satilik: false, durum: NotDurumu.kaldirildi), onTap: () {}));
      expect(find.text('YAYINDA DEĞİL'), findsOneWidget);
      expect(find.text('Ücretsiz'), findsOneWidget);
    });

    testWidgets('büyük yazı boyutunda taşma olmaz', (t) async {
      await kur(t, NotKarti(not: not(), benimUid: 'satici', onTap: () {}), olcek: 1.35);
      expect(t.takeException(), isNull);
    });
  });

  group('Tanıtım', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    testWidgets('ilk girişte bir kez açılır', (t) async {
      late BuildContext baglam;
      await t.pumpWidget(MaterialApp(
        home: Builder(builder: (c) {
          baglam = c;
          return const Scaffold();
        }),
      ));

      final ilk = NotlarTanitimi.gerekirseGoster(baglam);
      await t.pumpAndSettle();
      expect(find.text('Kampüsün ortak defteri'), findsOneWidget);

      // Sayfalar arasında ilerle, sonra atla.
      await t.tap(find.text('Devam'));
      await t.pumpAndSettle();
      expect(find.text('Ücretsiz ya da satılık'), findsOneWidget);
      await t.tap(find.text('Atla'));
      await t.pumpAndSettle();
      await ilk;
      expect(find.text('Ücretsiz ya da satılık'), findsNothing);

      // İkinci kez açılmaz.
      final ikinci = NotlarTanitimi.gerekirseGoster(baglam);
      await t.pumpAndSettle();
      await ikinci;
      expect(find.text('Kampüsün ortak defteri'), findsNothing);
    });
  });
}
