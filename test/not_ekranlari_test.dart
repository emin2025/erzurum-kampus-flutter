import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:erzurum_kampus/notlar/bilesenler/not_ortak.dart';
import 'package:erzurum_kampus/notlar/ekranlar/not_detay_ekrani.dart';
import 'package:erzurum_kampus/notlar/ekranlar/not_duzenle_ekrani.dart';
import 'package:erzurum_kampus/notlar/ekranlar/not_paylas_ekrani.dart';
import 'package:erzurum_kampus/notlar/ekranlar/not_talepleri_ekrani.dart';
import 'package:erzurum_kampus/notlar/ekranlar/notlar_ekrani.dart';
import 'package:erzurum_kampus/notlar/ekranlar/notlar_tanitim.dart';
import 'package:erzurum_kampus/notlar/ekranlar/notlarim_ekrani.dart';
import 'package:erzurum_kampus/notlar/not_servisi.dart';
import 'package:erzurum_kampus/screens/notes/NoteRequestFeedScreen.dart';
import 'package:erzurum_kampus/screens/notes/NoteRequestScreen.dart';
import 'package:erzurum_kampus/screens/notes/NoteRequestService.dart';
import 'package:erzurum_kampus/widgets/app_buttons.dart';
import 'package:erzurum_kampus/widgets/kampus_ipucu.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';

import 'yardimci/ekran.dart';

