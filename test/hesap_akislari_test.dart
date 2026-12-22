import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:erzurum_kampus/core/turkce.dart';
import 'package:erzurum_kampus/giris/ekranlar/sifre_sifirla_ekrani.dart';
import 'package:erzurum_kampus/giris/giris_servisi.dart';
import 'package:erzurum_kampus/notlar/not_servisi.dart';
import 'package:erzurum_kampus/screens/FilterOptions.dart';
import 'package:erzurum_kampus/screens/PostCacheService.dart';
import 'package:erzurum_kampus/screens/ProfilDuzenle.dart';
import 'package:erzurum_kampus/screens/ProfileScreen.dart';
import 'package:erzurum_kampus/services/ilan_durum_service.dart';
import 'package:erzurum_kampus/services/kayip_esya_service.dart';
import 'package:erzurum_kampus/services/kullanici_profil_senkron.dart';
import 'package:erzurum_kampus/widgets/ilan_durum_akisi.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'yardimci/ekran.dart';

/// Sıfırlama isteğini kaydeder; istenirse hata verir.
class _Giris extends GirisServisi {
  final List<String> istekler = [];
  String? hata;

  @override
  Future<void> sifreSifirla(String eposta) async {
    if (hata case final h?) throw GirisHatasi(h);
    istekler.add(eposta);
  }
}

