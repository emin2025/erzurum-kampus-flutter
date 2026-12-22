import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:erzurum_kampus/notlar/not_servisi.dart';
import 'package:erzurum_kampus/screens/FilterBottomSheet.dart';
import 'package:erzurum_kampus/screens/FilterOptions.dart';
import 'package:erzurum_kampus/screens/MapPickerScreen.dart';
import 'package:erzurum_kampus/screens/MapViewScreen.dart';
import 'package:erzurum_kampus/screens/OfferBottomSheet.dart';
import 'package:erzurum_kampus/screens/PostCacheService.dart';
import 'package:erzurum_kampus/screens/ProfilDuzenle.dart';
import 'package:erzurum_kampus/screens/ProfileScreen.dart';
import 'package:erzurum_kampus/screens/Sifre_Degisme_Ekrani.dart';
import 'package:erzurum_kampus/screens/engellenenler_ekrani.dart';
import 'package:erzurum_kampus/widgets/destek_penceresi.dart';
import 'package:erzurum_kampus/widgets/harita_parcalari.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'yardimci/ekran.dart';

class _Karo extends TileProvider {
  _Karo(this.url);
  final String url;
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      NetworkImage(url);
}

void main() {
  late ResimSunucusu resim;
  late FakeFirebaseFirestore db;
  late MockFirebaseAuth auth;
  late NotServisi notlar;
  final simdi = DateTime.now();

  setUpAll(() async {
    resim = await ResimSunucusu.ac();
    HaritaKatmani.testSaglayici = _Karo(resim.url('DCE3D2', 256, 256));
  });
  tearDownAll(() {
    HaritaKatmani.testSaglayici = null;
    return resim.kapat();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    eklentileriSustur();
    db = FakeFirebaseFirestore();
    PostCacheService.instance
      ..clearAll()
      ..testDb = db;
    auth = MockFirebaseAuth(
      signedIn: true,
      mockUser: MockUser(uid: 'ali', email: 'ali.kaya@ornek.edu.tr'),
    );
    notlar = NotServisi(db: db, auth: auth);
    NotServisi.testServisi = notlar;
    await db.doc('users/ali').set({
      'ad': 'ali',
      'soyad': 'KAYA',
      'bolum': 'Bilgisayar Mühendisliği',
      'bio': 'Kitap ve elektronik alıp satıyorum.',
      'telefon': '0532 123 45 67',
      'telefonGorunur': true,
      'profilResmiUrl': resim.url('4F6BD8', 200, 200),
      'kayitTarihi': Timestamp.fromDate(DateTime(2025, 9, 12)),
    });
    await db.doc('users/bora').set({
      'ad': 'BORA',
      'soyad': 'şimşek',
      'bolum': 'Hukuk',
      'profilResmiUrl': resim.url('C2703D', 200, 200),
    });
    for (var i = 0; i < 5; i++) {
      await db.doc('Posts/p$i').set({
        'documentId': 'p$i',
        'userId': i.isEven ? 'ali' : 'bora',
        'paylasimTuru': i == 2 ? 'Bağış' : 'İkinci El Eşya',
        'kategori': 'Elektronik',
        'konum': 'ETÜ Kütüphane',
        'fiyat': i == 2 ? '-' : '${(i + 1) * 750}',
        'aciklama': 'Az kullanılmış kulaklık, kutusu duruyor.',
        'resimler': [
          resim.url(['5B7DB1', 'B15B7D', '6DA35B', 'B1975B', '7D5BB1'][i]),
        ],
        if (i == 4) 'durum': 'tamamlandi',
        'tarih': Timestamp.fromDate(simdi.subtract(Duration(hours: i))),
      });
    }
  });

  tearDown(() {
    PostCacheService.instance.testDb = null;
    NotServisi.testServisi = null;
  });

  Widget profil(String uid) =>
      ProfileScreen(userId: uid, db: db, benimUid: 'ali', notServisi: notlar);

  for (final koyu in [false, true]) {
    final ek = koyu ? '_koyu' : '';

    testWidgets('kendi profilim$ek', (tester) async {
      final e = Ekran(tester);
      await e.kur(profil('ali'), koyu: koyu);
      await e.resimler();
      expect(find.text('Ali Kaya'), findsWidgets);
      await e.goruntu('profil$ek');
      await e.kapat();
    });

    testWidgets('başkasının profili$ek', (tester) async {
      final e = Ekran(tester);
      await e.kur(profil('bora'), koyu: koyu);
      await e.resimler();
      expect(find.text('Bora Şimşek'), findsWidgets);
      await e.goruntu('profil_baska$ek');
      await e.kapat();
    });

    testWidgets('profili düzenle$ek', (tester) async {
      final e = Ekran(tester);
      await e.kur(
        ProfilDuzenle(db: db, auth: auth),
        koyu: koyu,
      );
      await e.resimler();
      expect(find.text('Bilgisayar Mühendisliği'), findsOneWidget);
      await e.goruntu('profil_duzenle$ek');
      await e.kapat();
    });

    testWidgets('telefon görünürlüğü$ek', (tester) async {
      await db.doc('users/ali').update({
        'telefon': FieldValue.delete(),
        'telefonGorunur': false,
      });
      final e = Ekran(tester);
      await e.kur(ProfilDuzenle(db: db, auth: auth), koyu: koyu);
      await e.resimler();
      expect(find.text('Seçmek için önce numaranı yaz.'), findsOneWidget);
      await e.goruntu('profil_telefon_bos$ek');
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Telefon numarası'),
        '0532 123 45 67',
      );
      await e.bekle();
      await e.goruntu('profil_telefon_gizli$ek');
      await e.kapat();
    });

    testWidgets('şifre değiştir$ek', (tester) async {
      final e = Ekran(tester);
      await e.kur(SifreDegismeEkrani(auth: auth), koyu: koyu);
      await e.goruntu('sifre$ek');
      await e.kapat();
    });

    testWidgets('engellenenler$ek', (tester) async {
      await db.doc('users/ali/blockedUsers/bora').set({
        'timestamp': Timestamp.fromDate(simdi),
      });
      final e = Ekran(tester);
      await e.kur(
        EngellenenlerEkrani(db: db, benimUid: 'ali'),
        koyu: koyu,
      );
      await e.resimler();
      expect(find.text('Bora Şimşek'), findsOneWidget);
      await e.goruntu('engellenenler$ek');
      await e.kapat();
    });

    testWidgets('harita seçme ve gösterme$ek', (tester) async {
      final e = Ekran(tester);
      await e.kur(
        const MapPickerScreen(
          initialPosition: LatLng(39.9, 41.24),
          isKayipEsya: false,
        ),
        koyu: koyu,
      );
      await e.resimler();
      await e.goruntu('harita_sec$ek');
      await e.kapat();
      await e.kur(
        const MapViewScreen(lat: 39.9, lng: 41.24, label: 'ETÜ Kütüphane'),
        koyu: koyu,
      );
      await e.resimler();
      await e.goruntu('harita_gor$ek');
      await e.kapat();
    });

    testWidgets('teklif, filtre ve destek pencereleri$ek', (tester) async {
      final e = Ekran(tester);
      late BuildContext c;
      await e.kur(
        Scaffold(
          body: Builder(
            builder: (x) {
              c = x;
              return const SizedBox.expand();
            },
          ),
        ),
        koyu: koyu,
      );
      OfferBottomSheet.show(
        context: c,
        fiyatStr: '1500',
        onOfferSelected: (_) {},
      );
      await e.bekle();
      await e.goruntu('teklif$ek');
      e.gezgin.currentState!.pop();
      await e.bekle();
      FilterBottomSheet.show(
        context: c,
        paylasimTuru: 'İkinci El Eşya',
        currentFilter: FilterOptions()..kategori = 'Elektronik',
        onApply: (_) {},
      );
      await e.bekle();
      await e.goruntu('filtre$ek');
      e.gezgin.currentState!.pop();
      await e.bekle();
      DestekPenceresi.ac(c);
      await e.bekle();
      await e.goruntu('destek$ek');
      await e.kapat();
    });
  }

  testWidgets('dar ekran ve büyük yazıda taşma olmaz', (tester) async {
    const boyut = Size(320, 568);
    await db.doc('users/ali/blockedUsers/bora').set({
      'timestamp': Timestamp.fromDate(simdi),
    });
    final sayfalar = <String, Widget Function()>{
      'dar_profil': () => profil('ali'),
      'dar_baska': () => profil('bora'),
      'dar_duzenle': () => ProfilDuzenle(db: db, auth: auth),
      'dar_sifre': () => SifreDegismeEkrani(auth: auth),
      'dar_engel': () => EngellenenlerEkrani(db: db, benimUid: 'ali'),
      'dar_harita': () => const MapPickerScreen(isKayipEsya: false),
    };
    for (final MapEntry(key: ad, value: sayfa) in sayfalar.entries) {
      final e = Ekran(tester);
      await e.kur(sayfa(), boyut: boyut, yazi: 1.5);
      await e.resimler(4);
      await e.goruntu(ad);
      await e.kapat();
    }
  });
}
