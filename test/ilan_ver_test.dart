import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:erzurum_kampus/screens/NewPostScreenState.dart';
import 'package:erzurum_kampus/screens/PostCacheService.dart';
import 'package:erzurum_kampus/screens/PostUploadService.dart';
import 'package:erzurum_kampus/widgets/harita_parcalari.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_storage_mocks/firebase_storage_mocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';

import 'yardimci/ekran.dart';

/// Yüklemeyi gerçekten yapmadan kaydeden servis; [bekle] verilirse yükleme
/// aşamasında durdurulana kadar bekler.
class _SahteServis extends PostUploadService {
  _SahteServis(FakeFirebaseFirestore db)
    : super(db: db, depo: MockFirebaseStorage(), uid: 'ali');

  bool durana = false;
  bool kuyruk = false;
  IlanVerisi? veri;
  int resimSayisi = 0;

  @override
  Future<YayinSonucu> publishPost({
    required IlanVerisi veri,
    required List<ResimGirdisi> resimler,
    required List<VideoGirdisi> videolar,
    YuklemeIlerlemesi? onIlerleme,
    YuklemeIptali? iptal,
  }) async {
    this.veri = veri;
    resimSayisi = resimler.length;
    onIlerleme?.call(0.42, YuklemeAsamasi.medya);
    while (durana) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      if (iptal!.istendi) throw PostYuklemeHatasi.iptal;
    }
    onIlerleme?.call(1, YuklemeAsamasi.kayit);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    return YayinSonucu(
      postId: 'yeni',
      resimUrlleri: const [],
      kuyrukta: kuyruk,
    );
  }
}

/// Harita karoları testte tek renk bir görseldir.
class _BosKaro extends TileProvider {
  _BosKaro(this.resim);
  final ImageProvider resim;
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      resim;
}