void main() {
  late FakeFirebaseFirestore db;
  late MockFirebaseAuth auth;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    eklentileriSustur();
    db = FakeFirebaseFirestore();
    auth = MockFirebaseAuth(
      signedIn: true,
      mockUser: MockUser(uid: 'ali', email: 'ali@ornek.edu.tr'),
    );
    PostCacheService.instance
      ..clearAll()
      ..testDb = db;
    NotServisi.testServisi = NotServisi(db: db, auth: auth);
    KullaniciProfilSenkron.sifirla();
    IlanDurumService.testServisi = IlanDurumService(db: db);
  });
  tearDown(() => IlanDurumService.testServisi = null);

  group('şifre sıfırlama', () {
    for (final koyu in [false, true]) {
      final ek = koyu ? '_koyu' : '';
      testWidgets('bağlantı ister, sayaç bitmeden yenisi istenmez$ek', (
        tester,
      ) async {
        final servis = _Giris();
        final e = Ekran(tester);
        await e.kur(SifreSifirlaEkrani(servis: servis), koyu: koyu);
        await e.bekle(20);
        await e.goruntu('sifirla$ek');

        await tester.tap(find.text('Bağlantıyı gönder'));
        await e.bekle();
        expect(find.text('E-posta adresini yaz.'), findsOneWidget);

        await tester.enterText(find.byType(TextField), ' ali@ornek.edu.tr ');
        await e.bekle();
        await tester.tap(find.text('Bağlantıyı gönder'));
        await e.bekle(20);
        expect(servis.istekler, ['ali@ornek.edu.tr']);
        expect(find.text('Bağlantı yola çıktı'), findsOneWidget);
        expect(find.textContaining('Tekrar gönder ('), findsOneWidget);
        await e.goruntu('sifirla_gitti$ek');
        await tester.tap(find.textContaining('Tekrar gönder ('));
        await e.bekle();
        expect(servis.istekler, hasLength(1));

        await tester.pump(const Duration(seconds: 61));
        for (var i = 0; i < 61; i++) {
          await tester.pump(const Duration(seconds: 1));
        }
        await tester.tap(find.text('Tekrar gönder'));
        await e.bekle();
        expect(servis.istekler, hasLength(2));
        await e.kapat();
      });
    }

    testWidgets('gönderilemezse form açık kalır', (tester) async {
      final servis = _Giris()..hata = 'Bağlantını kontrol et.';
      final e = Ekran(tester);
      await e.kur(
        SifreSifirlaEkrani(servis: servis, eposta: 'ali@ornek.edu.tr'),
      );
      await tester.tap(find.text('Bağlantıyı gönder'));
      await e.bekle(20);
      expect(find.text('Bağlantı gönderilemedi'), findsOneWidget);
      servis.hata = null;
      await tester.tap(find.text('Bağlantıyı gönder'));
      await e.bekle();
      expect(servis.istekler, hasLength(1));
      await e.kapat();
    });

    testWidgets('dar ekran, büyük yazı ve klavye', (tester) async {
      final e = Ekran(tester);
      await e.kur(
        SifreSifirlaEkrani(servis: _Giris(), eposta: 'ali@ornek.edu.tr'),
        boyut: const Size(320, 568),
        yazi: 1.5,
      );
      await e.bekle(20);
      await e.goruntu('sifirla_dar');
      tester.view.viewInsets = const FakeViewPadding(bottom: 500);
      await e.bekle(20);
      await e.goruntu('sifirla_dar_klavye');
      tester.view.resetViewInsets();
      await e.kapat();
    });
  });

  group('profil kaydetme', () {
    setUp(() async {
      await db.doc('users/ali').set({
        'ad': 'Ali',
        'soyad': 'Kaya',
        'bolum': 'Hukuk',
        'telefon': '',
        'bio': '',
        'pushToken': 'dokunma',
      });
      await db.doc('notes/n1').set({'userId': 'ali', 'userAd': 'Ali Kaya'});
    });

    Future<Ekran> ac(
      WidgetTester tester, {
      Size? boyut,
      double yazi = 1,
    }) async {
      final e = Ekran(tester);
      await e.kur(
        Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => ProfilDuzenle(db: db, auth: auth),
                  ),
                ),
                child: const Text('Aç'),
              ),
            ),
          ),
        ),
        boyut: boyut ?? const Size(390, 844),
        yazi: yazi,
      );
      await tester.tap(find.text('Aç'));
      await e.bekle(20);
      return e;
    }

    Future<Map<String, dynamic>> acik() async =>
        (await db.doc('users/ali').get()).data()!;
    Future<Map<String, dynamic>> ozel() async =>
        (await db.doc('users/ali/ozel/iletisim').get()).data() ?? {};

    final kutu = find.text('Numaram tüm kullanıcılara görünsün');
    bool isaretli(WidgetTester t) =>
        t.widget<Checkbox>(find.byType(Checkbox)).value!;

    Finder alan(String etiket) => find.widgetWithText(TextFormField, etiket);
    Future<void> kaydet(WidgetTester tester, Ekran e) async {
      final dugme = find.text('Değişiklikleri Kaydet');
      await tester.ensureVisible(dugme);
      await e.bekle();
      await tester.tap(dugme);
      await e.bekle(20);
    }

    testWidgets('bilgiler düzgün biçimde yazılır, kopyalar güncellenir', (
      tester,
    ) async {
      final e = await ac(tester);
      await tester.enterText(alan('Soyad'), '  yılmaz ');
      await tester.enterText(alan('Telefon numarası'), '+905321234567');
      await tester.enterText(alan('Kendinden bahset'), 'Kitap severim. ');
      await e.bekle();
      await kaydet(tester, e);

      final v = (await db.doc('users/ali').get()).data()!;
      expect(v['soyad'], 'yılmaz');
      expect(v['tamAd'], isNotEmpty);
      expect(v['adAnahtar'], Turkce.aramaAnahtari('Ali yılmaz'));
      expect(v, isNot(contains('telefon')), reason: 'kutu işaretlenmedi');
      expect(v['telefonGorunur'], isFalse);
      expect(await ozel(), {'telefon': '0532 123 45 67'});
      expect(v['bio'], 'Kitap severim.');
      expect(v['bolum'], 'Hukuk');
      expect(v['pushToken'], 'dokunma', reason: 'başka alanlara dokunulmaz');
      expect(find.byType(ProfilDuzenle), findsNothing, reason: 'geri döner');
      expect(find.text('Profilin güncellendi'), findsOneWidget);
      await e.bekle();
      final not = (await db.doc('notes/n1').get()).data()!;
      expect(not['userAd'], 'Ali yılmaz');
      await e.kapat();
    });

    Future<void> telefonYaz(
      WidgetTester tester,
      Ekran e,
      String no, {
      bool kutuyaDokun = false,
    }) async {
      await tester.enterText(alan('Telefon numarası'), no);
      await e.bekle();
      if (!kutuyaDokun) return;
      await tester.ensureVisible(kutu);
      await e.bekle();
      await tester.tap(kutu);
      await e.bekle();
    }

    Future<void> baskasiBakar(WidgetTester tester, Matcher beklenen) async {
      final e = Ekran(tester);
      await e.kur(ProfileScreen(userId: 'ali', db: db, benimUid: 'bora'));
      await e.bekle(20);
      expect(find.text('0532 123 45 67'), beklenen);
      await e.kapat();
    }

    testWidgets('numara ancak kutu işaretlenirse başkasına görünür', (
      tester,
    ) async {
      // 1. Numara yokken kutu seçilemez.
      var e = await ac(tester);
      await tester.ensureVisible(kutu);
      await e.bekle();
      await tester.tap(kutu, warnIfMissed: false);
      await e.bekle();
      expect(isaretli(tester), isFalse);
      expect(find.text('Seçmek için önce numaranı yaz.'), findsOneWidget);

      // 2. Yazılır ama işaretlenmez: yalnızca kendisi görür.
      await telefonYaz(tester, e, '05321234567');
      expect(isaretli(tester), isFalse, reason: 'kendiliğinden açılmaz');
      await kaydet(tester, e);
      await e.kapat();
      expect(await acik(), isNot(contains('telefon')));
      await baskasiBakar(tester, findsNothing);

      // 3. İşaretlenir: profilde çıkar.
      e = await ac(tester);
      expect(find.text('0532 123 45 67'), findsOneWidget);
      expect(isaretli(tester), isFalse);
      await telefonYaz(tester, e, '0532 123 45 67', kutuyaDokun: true);
      expect(isaretli(tester), isTrue);
      await kaydet(tester, e);
      await e.kapat();
      expect((await acik())['telefon'], '0532 123 45 67');
      expect((await acik())['telefonGorunur'], isTrue);
      expect(await ozel(), isNot(contains('telefon')), reason: 'tek yerde');
      await baskasiBakar(tester, findsOneWidget);

      // 4. İşaret kaldırılır: numara silinmez, yeniden gizlenir.
      e = await ac(tester);
      expect(isaretli(tester), isTrue);
      await telefonYaz(tester, e, '0532 123 45 67', kutuyaDokun: true);
      await kaydet(tester, e);
      await e.kapat();
      expect(await acik(), isNot(contains('telefon')));
      expect(await ozel(), {'telefon': '0532 123 45 67'});
      await baskasiBakar(tester, findsNothing);
    });

    testWidgets('görünen numara silinince hiçbir yerde kalmaz', (tester) async {
      await db.doc('users/ali').update({
        'telefon': '0532 123 45 67',
        'telefonGorunur': true,
      });
      final e = await ac(tester);
      await telefonYaz(tester, e, '');
      expect(isaretli(tester), isFalse);
      await kaydet(tester, e);
      expect(await acik(), isNot(contains('telefon')));
      expect((await acik())['telefonGorunur'], isFalse);
      expect(await ozel(), isEmpty);
      await e.kapat();
    });

    testWidgets('eski sürümün sormadan yazdığı numara gösterilmez', (
      tester,
    ) async {
      await db.doc('users/ali').update({
        'telefon': '+905321234567',
        'email': 'ali@ornek.edu.tr',
      });
      await baskasiBakar(tester, findsNothing);
      // Sahibi numarasını görür, kutu boştur.
      final e = await ac(tester);
      expect(find.text('0532 123 45 67'), findsOneWidget);
      expect(isaretli(tester), isFalse);
      await e.kapat();

      // Uygulama açılınca ikisi de özel belgeye taşınır.
      await tester.runAsync(() async {
        await KullaniciProfilSenkron.senkronEt('ali', db: db);
        await pumpEventQueue();
      });
      expect(await acik(), isNot(contains('email')));
      expect(await acik(), isNot(contains('telefon')));
      expect((await acik())['tamAd'], 'Ali Kaya');
      expect((await acik())['pushToken'], 'dokunma');
      expect(await ozel(), {
        'email': 'ali@ornek.edu.tr',
        'telefon': '+905321234567',
      });
    });

    testWidgets('hatalı alan varsa kaydetmez, alanı gösterir', (tester) async {
      final e = await ac(tester, boyut: const Size(360, 560));
      await tester.enterText(alan('Ad'), '  ');
      await e.bekle();
      await kaydet(tester, e);
      expect(find.byType(ProfilDuzenle), findsOneWidget);
      final hata = find.text('Adını yaz.');
      expect(hata, findsOneWidget);
      final yer = tester.getRect(hata);
      expect(yer.top, greaterThan(56), reason: 'hata ekranda görünmeli');
      expect(yer.bottom, lessThan(560));
      expect((await db.doc('users/ali').get()).data()!['ad'], 'Ali');
      await e.kapat();
    });

    testWidgets('kaydetmeden çıkarken sorar', (tester) async {
      final e = await ac(tester);
      await tester.enterText(alan('Bölüm ya da fakülte'), 'Tıp');
      await e.bekle();
      await tester.tap(find.byTooltip('Geri'));
      await e.bekle();
      expect(find.text('Değişiklikler kaydedilmedi'), findsOneWidget);
      await tester.tap(find.text('Düzenlemeye Dön'));
      await e.bekle();
      expect(find.byType(ProfilDuzenle), findsOneWidget);
      await tester.tap(find.byTooltip('Geri'));
      await e.bekle();
      await tester.tap(find.text('Kaydetmeden Çık'));
      await e.bekle();
      expect(find.byType(ProfilDuzenle), findsNothing);
      expect((await db.doc('users/ali').get()).data()!['bolum'], 'Hukuk');
      await e.kapat();
    });
  });

  group('ilan durumu', () {
    Future<void> tamamla(
      WidgetTester tester,
      Ekran e,
      String tur, [
      String? kayip,
    ]) async {
      await e.kur(
        Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => unawaited(
                  IlanDurumAkisi.tamamla(
                    context,
                    postId: 'p1',
                    paylasimTuru: tur,
                    kayipTuru: kayip,
                  ),
                ),
                child: const Text('Bitir'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Bitir'));
      await e.bekle();
    }

    Future<Object?> durum() async =>
        (await db.doc('Posts/p1').get()).data()?['durum'];

    testWidgets('satıldı yapılır, geri alınır', (tester) async {
      await db.doc('Posts/p1').set({'durum': IlanDurumu.aktif});
      final e = Ekran(tester);
      await tamamla(tester, e, PostType.ikinciEl);
      await e.goruntu('durum_onay');
      await tester.tap(find.text('Evet, İşaretle'));
      await e.bekle();
      expect(await durum(), IlanDurumu.tamamlandi);
      await e.goruntu('durum_tamam');
      await tester.tap(find.text('Geri Al'));
      await e.bekle();
      expect(await durum(), IlanDurumu.aktif);
      expect(
        (await db.doc('Posts/p1').get()).data(),
        isNot(contains('tamamlanmaTarihi')),
      );
      await e.kapat();
    });

    testWidgets('silinmiş ilanda anlaşılır hata', (tester) async {
      final e = Ekran(tester);
      await tamamla(tester, e, PostType.kayipEsya, KayipTuru.kaybettim);
      await tester.tap(find.text('Evet, İşaretle'));
      await e.bekle();
      expect(find.text('İlan güncellenemedi'), findsOneWidget);
      expect(find.text('İlan bulunamadı; silinmiş olabilir.'), findsOneWidget);
      await e.kapat();
    });
  });

  group('kayıp eşya', () {
    late KayipEsyaService servis;
    const admin = KayipEsyaService.adminUid;

    setUp(() async {
      servis = KayipEsyaService(db: db);
      await db.doc('users/nihat').set({
        'tamAd': 'Nihat Doğan',
        'adAnahtar': Turkce.aramaAnahtari('Nihat Doğan'),
      });
      await db.doc('users/eski').set({'tamAd': 'AYŞE IŞIK'});
      await db.doc('users/bulan').set({
        'tamAd': 'Nihat Doğan',
        'adAnahtar': Turkce.aramaAnahtari('Nihat Doğan'),
      });
    });

    Future<List<Map<String, dynamic>>> mesajlar(String uid) async {
      final id = uid.compareTo(admin) < 0 ? '${uid}_$admin' : '${admin}_$uid';
      final q = await db.collection('chats/$id/messages').get();
      return [for (final d in q.docs) d.data()];
    }

    Future<KayipEsyaSonucu> yayinla(String ad, {String? tur}) =>
        servis.ilanYayinlandi(
          postId: 'p1',
          ilanSahibiUid: 'bulan',
          kayipTuru: tur ?? KayipTuru.buldum,
          aciklama: 'Öğrenci kartı',
          sahipAdi: ad,
        );

    test('isim farklı yazılsa da sahibine haber gider', () async {
      for (final ad in ['NİHAT DOĞAN', 'nihat dogan', ' Nihat  Doğan ']) {
        expect((await yayinla(ad)).eslesenKisiSayisi, 1, reason: ad);
      }
      final kart = (await mesajlar('nihat')).first;
      expect(kart['messageType'], 'kayipEsyaAdmin');
      expect(kart['postId'], 'p1');
      expect(kart['sunucuBildirimi'], isTrue);
      final tesekkur = await mesajlar('bulan');
      expect(tesekkur, hasLength(3), reason: 'kendisine kart gitmez');
      expect(tesekkur.first['messageType'], 'text');
      expect(tesekkur.first['message'], contains('haber verdik'));
    });

    test('ad anahtarı olmayan eski hesap da bulunur', () async {
      expect((await yayinla('ayşe ışık')).sahibineHaberVerildi, isTrue);
      expect(await mesajlar('eski'), hasLength(1));
    });

    test('eşyasını kaybedene ve tek kelimelik isme kart gitmez', () async {
      expect((await yayinla('Nihat')).eslesenKisiSayisi, 0);
      final s = await yayinla('Nihat Doğan', tur: KayipTuru.kaybettim);
      expect(s.eslesenKisiSayisi, 0);
      expect(await mesajlar('nihat'), isEmpty);
      expect(
        (await mesajlar('bulan')).last['message'],
        contains('Geçmiş olsun'),
      );
    });
  });

  test('kayıt sırasında bağlantı koparsa ekran takılı kalmaz', () async {
    final a = MockFirebaseAuth();
    final servis = GirisServisi(
      auth: a,
      db: _YanitVermeyen(),
      pushKimligi: () => null,
      kayitSuresi: const Duration(milliseconds: 30),
    );
    await expectLater(
      servis.kayitOl(
        adSoyad: 'Ali Kaya',
        eposta: 'ali@ornek.edu.tr',
        sifre: 'gizli123',
      ),
      throwsA(
        isA<GirisHatasi>().having((h) => h.mesaj, 'mesaj', contains('nternet')),
      ),
    );
    expect(a.currentUser, isNull);
  });
}

class _YanitVermeyen extends Fake implements FirebaseFirestore {
  @override
  CollectionReference<Map<String, dynamic>> collection(String yol) =>
      _YanitsizKoleksiyon();

  @override
  WriteBatch batch() => _YanitsizToplu();
}

class _YanitsizToplu extends Fake implements WriteBatch {
  @override
  void set<T>(DocumentReference<T> document, T data, [SetOptions? options]) {}

  @override
  Future<void> commit() => Completer<void>().future;
}

// ignore: subtype_of_sealed_class
class _YanitsizKoleksiyon extends Fake
    implements CollectionReference<Map<String, dynamic>> {
  @override
  DocumentReference<Map<String, dynamic>> doc([String? yol]) =>
      _YanitsizBelge();
}

// ignore: subtype_of_sealed_class
class _YanitsizBelge extends Fake
    implements DocumentReference<Map<String, dynamic>> {
  @override
  CollectionReference<Map<String, dynamic>> collection(String yol) =>
      _YanitsizKoleksiyon();
}
