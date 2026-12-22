import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:erzurum_kampus/core/dostca_hata.dart';
import 'package:erzurum_kampus/core/telefon.dart';
import 'package:erzurum_kampus/core/zaman.dart';
import 'package:erzurum_kampus/screens/FilterBottomSheet.dart';
import 'package:erzurum_kampus/screens/OfferBottomSheet.dart';
import 'package:erzurum_kampus/screens/PostCacheService.dart';
import 'package:erzurum_kampus/services/engelleme_servisi.dart';
import 'package:erzurum_kampus/services/favori_ilanlar.dart';
import 'package:erzurum_kampus/services/favori_servisi.dart';
import 'package:erzurum_kampus/services/ilan_olaylari.dart';
import 'package:erzurum_kampus/services/oturum_servisi.dart';
import 'package:erzurum_kampus/services/profil_kopyalari.dart';
import 'package:erzurum_kampus/services/reklam_sdk.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Favori yazmalarını elde tutar: yavaş ya da kopuk bağlantı gibi davranır.
class _YavasDepo extends Fake implements FirebaseFirestore {
  _YavasDepo(this.asil);
  final FirebaseFirestore asil;
  final List<({bool ekle, Completer<void> sonuc})> yazmalar = [];

  @override
  CollectionReference<Map<String, dynamic>> collection(String yol) =>
      _YavasKoleksiyon(this, asil.collection(yol));
}

// ignore: subtype_of_sealed_class
class _YavasKoleksiyon extends Fake
    implements CollectionReference<Map<String, dynamic>> {
  _YavasKoleksiyon(this.depo, this.asil);
  final _YavasDepo depo;
  final CollectionReference<Map<String, dynamic>> asil;

  @override
  DocumentReference<Map<String, dynamic>> doc([String? yol]) =>
      _YavasBelge(depo, asil.doc(yol));

  @override
  Future<QuerySnapshot<Map<String, dynamic>>> get([GetOptions? options]) =>
      asil.get(options);
}

