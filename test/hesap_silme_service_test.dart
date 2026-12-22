import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:erzurum_kampus/services/hesap_silme_service.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:firebase_storage_mocks/firebase_storage_mocks.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

const _uid = 'u1';

String _url(String yol) =>
    'https://firebasestorage.googleapis.com/v0/b/etucampusapp.appspot.com/o/'
    '${Uri.encodeComponent(yol)}?alt=media&token=abc';

/// Silinen kullanıcıya ait Storage dosyaları.
const _kullaniciDosyalari = [
  'post_images/u1_a/1.jpg',
  'post_videos/u1_a/v.mp4',
  'post_thumbnails/u1_a/k.jpg',
  'notes/u1/n1/not.pdf',
  'notes/u1/n1/kapak.jpg',
  'notes/u1/n1/preview_0.jpg',
  'notes/u1/n1/resim_0.jpg',
  'notes/u1/n2/not.pdf',
  'notes/u1/n2/kilitli/resim_1.jpg',
  'profil_images/u1_.jpg',
];
const _baskasininDosyasi = 'post_images/u2_b/1.jpg';

// MockUser kendi alanlarını değiştirilebilir tutuyor; test yardımcısı için sorun değil.
// ignore: must_be_immutable
class _SilinemeyenKullanici extends MockUser {
  _SilinemeyenKullanici() : super(uid: _uid, email: 'ayse@ornek.com');

  @override
  Future<void> delete() async =>
      throw FirebaseAuthException(code: 'requires-recent-login');
}