void main() {
  const secici = MethodChannel('plugins.flutter.io/image_picker');
  late Directory klasor;
  late List<String> fotograflar;
  late FakeFirebaseFirestore db;
  late _SahteServis servis;

  setUpAll(() {
    klasor = Directory.systemTemp.createTempSync('ilan_ver');
    fotograflar = [
      for (final (i, renk) in const [
        (0, (214, 158, 92)),
        (1, (92, 128, 214)),
        (2, (96, 170, 120)),
      ]) ...[
        () {
          final r = img.Image(width: i == 1 ? 300 : 480, height: 360);
          img.fill(r, color: img.ColorRgb8(renk.$1, renk.$2, renk.$3));
          img.fillCircle(
            r,
            x: r.width ~/ 2,
            y: 180,
            radius: 90,
            color: img.ColorRgb8(250, 246, 235),
          );
          final yol = '${klasor.path}/f$i.jpg';
          File(yol).writeAsBytesSync(img.encodeJpg(r));
          return yol;
        }(),
      ],
    ];
    HaritaKatmani.testSaglayici = _BosKaro(
      MemoryImage(img.encodePng(img.Image(width: 8, height: 8))),
    );
  });

  tearDownAll(() {
    HaritaKatmani.testSaglayici = null;
    klasor.deleteSync(recursive: true);
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = FakeFirebaseFirestore();
    PostCacheService.instance.testDb = db;
    servis = _SahteServis(db);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      ..setMockMethodCallHandler(
        secici,
        (cagri) async => switch (cagri.method) {
          'pickMultiImage' => fotograflar,
          'pickImage' => fotograflar.first,
          _ => null,
        },
      )
      ..setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (_) async => klasor.path,
      )
      ..setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/google_mobile_ads'),
        (_) async => null,
      );
  });

  tearDown(() => PostCacheService.instance.testDb = null);

  /// Ekranı gerçek kullanımdaki gibi bir önceki sayfanın üstüne açar.
  Future<Ekran> ac(
    WidgetTester tester, {
    bool koyu = false,
    Size boyut = const Size(390, 844),
    double yazi = 1,
    String? duzenle,
  }) async {
    final e = Ekran(tester);
    await e.kur(
      const Scaffold(body: Center(child: Text('Akış'))),
      koyu: koyu,
      boyut: boyut,
      yazi: yazi,
    );
    e.gezgin.currentState!.push(
      MaterialPageRoute<bool>(
        builder: (_) => NewPostScreen(editPostId: duzenle, servis: servis),
      ),
    );
    await e.bekle(20);
    return e;
  }

  Future<void> resimleriCoz(WidgetTester tester, Ekran e) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await e.bekle(2);
    }
  }

  Future<void> fotografEkle(WidgetTester tester, Ekran e) async {
    await tester.tap(find.text('Fotoğraf veya Video Ekle'));
    await e.bekle();
    await e.goruntu('ilan_medya_secimi');
    await tester.tap(find.text('Fotoğraf'));
    await e.bekle();
    await resimleriCoz(tester, e);
  }

  Future<void> dokun(WidgetTester tester, Ekran e, Finder f) async {
    await tester.ensureVisible(f);
    await e.bekle(4);
    await tester.tap(f);
    await e.bekle(16);
  }

  Future<void> detayaGel(WidgetTester tester, Ekran e) async {
    await fotografEkle(tester, e);
    await dokun(tester, e, find.text('Devam Et'));
    await dokun(tester, e, find.text('Elektronik'));
    await dokun(tester, e, find.text('Devam Et'));
  }

  Future<void> doldur(WidgetTester tester, Ekran e) async {
    final alanlar = find.byType(TextFormField);
    await tester.enterText(alanlar.at(0), '12500');
    await tester.enterText(
      alanlar.at(1),
      'İki yıl kullanıldı, çiziği yok. Şarj aleti yanında.',
    );
    await tester.enterText(
      find.ancestor(
        of: find.textContaining('Ör. ETÜ'),
        matching: find.byType(TextFormField),
      ),
      'ETÜ Mühendislik Fakültesi',
    );
    await e.bekle(4);
  }

  for (final koyu in [false, true]) {
    final ek = koyu ? '_koyu' : '';
    testWidgets('adımlar baştan sona çizilir$ek', (tester) async {
      final e = await ac(tester, koyu: koyu);
      await e.goruntu('ilan_1_bos$ek');
      expect(find.text('Yeni İlan'), findsOneWidget);

      await fotografEkle(tester, e);
      await e.goruntu('ilan_2_medya$ek');

      await dokun(tester, e, find.text('Devam Et'));
      await e.goruntu('ilan_3_kategori$ek');
      await dokun(tester, e, find.text('Elektronik'));
      await e.goruntu('ilan_4_altkategori$ek');

      await dokun(tester, e, find.text('Devam Et'));
      await e.goruntu('ilan_5_detay$ek');
      await tester.drag(
        find.byType(SingleChildScrollView).first,
        const Offset(0, -900),
      );
      await e.bekle();
      await e.goruntu('ilan_6_detay_alt$ek');
      await e.kapat();
    });
  }

  testWidgets('dar ekranda ve büyük yazıda taşma olmaz', (tester) async {
    final e = await ac(tester, boyut: const Size(320, 568), yazi: 1.5);
    await detayaGel(tester, e);
    await e.goruntu('ilan_dar');
    await tester.drag(
      find.byType(SingleChildScrollView).first,
      const Offset(0, -900),
    );
    await e.bekle();
    await e.goruntu('ilan_dar_alt');
    await e.kapat();
  });

  testWidgets('kayıp eşyada buldum / kaybettim sorulur', (tester) async {
    final e = await ac(tester);
    await fotografEkle(tester, e);
    await dokun(tester, e, find.text('Kayıp Eşya'));
    await dokun(tester, e, find.text('Devam Et'));
    expect(find.text('Eşyayı buldun mu, kaybettin mi?'), findsWidgets);
    expect(find.text('Yeni İlan'), findsOneWidget);
    await e.goruntu('ilan_kayip');
    await dokun(tester, e, find.textContaining('Kaybettim').last);
    await dokun(tester, e, find.text('Devam Et'));
    expect(find.text('2/3 · Kategori'), findsOneWidget);
    await e.kapat();
  });

  testWidgets('eksik alanlar işaretlenir, doldurunca yayınlanır', (
    tester,
  ) async {
    final e = await ac(tester);
    await detayaGel(tester, e);
    await dokun(tester, e, find.text('İlanı Yayınla'));
    expect(servis.veri, isNull);
    expect(find.text('Fiyatı yazar mısın?'), findsOneWidget);
    expect(find.text('Kısa bir açıklama ekler misin?'), findsOneWidget);
    await e.goruntu('ilan_hatalar');

    await doldur(tester, e);
    expect(find.text('Fiyatı yazar mısın?'), findsNothing);
    await tester.tap(find.text('İlanı Yayınla'));
    await e.bekle(20);

    expect(servis.veri!.fiyat, 12500);
    expect(servis.veri!.kategori, 'Elektronik');
    expect(servis.veri!.konum, 'ETÜ Mühendislik Fakültesi');
    expect(servis.resimSayisi, 3);
    expect(find.text('Akış'), findsOneWidget);
    expect(find.text('İlanın yayında!'), findsOneWidget);
    await e.kapat();
  });

  testWidgets('bağlantı koparsa ilanın sırada olduğu söylenir', (tester) async {
    servis.kuyruk = true;
    final e = await ac(tester);
    await detayaGel(tester, e);
    await doldur(tester, e);
    await tester.tap(find.text('İlanı Yayınla'));
    await e.bekle(20);
    expect(find.text('İlanın sırada'), findsOneWidget);
    expect(find.text('İlanın yayında!'), findsNothing);
    await e.kapat();
  });

  testWidgets('yükleme durdurulunca yazılanlar yerinde kalır', (tester) async {
    servis.durana = true;
    final e = await ac(tester);
    await detayaGel(tester, e);
    await doldur(tester, e);
    await tester.tap(find.text('İlanı Yayınla'));
    await e.bekle();
    expect(find.text('Yükleniyor %42'), findsOneWidget);
    await e.goruntu('ilan_yukleniyor');

    // Geri tuşu da durdurmayı sorar.
    await tester.binding.handlePopRoute();
    await e.bekle();
    expect(find.text('Yükleme durdurulsun mu?'), findsOneWidget);
    await e.goruntu('ilan_durdur');
    await tester.tap(find.text('Durdur'));
    await e.bekle(20);
    expect(find.text('Yükleme durduruldu'), findsOneWidget);
    expect(find.text('İlanı Yayınla'), findsOneWidget);
    expect(find.text('ETÜ Mühendislik Fakültesi'), findsOneWidget);
    await e.kapat();
  });

  testWidgets('soru açıkken yayınlanırsa ikisi de kapanır', (tester) async {
    servis.durana = true;
    final e = await ac(tester);
    await detayaGel(tester, e);
    await doldur(tester, e);
    await tester.tap(find.text('İlanı Yayınla'));
    await e.bekle(6);
    await tester.binding.handlePopRoute();
    await e.bekle();
    servis.durana = false;
    await e.bekle(30);
    expect(find.text('Yükleme durdurulsun mu?'), findsNothing);
    expect(find.text('Akış'), findsOneWidget);
    expect(find.byType(NewPostScreen), findsNothing);
    await e.kapat();
  });

  testWidgets('yarım ilandan çıkarken sorulur', (tester) async {
    final e = await ac(tester);
    await fotografEkle(tester, e);
    await tester.binding.handlePopRoute();
    await e.bekle();
    expect(find.text('İlanın yarıda kalacak'), findsOneWidget);
    await tester.tap(find.text('Devam Et').last);
    await e.bekle();
    expect(find.byType(NewPostScreen), findsOneWidget);
    await tester.binding.handlePopRoute();
    await e.bekle();
    await tester.tap(find.text('Çık'));
    await e.bekle(20);
    expect(find.byType(NewPostScreen), findsNothing);
    await e.kapat();
  });

  testWidgets('son seçilen üniversite hatırlanır', (tester) async {
    SharedPreferences.setMockInitialValues({
      'ilan_son_universite': 'Atatürk Üniversitesi',
    });
    final e = await ac(tester);
    await detayaGel(tester, e);
    await doldur(tester, e);
    await tester.tap(find.text('İlanı Yayınla'));
    await e.bekle(20);
    expect(servis.veri!.universite, 'Atatürk Üniversitesi');
    await e.kapat();
  });

  testWidgets('düzenleme ilanın bilgileriyle açılır', (tester) async {
    await db.doc('Posts/p1').set({
      'userId': 'ali',
      'paylasimTuru': 'İkinci El Eşya',
      'kategori': 'Elektronik',
      'altKategori': '',
      'konum': 'ETÜ Kütüphane',
      'konumLat': 39.9,
      'konumLng': 41.24,
      'fiyat': '1500',
      'aciklama': 'Az kullanılmış kulaklık, kutusu duruyor.',
      'esyaDurumu': 'Az Kullanılmış',
      'hedefKitle': 'Herkes',
      'universite': 'Tümü',
      'etiketler': ['kulaklık', 'sony'],
      'resimler': ['https://ornek.test/1.jpg'],
      'tarih': Timestamp.now(),
    });
    final e = await ac(tester, duzenle: 'p1');
    expect(find.text('İlanı Düzenle'), findsOneWidget);
    await e.goruntu('ilan_duzenle_1');
    // Hiçbir şey değişmediyse sormadan çıkar; önce ileri gidip bakalım.
    await dokun(tester, e, find.text('Devam Et'));
    await dokun(tester, e, find.text('Devam Et'));
    expect(find.text('1.500'), findsOneWidget);
    expect(find.text('Değişiklikleri Kaydet'), findsOneWidget);
    await resimleriCoz(tester, e);
    await e.goruntu('ilan_duzenle_3');
    await tester.drag(
      find.byType(SingleChildScrollView).first,
      const Offset(0, -900),
    );
    await e.bekle();
    await e.goruntu('ilan_duzenle_3_alt');
    await e.kapat();
    // Görsel önbelleğinin temizlik zamanlayıcısı.
    await tester.pump(const Duration(seconds: 12));
  });

  testWidgets('başkasının ilanı düzenlenemez', (tester) async {
    await db.doc('Posts/p2').set({'userId': 'bora', 'fiyat': '10'});
    final e = await ac(tester, duzenle: 'p2');
    expect(find.byType(NewPostScreen), findsNothing);
    expect(find.text('Bu ilan sana ait değil'), findsOneWidget);
    await e.kapat();
  });
}