// ignore: subtype_of_sealed_class
class _YavasBelge extends Fake
    implements DocumentReference<Map<String, dynamic>> {
  _YavasBelge(this.depo, this.asil);
  final _YavasDepo depo;
  final DocumentReference<Map<String, dynamic>> asil;

  @override
  CollectionReference<Map<String, dynamic>> collection(String yol) =>
      _YavasKoleksiyon(depo, asil.collection(yol));

  Future<void> _yaz(bool ekle) {
    final sonuc = Completer<void>();
    depo.yazmalar.add((ekle: ekle, sonuc: sonuc));
    return sonuc.future;
  }

  @override
  Future<void> set(Map<String, dynamic> data, [SetOptions? options]) =>
      _yaz(true);

  @override
  Future<void> delete() => _yaz(false);
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    PostCacheService.instance.clearAll();
    PostCacheService.instance.testDb = null;
  });

  group('favori kalbi', () {
    late FakeFirebaseFirestore db;
    late _YavasDepo depo;
    late List<bool> kalp;
    late StreamSubscription<FavoriOlayi> dinleyici;

    setUp(() {
      WidgetsFlutterBinding.ensureInitialized();
      db = FakeFirebaseFirestore();
      depo = _YavasDepo(db);
      PostCacheService.instance.testDb = depo;
      kalp = [];
      dinleyici = FavoriServisi.akis.listen((o) => kalp.add(o.favori));
    });
    tearDown(() => dinleyici.cancel());

    Future<void> dokun(bool favori) =>
        FavoriServisi.degistir(uid: 'ben', postId: 'p1', favori: favori);
    Future<bool> durum() => FavoriServisi.durum(uid: 'ben', postId: 'p1');
    final ret = FirebaseException(plugin: 'f', code: 'permission-denied');

    test('yazma sürerken yeni dokunuş yok sayılmaz', () async {
      final ilk = dokun(true);
      final ikinci = dokun(false);
      expect(kalp, [true, false], reason: 'kalp her dokunuşta hemen değişir');
      expect([for (final y in depo.yazmalar) y.ekle], [true, false]);
      expect(await durum(), isFalse);
      depo.yazmalar[0].sonuc.complete();
      depo.yazmalar[1].sonuc.complete();
      await (ilk, ikinci).wait;
      expect(kalp, [true, false]);
      expect(await durum(), isFalse);
    });

    test('reddedilen favori geri alınır', () async {
      final is_ = dokun(true);
      expect(await durum(), isTrue, reason: 'sürerken kalp dolu');
      depo.yazmalar.single.sonuc.completeError(ret);
      await is_;
      expect(kalp, [true, false]);
      expect(await durum(), isFalse);
    });

    test('iki dokunuş da reddedilirse kalp ilk hâline döner', () async {
      final ilk = dokun(true), ikinci = dokun(false);
      depo.yazmalar[0].sonuc.completeError(ret);
      await ilk;
      expect(kalp, [true, false], reason: 'sonucu son dokunuş belirler');
      depo.yazmalar[1].sonuc.completeError(ret);
      await ikinci;
      expect(kalp.last, isFalse);
      expect(await durum(), isFalse);
    });

    test('ilki yazılıp ikincisi reddedilirse kalp dolu kalır', () async {
      final ilk = dokun(true), ikinci = dokun(false);
      depo.yazmalar[0].sonuc.complete();
      await ilk;
      depo.yazmalar[1].sonuc.completeError(ret);
      await ikinci;
      expect(kalp, [true, false, true]);
      expect(await durum(), isTrue);
    });
  });

  group('favorilerim listesi', () {
    late FakeFirebaseFirestore db;
    late FavoriIlanlar liste;

    setUp(() async {
      db = FakeFirebaseFirestore();
      for (var i = 0; i < 30; i++) {
        if (i != 28) {
          await db.collection('Posts').doc('p$i').set({
            'userId': i == 27 ? 'engelli' : 'satici',
            'aciklama': 'İlan $i',
            'paylasimTuru': 'İkinci El Eşya',
          });
        }
        await db.doc('users/ben/favorites/p$i').set({
          'postId': 'p$i',
          'timestamp': Timestamp.fromDate(DateTime(2026, 12, 1, 0, i)),
        });
      }
      await db.doc('users/ben/blockedUsers/engelli').set({'timestamp': 5});
      liste = FavoriIlanlar(uid: 'ben', db: db);
      await liste.yenile();
    });
    tearDown(() => liste.dispose());

    List<String?> idler() => [for (final p in liste.ilanlar) p.documentId];

    test('son eklenen üstte; silinen ve engellenen görünmez', () async {
      expect(liste.hazir, isTrue);
      expect(idler().take(3), ['p29', 'p26', 'p25']);
      expect(liste.dahaVar, isTrue);
      await liste.dahaFazla();
      expect(liste.dahaVar, isFalse);
      expect(idler(), hasLength(28));
      expect(idler().toSet(), hasLength(28));
    });

    test('başka ekrandaki değişiklikler listeye yansır', () async {
      await db.collection('Posts').doc('yeni').set({'userId': 'satici'});
      PostCacheService.instance.testDb = db;
      await FavoriServisi.degistir(uid: 'ben', postId: 'yeni', favori: true);
      await pumpEventQueue();
      expect(idler().first, 'yeni');

      await db.collection('Posts').doc('p26').update({'aciklama': 'Güncel'});
      IlanOlaylari.yayinla(const IlanDegisti('p26'));
      await pumpEventQueue();
      expect(
        liste.ilanlar.firstWhere((p) => p.documentId == 'p26').aciklama,
        'Güncel',
      );

      IlanOlaylari.yayinla(const IlanSilindi('p29'));
      await pumpEventQueue();
      expect(idler(), isNot(contains('p29')));
    });
  });

  group('engelleme', () {
    test('eski sohbet kayıtları da listelenir, engel kaldırılır', () async {
      final db = FakeFirebaseFirestore();
      await db.doc('users/ben/blockedUsers/eski').set({
        'timestamp': Timestamp.fromDate(DateTime(2025, 5)),
      });
      expect(
        await EngellemeServisi.engelle(
          benim: 'ben',
          hedef: 'yeni',
          kaynak: 'sohbet',
          db: db,
        ),
        isTrue,
      );
      Future<List<String>> liste() async => [
        for (final k in await EngellemeServisi.kayitlar('ben', db: db).first)
          k.uid,
      ];
      expect(await liste(), ['yeni', 'eski']);
      await EngellemeServisi.kaldir(benim: 'ben', hedef: 'yeni', db: db);
      expect(await liste(), ['eski']);
      expect(
        await EngellemeServisi.engelliMi(
          benim: 'ben',
          hedef: 'yeni',
          db: db,
        ).first,
        isFalse,
      );
    });
  });

  group('çıkış', () {
    test('çevrimdışı bilgisi oturum kapanmadan yazılır', () async {
      final db = FakeFirebaseFirestore();
      final auth = MockFirebaseAuth(
        signedIn: true,
        mockUser: MockUser(uid: 'ben'),
      );
      await db.doc('users/ben').set({
        'isOnline': true,
        'pushToken': 'x',
        'activeChat': 's1',
      });
      await OturumServisi.cikisYap(auth: auth, db: db);
      final veri = (await db.doc('users/ben').get()).data()!;
      expect(veri['isOnline'], isFalse);
      expect(veri, isNot(contains('pushToken')));
      expect(veri, isNot(contains('activeChat')));
      expect(auth.currentUser, isNull);
    });

    test('profil belgesi olmasa da çıkış tamamlanır', () async {
      final auth = MockFirebaseAuth(
        signedIn: true,
        mockUser: MockUser(uid: 'yok'),
      );
      await OturumServisi.cikisYap(auth: auth, db: FakeFirebaseFirestore());
      expect(auth.currentUser, isNull);
    });
  });

  test(
    'ad ve fotoğraf değişince yalnızca kendi kopyaları güncellenir',
    () async {
      final db = FakeFirebaseFirestore();
      await db.doc('notes/n1').set({'userId': 'ben', 'userAd': 'Eski'});
      await db.doc('notes/n2').set({'userId': 'baska', 'userAd': 'Eski'});
      await db.doc('noteRequests/r1').set({'userId': 'ben', 'userAd': 'Eski'});
      await ProfilKopyalari.guncelle(
        uid: 'ben',
        ad: 'Yeni Ad',
        foto: 'https://f/1.jpg',
        db: db,
      );
      Future<Object?> ad(String yol) async =>
          (await db.doc(yol).get()).data()!['userAd'];
      expect(await ad('notes/n1'), 'Yeni Ad');
      expect(await ad('noteRequests/r1'), 'Yeni Ad');
      expect(await ad('notes/n2'), 'Eski');
    },
  );

  group('telefon', () {
    test('Türkiye numarası tek biçimde yazılır', () {
      for (final s in [
        '5551234567',
        '05551234567',
        '+90 555 123 45 67',
        '90 (555) 123-45-67',
      ]) {
        expect(Telefon.denetle(s), isNull, reason: s);
        expect(Telefon.bicimle(s), '0555 123 45 67', reason: s);
      }
    });

    test('yabancı numara ve boş alan kabul edilir, eksik numara edilmez', () {
      expect(Telefon.denetle('+49 151 23456789'), isNull);
      expect(Telefon.bicimle('+49  151 23456789'), '+49 151 23456789');
      expect(Telefon.denetle(''), isNull);
      expect(Telefon.denetle(null), isNull);
      for (final s in ['555', '1551234567', '055512345678', 'abc12']) {
        expect(Telefon.denetle(s), isNotNull, reason: s);
      }
    });
  });

  group('zaman', () {
    test('üyelik eki yılın okunuşuna uyar', () {
      const ekler = {
        2020: 'den',
        2021: 'den',
        2022: 'den',
        2023: 'ten',
        2024: 'ten',
        2025: 'ten',
        2026: 'dan',
        2027: 'den',
        2028: 'den',
        2029: 'dan',
        2030: 'dan',
        2040: 'tan',
      };
      ekler.forEach((yil, ek) {
        expect(Zaman.uyelik(DateTime(yil, 3)), "Mart $yil'$ek beri üye");
      });
    });

    test('geçen süre', () {
      final an = DateTime(2026, 12, 22, 9);
      String once(DateTime t) => Zaman.once(t, simdi: an);
      expect(once(an.add(const Duration(seconds: 40))), 'az önce');
      expect(once(an.subtract(const Duration(minutes: 5))), '5 dk önce');
      expect(once(DateTime(2026, 12, 21, 20)), '13 sa önce');
      expect(once(DateTime(2026, 12, 21, 8)), 'dün');
      expect(once(DateTime(2026, 12, 18, 23)), '4 gün önce');
      expect(once(DateTime(2026, 12, 8, 9)), '2 hafta önce');
      expect(once(DateTime(2026, 4, 12)), '12 Nis');
      expect(once(DateTime(2025, 4, 12)), '12 Nis 2025');
      expect(Zaman.once(null), 'az önce');
    });
  });

  group('teklif', () {
    test('hazır teklifler yuvarlak, birbirinden farklı ve fiyattan düşük', () {
      expect(
        [for (final t in TeklifHesabi.hazirlar(1500)) t.tutar],
        [1430, 1350, 1280, 1200, 1130, 1050],
      );
      for (final fiyat in [1, 2, 3, 10, 99, 250, 999, 12500, 1000000]) {
        final tutarlar = [
          for (final t in TeklifHesabi.hazirlar(fiyat)) t.tutar,
        ];
        expect(tutarlar.toSet(), hasLength(tutarlar.length));
        expect(tutarlar.every((t) => t > 0 && t < fiyat), isTrue);
      }
      expect(TeklifHesabi.cumle(1350), contains('1.350 ₺'));
    });
  });

  test('iPhone ve Android kendi reklam birimlerini kullanır', () {
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    (String, String) birimler(TargetPlatform p) {
      debugDefaultTargetPlatformOverride = p;
      return (
        ReklamBirimi.serit.split('/').last,
        ReklamBirimi.gecis.split('/').last,
      );
    }

    expect(birimler(TargetPlatform.android), ('4881322438', '8647190518'));
    expect(birimler(TargetPlatform.iOS), ('9707258808', '3307233929'));
  });

  test('kelime araması harf ve Türkçe karakter ayırmaz', () {
    bool gecer(String s) => ilandaKelimeGeciyor(
      s,
      etiketler: ['KULAKLIK', 'Bluetooth'],
      aciklama: 'Şarjı iyi, ışığı yanıyor',
      kategori: 'Elektronik',
    );
    for (final s in ['kulaklik', 'Kulaklık', 'ISIGI', 'sarj elektronik', ' ']) {
      expect(gecer(s), isTrue, reason: s);
    }
    expect(gecer('kulaklık dolap'), isFalse);
  });

  test(
    'yanıtı geciken yazma ekranı bekletmez, gerçek hata gizlenmez',
    () async {
      const kisa = Duration(milliseconds: 10);
      expect(await DostcaHata.yaz(Future.value(), sure: kisa), isTrue);
      expect(
        await DostcaHata.yaz(Completer<void>().future, sure: kisa),
        isFalse,
      );
      await expectLater(
        DostcaHata.yaz(Future.error(StateError('x')), sure: kisa),
        throwsStateError,
      );
    },
  );
}