void main() {
  late FakeFirebaseFirestore db;
  late MockFirebaseStorage storage;
  late MockFirebaseAuth auth;
  late HesapSilmeService servis;

  Future<void> tohumla() async {
    await db.collection('users').doc(_uid).set({
      'ad': 'Ayşe',
      'soyad': 'Kaya',
      'pushToken': 'gizli-token',
      'isOnline': true,
      'profilResmiUrl': _url('profil_images/u1_.jpg'),
    });
    final kullanici = db.collection('users').doc(_uid);
    await kullanici.collection('ozel').doc('iletisim').set({
      'email': 'ayse@ornek.com',
      'telefon': '05551112233',
    });
    await kullanici.collection('favorites').doc('p2').set({'ts': 1});
    await kullanici.collection('inbox').doc('u2').set({'otherUserId': 'u2'});
    await kullanici
        .collection('notePdfs')
        .doc('n2')
        .set({'url': _url('notes/u1/n2/not.pdf')});

    await db.collection('Posts').doc('p1').set({
      'userId': _uid,
      'baslik': 'Masa lambası',
      'resimler': [_url('post_images/u1_a/1.jpg')],
      'videolar': [_url('post_videos/u1_a/v.mp4')],
      'video_resim': [_url('post_thumbnails/u1_a/k.jpg')],
    });
    await db.collection('Posts').doc('p2').set({
      'userId': 'u2',
      'resimler': [_url(_baskasininDosyasi)],
    });

    await db.collection('notes').doc('n1').set({
      'userId': _uid,
      'paylasimTuru': 'ucretsiz',
      'dosyaUrl': _url('notes/u1/n1/not.pdf'),
      'kapakResmiUrl': _url('notes/u1/n1/kapak.jpg'),
      'previewResimler': [_url('notes/u1/n1/preview_0.jpg')],
      'resimler': [_url('notes/u1/n1/resim_0.jpg')],
    });
    await db.collection('notes').doc('n2').set({
      'userId': _uid,
      'paylasimTuru': 'satis',
    });
    await db
        .collection('notes')
        .doc('n2')
        .collection('private')
        .doc('dosya')
        .set({
      'url': _url('notes/u1/n2/not.pdf'),
      'resimler': [_url('notes/u1/n2/kilitli/resim_1.jpg')],
    });
    await db.collection('noteRequests').doc('r1').set({'userId': _uid});

    await db
        .collection('chats')
        .doc('u1_u2')
        .collection('messages')
        .doc('m1')
        .set({'senderId': _uid, 'text': 'Merhaba'});

    for (final yol in [..._kullaniciDosyalari, _baskasininDosyasi]) {
      await storage.ref(yol).putData(Uint8List(4));
    }
  }

  bool dosyaVar(String yol) =>
      storage.storedDataMap.keys.any((k) => k == yol || k == '/$yol');

  Future<bool> belgeVar(String yol) async => (await db.doc(yol).get()).exists;

  DocumentReference<Map<String, dynamic>> arsiv() =>
      db.collection(HesapSilmeService.arsivKoleksiyonu).doc(_uid);

  Future<void> sureyiDoldur({int gunOnce = 31}) => arsiv().update({
        'talepTarihi': Timestamp.fromDate(
            DateTime.now().subtract(Duration(days: gunOnce))),
      });

  setUp(() async {
    db = FakeFirebaseFirestore();
    storage = MockFirebaseStorage();
    auth = MockFirebaseAuth(
      mockUser: MockUser(uid: _uid, email: 'ayse@ornek.com'),
      signedIn: true,
    );
    servis = HesapSilmeService(db: db, storage: storage, auth: auth);
    await tohumla();
  });

  group('Hesap silme', () {
    test('veriyi arşivler, asılları kaldırır, dosyaları ve sohbetleri bırakır',
        () async {
      final adimlar = <HesapSilmeAdimi>[];
      final sonuc = await servis.sil(auth.currentUser!, adim: adimlar.add);

      expect(sonuc, HesapSilmeSonucu.silindi);
      expect(adimlar, HesapSilmeAdimi.values);

      // Uygulamadan kalkanlar
      expect(await belgeVar('Posts/p1'), isFalse);
      expect(await belgeVar('notes/n1'), isFalse);
      expect(await belgeVar('notes/n2'), isFalse);
      expect(await belgeVar('notes/n2/private/dosya'), isFalse);
      expect(await belgeVar('noteRequests/r1'), isFalse);
      expect(await belgeVar('users/u1'), isFalse);
      expect(await belgeVar('users/u1/ozel/iletisim'), isFalse);
      expect(await belgeVar('users/u1/favorites/p2'), isFalse);
      expect(await belgeVar('users/u1/inbox/u2'), isFalse);
      expect(await belgeVar('users/u1/notePdfs/n2'), isFalse);

      // Dokunulmayanlar
      expect(await belgeVar('Posts/p2'), isTrue, reason: 'başkasının ilanı');
      expect(await belgeVar('chats/u1_u2/messages/m1'), isTrue,
          reason: 'sohbetler delil olarak kalır');
      for (final yol in [..._kullaniciDosyalari, _baskasininDosyasi]) {
        expect(dosyaVar(yol), isTrue, reason: '$yol 30 gün saklanmalı');
      }

      // Arşiv
      final veri = (await arsiv().get()).data()!;
      expect(veri['durum'], 'beklemede');
      expect(veri['adSoyad'], 'Ayşe Kaya');
      expect(veri['email'], 'ayse@ornek.com');
      expect(veri['talepTarihi'], isA<Timestamp>());
      expect(veri['saklamaGunu'], 30);
      final profil = veri['profil'] as Map<String, dynamic>;
      expect(profil.containsKey('pushToken'), isFalse);
      expect(profil.containsKey('isOnline'), isFalse);
      expect(veri['sayilar'], {
        'ilan': 1,
        'not': 2,
        'notTalebi': 1,
        'iletisim': 1,
        'favori': 1,
        'gelenKutusu': 1,
        'notPdf': 1,
        'notDosyasi': 1,
      });

      final kayitlar =
          await arsiv().collection(HesapSilmeService.kayitKoleksiyonu).get();
      expect(kayitlar.docs, hasLength(9));
      final iletisim =
          kayitlar.docs.singleWhere((d) => d['tur'] == 'iletisim').data();
      expect((iletisim['veri'] as Map)['telefon'], '05551112233');
      final ilan = kayitlar.docs.singleWhere((d) => d.id == 'Posts|p1').data();
      expect(ilan['yol'], 'Posts/p1');
      expect((ilan['veri'] as Map)['baslik'], 'Masa lambası');
      expect(ilan['medya'], hasLength(3));
    });

    test('giriş hesabı silinemezse oturumu kapatır ve arşive not düşer',
        () async {
      final kullanici = _SilinemeyenKullanici();
      final sonuc = await servis.sil(kullanici);

      expect(sonuc, HesapSilmeSonucu.oturumKapatildi);
      expect(auth.currentUser, isNull);
      final veri = (await arsiv().get()).data()!;
      expect(veri['durum'], 'beklemede');
      expect(veri['authSilinemedi'], isTrue);
      expect(veri['authHatasi'], 'requires-recent-login');
      expect(await belgeVar('Posts/p1'), isFalse);
    });
  });

  group('Dosya sahipliği', () {
    test('indirme bağlantısından yolu çıkarır', () {
      expect(HesapSilmeService.depolamaYolu(_url('post_images/u1_a/1.jpg')),
          'post_images/u1_a/1.jpg');
      expect(HesapSilmeService.depolamaYolu('https://ornek.com/resim.jpg'),
          isNull);
      expect(HesapSilmeService.depolamaYolu(_url('notes/u1/../u2/not.pdf')),
          isNull);
    });

    test('yalnızca hesabın kendi klasörlerini kabul eder', () {
      bool sahip(String yol) => HesapSilmeService.hesabinDosyasi('u1', yol);
      expect(sahip('post_images/u1_abc/1.jpg'), isTrue);
      expect(sahip('post_videos/u1_abc/1.mp4'), isTrue);
      expect(sahip('post_thumbnails/u1_abc/1.jpg'), isTrue);
      expect(sahip('notes/u1/n1/not.pdf'), isTrue);
      expect(sahip('profil_images/u1_.jpg'), isTrue);
      expect(sahip('post_images/u2_abc/1.jpg'), isFalse);
      expect(sahip('post_images/u10_abc/1.jpg'), isFalse);
      expect(sahip('notes/u10/n1/not.pdf'), isFalse);
      expect(sahip('profil_images/u2_.jpg'), isFalse);
      expect(HesapSilmeService.hesabinDosyasi('', 'notes//x'), isFalse);
    });
  });

  group('Süresi dolan arşiv temizliği', () {
    test('30 gün dolmadan hiçbir şeye dokunmaz', () async {
      await servis.sil(auth.currentUser!);
      await sureyiDoldur(gunOnce: 29);

      expect(await servis.suresiDolanlariTemizle(), 0);
      expect((await arsiv().get()).exists, isTrue);
      expect(_kullaniciDosyalari.every(dosyaVar), isTrue);
    });

    test('süre dolunca arşivi ve kullanıcının dosyalarını kalıcı siler',
        () async {
      await servis.sil(auth.currentUser!);
      await sureyiDoldur();

      expect(await servis.suresiDolanlariTemizle(), 1);
      expect((await arsiv().get()).exists, isFalse);
      final kalan =
          await arsiv().collection(HesapSilmeService.kayitKoleksiyonu).get();
      expect(kalan.docs, isEmpty);
      for (final yol in _kullaniciDosyalari) {
        expect(dosyaVar(yol), isFalse, reason: '$yol silinmeliydi');
      }
      expect(dosyaVar(_baskasininDosyasi), isTrue);
    });

    test('bekletme işaretli arşivi korur', () async {
      await servis.sil(auth.currentUser!);
      await sureyiDoldur(gunOnce: 90);
      await arsiv().update({'bekletme': true});

      expect(await servis.suresiDolanlariTemizle(), 0);
      expect((await arsiv().get()).exists, isTrue);
      expect(_kullaniciDosyalari.every(dosyaVar), isTrue);
    });

    test('yarıda kalmış silmede yalnızca arşiv kopyasını kaldırır', () async {
      await servis.sil(auth.currentUser!);
      await arsiv().update({'durum': 'hazirlaniyor'});
      await sureyiDoldur();

      expect(await servis.suresiDolanlariTemizle(), 1);
      expect((await arsiv().get()).exists, isFalse);
      expect(_kullaniciDosyalari.every(dosyaVar), isTrue,
          reason: 'hesap hâlâ kullanımda olabilir');
    });

    test('arşive yazılmış başkasının dosya bağlantısını silmez', () async {
      // Kötü niyetli biri ilanına başkasının fotoğraf bağlantısını koymuş.
      await db.collection('Posts').doc('p1').update({
        'resimler': [
          _url('post_images/u1_a/1.jpg'),
          _url(_baskasininDosyasi),
        ],
      });
      await servis.sil(auth.currentUser!);
      await sureyiDoldur();

      expect(await servis.suresiDolanlariTemizle(), 1);
      expect(dosyaVar('post_images/u1_a/1.jpg'), isFalse);
      expect(dosyaVar(_baskasininDosyasi), isTrue);
    });

    test('giriş hesabı silinemediyse profil fotoğrafına dokunmaz', () async {
      await servis.sil(_SilinemeyenKullanici());
      await sureyiDoldur();

      expect(await servis.suresiDolanlariTemizle(), 1);
      expect(dosyaVar('profil_images/u1_.jpg'), isTrue);
      expect(dosyaVar('post_images/u1_a/1.jpg'), isFalse);
    });
  });
}