void main() {
  late ResimSunucusu resim;
  late Directory klasor;
  late List<String> sayfalar;
  late FakeFirebaseFirestore db;
  late int istek;
  final simdi = DateTime.now();

  setUpAll(() async {
    resim = await ResimSunucusu.ac();
    klasor = Directory.systemTemp.createTempSync('not_ekranlari');
    sayfalar = [
      for (var i = 0; i < 4; i++)
        () {
          final r = img.Image(width: 420, height: 594);
          img.fill(r, color: img.ColorRgb8(252, 250, 244));
          for (var y = 60; y < 540; y += 34) {
            img.fillRect(
              r,
              x1: 40,
              y1: y,
              x2: 380 - (y * (i + 3)) % 140,
              y2: y + 8,
              color: img.ColorRgb8(90, 96 + i * 20, 150),
            );
          }
          final yol = '${klasor.path}/s$i.jpg';
          File(yol).writeAsBytesSync(img.encodeJpg(r));
          return yol;
        }(),
    ];
  });
  tearDownAll(() async {
    await resim.kapat();
    klasor.deleteSync(recursive: true);
  });

  Future<void> kullaniciOl(String uid) async {
    final auth = MockFirebaseAuth(
      signedIn: true,
      mockUser: MockUser(uid: uid, email: '$uid@ornek.edu.tr'),
    );
    NotServisi.testServisi = NotServisi(db: db, auth: auth);
    NoteRequestService.testServisi = NoteRequestService(db: db, auth: auth);
  }

  Timestamp once(Duration d) => Timestamp.fromDate(simdi.subtract(d));

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    eklentileriSustur();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/image_picker'),
          (cagri) async => switch (cagri.method) {
            'pickMultiImage' => sayfalar,
            'pickImage' => sayfalar.first,
            _ => null,
          },
        );
    db = FakeFirebaseFirestore();
    await kullaniciOl('ali');
    // Tanıtım ayrı testte açılır.
    await KapatilanIpuclari.yukle();
    await KapatilanIpuclari.kapat(NotlarTanitimi.anahtar);

    await db.doc('users/ali').set({
      'ad': 'Ali',
      'soyad': 'Kaya',
      'bolum': 'Bilgisayar Mühendisliği',
      'universite': 'Erzurum Teknik Üniversitesi',
    });
    await db.doc('users/bora').set({
      'ad': 'Bora',
      'soyad': 'Şimşek',
      'bolum': 'Hukuk',
      'degerlendirmeOrt': 4.6,
      'degerlendirmeSayisi': 12,
    });

    Future<void> not(String id, Map<String, dynamic> d) =>
        db.doc('notes/$id').set({
          'userId': 'bora',
          'userAd': 'Bora Şimşek',
          'userPhotoUrl': '',
          'universite': 'Atatürk Üniversitesi',
          'bolum': 'Bilgisayar Mühendisliği',
          'notTuru': 'pdf',
          'paylasimTuru': 'bagis',
          'durum': 'yayinda',
          ...d,
        });

    await not('n1', {
      'baslik': 'Veri Yapıları Final Özeti',
      'ders': 'Veri Yapıları',
      'aciklama':
          'Ağaçlar, yığınlar ve çizgeler; geçen yılın soruları '
          'çözümleriyle birlikte.',
      'donem': '2. Sınıf Güz',
      'etiketler': ['final', 'özet', 'çıkmış soru'],
      'paylasimTuru': 'satis',
      'fiyat': 120,
      'sayfaSayisi': 34,
      'previewResimler': [
        resim.url('E9E4D8', 420, 594),
        resim.url('D8E2E9', 420, 594),
      ],
      'kapakResmiUrl': resim.url('6366F1', 420, 594),
      'degerlendirmeOrt': 4.7,
      'degerlendirmeSayisi': 9,
      'satisSayisi': 9,
      'talepSayisi': 2,
      'begeniSayisi': 41,
      'timestamp': once(const Duration(hours: 2)),
    });
    await not('n2', {
      'baslik': 'Fizik I Laboratuvar Föyü',
      'ders': 'Fizik I',
      'sayfaSayisi': 12,
      'dosyaUrl': 'https://ornek.test/not.pdf',
      'indirmeSayisi': 230,
      'begeniSayisi': 18,
      'timestamp': once(const Duration(days: 1)),
    });
    await not('n3', {
      'userId': 'ali',
      'userAd': 'Ali Kaya',
      'baslik': 'Lineer Cebir Defteri',
      'ders': 'Lineer Cebir',
      'notTuru': 'metin',
      'paylasimTuru': 'satis',
      'fiyat': 75.5,
      'resimler': [resim.url('EFEAD9', 420, 594)],
      'kilitliResimSayisi': 11,
      'talepSayisi': 2,
      'satisSayisi': 1,
      'timestamp': once(const Duration(days: 3)),
    });
    await not('n4', {
      'baslik': 'Anayasa Hukuku Ders Notu',
      'ders': 'Anayasa Hukuku',
      'bolum': 'Hukuk',
      'notTuru': 'metin',
      'resimler': [
        for (final r in ['EFEAD9', 'E3EDE4', 'E9E1EF']) resim.url(r, 420, 594),
      ],
      'timestamp': once(const Duration(days: 9)),
    });
    await not('n5', {
      'userId': 'ali',
      'userAd': 'Ali Kaya',
      'baslik': 'Olasılık Vize Soruları',
      'ders': 'Olasılık',
      'durum': 'kaldirildi',
      'timestamp': once(const Duration(days: 20)),
    });

    for (final (id, ad, durum, mesaj, saat) in [
      ('bora', 'Bora Şimşek', 'bekliyor', 'Ödemeyi bugün atabilirim.', 1),
      ('cem', 'Cem Aslan', 'bekliyor', '', 5),
      ('deniz', 'Deniz Yurt', 'onaylandi', '', 30),
    ]) {
      await db.doc('notes/n3/talepler/$id').set({
        'durum': durum,
        'userAd': ad,
        'userPhotoUrl': '',
        'mesaj': mesaj,
        'timestamp': once(Duration(hours: saat)),
      });
    }
    await db.doc('notes/n1/degerlendirmeler/cem').set({
      'yildiz': 5,
      'yorum': 'Çok düzenli hazırlanmış, sınavda birebir işime yaradı.',
      'buyerAd': 'Cem Aslan',
      'timestamp': once(const Duration(days: 2)),
    });
    await db.doc('notes/n1/degerlendirmeler/deniz').set({
      'yildiz': 4,
      'yorum': '',
      'buyerAd': 'Deniz Yurt',
      'timestamp': once(const Duration(days: 6)),
    });
    for (final (id, durum) in [('n1', 'bekliyor'), ('x9', 'reddedildi')]) {
      await db.doc('users/ali/notTaleplerim/$id').set({
        'durum': durum,
        'baslik': id == 'n1' ? 'Veri Yapıları Final Özeti' : 'Kimya Özeti',
        'ders': id == 'n1' ? 'Veri Yapıları' : 'Kimya',
        'notTuru': 'pdf',
        'fiyat': 120,
        'saticiUid': 'bora',
        'saticiAd': 'Bora Şimşek',
        'guncelleme': once(const Duration(hours: 3)),
      });
    }
    for (final (i, uid, ad, ders, sinav, durum) in [
      (0, 'bora', 'Bora Şimşek', 'Diferansiyel Denklemler', 'Vize', 0),
      (1, 'ali', 'Ali Kaya', 'İşletim Sistemleri', 'Final', 0),
      (2, 'ali', 'Ali Kaya', 'Veri Yapıları', 'Genel', 1),
    ]) {
      await db.doc('noteRequests/i$i').set({
        'userId': uid,
        'userAd': ad,
        'dersAdi': ders,
        'bolum': 'Bilgisayar Mühendisliği',
        'sinavTipi': sinav,
        'aciklama': i == 0 ? 'Çözümlü soru olursa çok iyi olur.' : '',
        'durum': durum == 1 ? 'karsilandi' : 'bekliyor',
        if (durum == 1) ...{
          'karsilayanUserId': 'bora',
          'karsilayanNoteId': 'n1',
          'karsilayanPaylasimTuru': 'satis',
          'karsilayanBaslik': 'Veri Yapıları Final Özeti',
          'karsilayanFiyat': 120,
        },
        'timestamp': once(Duration(hours: i * 7 + 1)),
      });
    }
    istek = (await db.collection('noteRequests').get()).docs.length;
  });

  tearDown(() {
    NotServisi.testServisi = null;
    NoteRequestService.testServisi = null;
  });

  /// Alt çubuktaki düğme bir satırlık kalmalı (bir ara ekranı kaplıyordu).
  void altDugmeler(WidgetTester tester) {
    final dugmeler = find.byWidgetPredicate(
      (w) => w is NotButonu || w is PrimaryButton,
    );
    expect(dugmeler, findsWidgets);
    for (final d in dugmeler.evaluate()) {
      expect(d.size!.height, inInclusiveRange(44, 72));
    }
  }

  for (final koyu in [false, true]) {
    final ek = koyu ? '_koyu' : '';

    testWidgets('not listesi$ek', (tester) async {
      final e = Ekran(tester);
      await e.kur(const NotlarEkrani(), koyu: koyu);
      await e.resimler();
      expect(find.text('Veri Yapıları Final Özeti'), findsOneWidget);
      expect(find.text('Olasılık Vize Soruları'), findsNothing);
      await e.goruntu('not_liste$ek');
      await e.kapat();
    });

    testWidgets('satılık not, alıcı gözüyle$ek', (tester) async {
      final e = Ekran(tester);
      await e.kur(const NotDetayEkrani(notId: 'n1'), koyu: koyu);
      await e.resimler();
      expect(find.text('Veri Yapıları Final Özeti'), findsWidgets);
      altDugmeler(tester);
      await e.goruntu('not_detay_satilik$ek');
      await tester.drag(
        find.byType(CustomScrollView).first,
        const Offset(0, -620),
      );
      await e.resimler(3);
      await e.goruntu('not_detay_satilik_alt$ek');
      await e.kapat();
    });

    testWidgets('ücretsiz fotoğraf notu$ek', (tester) async {
      final e = Ekran(tester);
      await e.kur(const NotDetayEkrani(notId: 'n4'), koyu: koyu);
      await e.resimler();
      await e.goruntu('not_detay_ucretsiz$ek');
      await e.kapat();
    });

    testWidgets('kendi notum ve talepleri$ek', (tester) async {
      final e = Ekran(tester);
      await e.kur(const NotDetayEkrani(notId: 'n3'), koyu: koyu);
      await e.resimler();
      await e.goruntu('not_detay_kendi$ek');
      await e.kur(const NotTalepleriEkrani(notId: 'n3'), koyu: koyu);
      await e.resimler(3);
      expect(find.text('Cem Aslan'), findsOneWidget);
      await e.goruntu('not_talepleri$ek');
      await e.kapat();
    });

    testWidgets('notlarım: üç sekme$ek', (tester) async {
      final e = Ekran(tester);
      for (var i = 0; i < 3; i++) {
        await e.kur(
          NotlarimEkrani(key: ValueKey(i), baslangic: i),
          koyu: koyu,
        );
        await e.resimler(3);
        await e.goruntu('notlarim_$i$ek');
      }
      await e.kapat();
    });

    testWidgets('not istekleri$ek', (tester) async {
      final e = Ekran(tester);
      for (var i = 0; i < 3; i++) {
        await e.kur(
          NoteRequestFeedScreen(key: ValueKey(i), baslangic: i),
          koyu: koyu,
        );
        await e.bekle();
        await e.goruntu('istekler_$i$ek');
      }
      await e.kur(const NoteRequestScreen(ders: 'Termodinamik'), koyu: koyu);
      await e.bekle();
      expect(find.text('Termodinamik'), findsOneWidget);
      altDugmeler(tester);
      await e.goruntu('istek_ac$ek');
      await e.kapat();
    });

    testWidgets('not düzenleme$ek', (tester) async {
      final e = Ekran(tester);
      final not = await NotServisi.instance.notuGetir('n1');
      await e.kur(NotDuzenleEkrani(not: not!), koyu: koyu);
      await e.bekle();
      altDugmeler(tester);
      await e.goruntu('not_duzenle$ek');
      await e.kapat();
    });

    testWidgets('not paylaşma adımları$ek', (tester) async {
      final e = Ekran(tester);
      await e.kur(const NotPaylasEkrani(), koyu: koyu);
      await e.bekle();
      altDugmeler(tester);
      await e.goruntu('paylas_1$ek');
      await tester.tap(find.text('Fotoğraf'));
      await tester.ensureVisible(find.text('Satılık'));
      await tester.tap(find.text('Satılık'));
      await e.bekle();
      await e.goruntu('paylas_1_satilik$ek');
      await tester.tap(find.text('Devam'));
      await e.bekle();
      await e.goruntu('paylas_2_bos$ek');
      await tester.tap(find.text('Galeriden'));
      await e.resimler();
      await e.goruntu('paylas_2$ek');
      await tester.tap(find.text('Devam'));
      await e.bekle();
      await e.goruntu('paylas_3$ek');
      await tester.tap(find.text('Devam'));
      await e.bekle();
      await e.goruntu('paylas_3_hata$ek');
      await e.kapat();
    });

    testWidgets('tanıtım ve rehber$ek', (tester) async {
      final e = Ekran(tester);
      await e.kur(const NotlarRehberiEkrani(), koyu: koyu);
      await e.goruntu('rehber$ek');
      NotlarTanitimi.goster(e.gezgin.currentContext!).ignore();
      await e.bekle();
      for (var i = 0; i < 3; i++) {
        await e.goruntu('tanitim_$i$ek');
        final devam = find.text('Devam');
        if (devam.evaluate().isEmpty) break;
        await tester.tap(devam);
        await e.bekle(16);
      }
      await e.kapat();
    });
  }

  testWidgets('boş durumlar', (tester) async {
    db = FakeFirebaseFirestore();
    await kullaniciOl('zeynep');
    final e = Ekran(tester);
    for (final (ad, sayfa) in <(String, Widget)>[
      ('bos_liste', const NotlarEkrani()),
      ('bos_notlarim', const NotlarimEkrani()),
      ('bos_istekler', const NoteRequestFeedScreen()),
      ('bos_detay', const NotDetayEkrani(notId: 'yok')),
    ]) {
      await e.kur(sayfa);
      await e.bekle();
      await e.goruntu(ad);
    }
    await e.kapat();
  });

  final dar = <String, Widget Function()>{
    'liste': () => const NotlarEkrani(),
    'detay': () => const NotDetayEkrani(notId: 'n1'),
    'detay_kendi': () => const NotDetayEkrani(notId: 'n3'),
    'talepler': () => const NotTalepleriEkrani(notId: 'n3'),
    'notlarim_0': () => const NotlarimEkrani(),
    'notlarim_2': () => const NotlarimEkrani(baslangic: 2),
    'istekler': () => const NoteRequestFeedScreen(),
    'istek_ac': () => const NoteRequestScreen(),
    'paylas': () => const NotPaylasEkrani(),
    'rehber': () => const NotlarRehberiEkrani(),
  };
  for (final MapEntry(key: ad, value: sayfa) in dar.entries) {
    testWidgets('dar ekran ve büyük yazı: $ad', (tester) async {
      final e = Ekran(tester);
      await e.kur(sayfa(), boyut: const Size(320, 568), yazi: 1.5);
      await e.resimler(4);
      await e.goruntu('dar_not_$ad');
      final liste = find.byType(Scrollable);
      if (liste.evaluate().isNotEmpty) {
        await tester.drag(
          liste.hitTestable().first,
          const Offset(0, -400),
          warnIfMissed: false,
        );
        await e.bekle();
        await e.goruntu('dar_not_${ad}_alt');
      }
      await e.kapat();
    });
  }

  testWidgets('dar ekranda tanıtım', (tester) async {
    final e = Ekran(tester);
    await e.kur(const Scaffold(), boyut: const Size(320, 568), yazi: 1.5);
    NotlarTanitimi.goster(e.gezgin.currentContext!).ignore();
    await e.bekle();
    for (var i = 0; i < 3; i++) {
      await e.goruntu('dar_tanitim_$i');
      final devam = find.text('Devam');
      if (devam.evaluate().isEmpty) break;
      await tester.tap(devam);
      await e.bekle(16);
    }
    await e.kapat();
  });

  testWidgets('not isteği: ekrandan kayan boş alan da denetlenir', (
    tester,
  ) async {
    final e = Ekran(tester);
    await e.kur(const NoteRequestScreen(), boyut: const Size(320, 480));
    await tester.drag(
      find.byType(SingleChildScrollView).first,
      const Offset(0, -900),
    );
    await e.bekle();
    await tester.tap(find.text('İsteği paylaş'));
    await e.bekle(20);
    expect((await db.collection('noteRequests').get()).docs, hasLength(istek));
    final hata = find.text('Hangi dersin notunu aradığını yaz');
    expect(hata, findsOneWidget);
    expect(tester.getRect(hata).top, greaterThan(56));
    expect(tester.getRect(hata).bottom, lessThan(480));
    await e.kapat();
  });

  testWidgets('not isteği paylaşılır, aynısı ikinci kez açılmaz', (
    tester,
  ) async {
    Future<void> iste(Ekran e) async {
      await e.kur(const NoteRequestScreen(key: ValueKey('form')));
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Ders adı'),
        ' Akışkanlar  Mekaniği ',
      );
      await e.bekle();
      await tester.tap(find.text('İsteği paylaş'));
      await e.bekle(20);
    }

    final e = Ekran(tester);
    await iste(e);
    expect(find.text('İsteğin paylaşıldı'), findsOneWidget);
    final kayit =
        (await db
                .collection('noteRequests')
                .where('dersAdi', isEqualTo: 'Akışkanlar Mekaniği')
                .get())
            .docs
            .single
            .data();
    expect(kayit['userId'], 'ali');
    expect(kayit['bolum'], 'Bilgisayar Mühendisliği');
    expect(kayit['durum'], 'bekliyor');
    await e.kapat();
    await iste(e);
    expect(find.text('Bu ders için zaten isteğin var'), findsOneWidget);
    expect(
      (await db.collection('noteRequests').get()).docs,
      hasLength(istek + 1),
    );
    await e.kapat();
  });

  testWidgets('not düzenleme: ekrandan kayan hatalı fiyat kaydedilmez', (
    tester,
  ) async {
    await db.doc('notes/n1').update({'userId': 'ali'});
    final not = await tester.runAsync(
      () => NotServisi.instance.notuDinle('n1').first,
    );
    final e = Ekran(tester);
    await e.kur(NotDuzenleEkrani(not: not!), boyut: const Size(320, 480));
    await tester.enterText(find.byType(TextField).first, '0');
    await e.bekle();
    await tester.drag(
      find.byType(SingleChildScrollView).first,
      const Offset(0, -1500),
    );
    await e.bekle();
    await tester.tap(find.text('Kaydet'));
    await e.bekle(20);
    expect((await db.doc('notes/n1').get()).data()!['fiyat'], 120);
    expect(find.byType(NotDuzenleEkrani), findsOneWidget);
    await e.kapat();
  });
}
