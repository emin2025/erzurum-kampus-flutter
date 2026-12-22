import 'dart:io';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:erzurum_kampus/screens/FilterOptions.dart';
import 'package:erzurum_kampus/screens/PostUploadService.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import 'yardimci/depo.dart';

// İlan yayınlama ve düzenleme: dosyalar bulutta doğru yere gider mi, bir şey
// ters giderse geride sahipsiz dosya ya da yarım ilan kalır mı?

/// Okumaya izin verir, güncellemeyi reddeder.
class _Reddeden extends Fake implements FirebaseFirestore {
  _Reddeden(this.db);
  final FirebaseFirestore db;

  @override
  CollectionReference<Map<String, dynamic>> collection(String yol) =>
      _RedKoleksiyon(db.collection(yol));
}

// ignore: subtype_of_sealed_class
class _RedKoleksiyon extends Fake
    implements CollectionReference<Map<String, dynamic>> {
  _RedKoleksiyon(this.asil);
  final CollectionReference<Map<String, dynamic>> asil;

  @override
  DocumentReference<Map<String, dynamic>> doc([String? yol]) =>
      _RedBelge(asil.doc(yol));
}

// ignore: subtype_of_sealed_class
class _RedBelge extends Fake
    implements DocumentReference<Map<String, dynamic>> {
  _RedBelge(this.asil);
  final DocumentReference<Map<String, dynamic>> asil;

  @override
  Future<DocumentSnapshot<Map<String, dynamic>>> get([GetOptions? options]) =>
      asil.get(options);

  @override
  Future<void> update(Map<Object, Object?> data) async =>
      throw FirebaseException(plugin: 'f', code: 'permission-denied');
}

IlanVerisi _veri({
  String tur = PostType.ikinciEl,
  int? fiyat = 1500,
  String aciklama = 'Az kullanılmış masa',
  double? enlem = 39.9,
  double? boylam = 41.2,
}) => IlanVerisi(
  paylasimTuru: tur,
  kategori: 'Mobilya',
  altKategori: 'Masa',
  konum: 'Yakutiye',
  konumLat: enlem,
  konumLng: boylam,
  fiyat: fiyat,
  aciklama: aciklama,
  esyaDurumu: 'Az Kullanılmış',
  hedefKitle: 'Herkes',
  universite: 'Atatürk Üniversitesi',
  etiketler: const ['masa'],
  kayipEsyaSahibi: '',
  kayipTuru: null,
);

void main() {
  late Directory klasor;
  late FakeFirebaseFirestore db;
  late SahteDepo depo;
  late PostUploadService servis;

  File foto(String ad) {
    final f = File('${klasor.path}/$ad');
    f.writeAsBytesSync(img.encodeJpg(img.Image(width: 40, height: 30)));
    return f;
  }

  File video(String ad) =>
      File('${klasor.path}/$ad')..writeAsBytesSync(Uint8List(2048));

  Matcher hataBasligi(String baslik) => throwsA(
    isA<PostYuklemeHatasi>().having((h) => h.baslik, 'başlık', baslik),
  );

  Future<List<Map<String, dynamic>>> ilanlar() async => [
    for (final d in (await db.collection('Posts').get()).docs) d.data(),
  ];

  setUp(() {
    klasor = Directory.systemTemp.createTempSync('ilan_yukleme');
    db = FakeFirebaseFirestore();
    depo = SahteDepo();
    servis = PostUploadService(db: db, depo: depo, uid: 'ben');
  });

  tearDown(() => klasor.deleteSync(recursive: true));

  group('yeni ilan', () {
    test('fotoğraflar seçilen sırada, video kapağıyla kaydedilir', () async {
      final oranlar = <double>[];
      final asamalar = <YuklemeAsamasi>[];
      final sonuc = await servis.publishPost(
        veri: _veri(),
        resimler: [
          for (final ad in ['a.jpg', 'b.jpg', 'c.jpg', 'd.jpg', 'e.jpg'])
            ResimGirdisi.dosya(foto(ad)),
        ],
        videolar: [VideoGirdisi.dosya(video('v.mp4'), foto('kapak.jpg'))],
        onIlerleme: (o, a) {
          oranlar.add(o);
          asamalar.add(a);
        },
      );

      final ilan = (await ilanlar()).single;
      expect(ilan['documentId'], sonuc.postId);
      expect(ilan['userId'], 'ben');
      expect(ilan['durum'], IlanDurumu.aktif);
      expect(ilan['tarih'], isA<Timestamp>());
      expect(ilan['fiyat'], '1500', reason: 'eski sürümler metin okur');
      expect(ilan['fiyatSayi'], 1500);
      expect(ilan['konumLat'], 39.9);

      final resimler = (ilan['resimler'] as List).cast<String>();
      expect(resimler, hasLength(5));
      for (var i = 0; i < 5; i++) {
        expect(resimler[i], contains('_$i.jpg'), reason: 'sıra korunur');
        expect(resimler[i], contains('post_images/ben_'));
      }
      expect((ilan['videolar'] as List).single, contains('post_videos/ben_'));
      expect(
        (ilan['video_resim'] as List).single,
        contains('post_thumbnails/ben_'),
      );
      expect(sonuc.kapakResmi, resimler.first);
      expect(sonuc.kuyrukta, isFalse);

      expect(depo.dosyalar, hasLength(7));
      for (final MapEntry(:key, :value) in depo.dosyalar.entries) {
        expect(
          value?.contentType,
          key.startsWith('post_videos') ? 'video/mp4' : 'image/jpeg',
        );
      }
      expect(oranlar.last, 1);
      expect(asamalar.last, YuklemeAsamasi.kayit);
      for (var i = 1; i < oranlar.length; i++) {
        expect(oranlar[i], greaterThanOrEqualTo(oranlar[i - 1]));
      }
    });

    test('fiyatsız ve konumsuz ilan eski biçimle uyumlu yazılır', () async {
      await servis.publishPost(
        veri: _veri(
          tur: PostType.bagis,
          fiyat: null,
          enlem: null,
          boylam: null,
        ),
        resimler: const [],
        videolar: const [],
      );
      final ilan = (await ilanlar()).single;
      expect(ilan['fiyat'], '-');
      expect(ilan, isNot(contains('fiyatSayi')));
      expect(ilan, isNot(contains('konumLat')));
      expect(ilan['resimler'], isEmpty);
    });

    test('bir dosya yüklenemezse ötekiler silinir, ilan yazılmaz', () async {
      depo.hataSirasi = 3;
      await expectLater(
        servis.publishPost(
          veri: _veri(),
          resimler: [
            for (var i = 0; i < 6; i++) ResimGirdisi.dosya(foto('$i.jpg')),
          ],
          videolar: const [],
        ),
        hataBasligi('Sunucu şu an çok yoğun'),
      );
      await pumpEventQueue();
      expect(depo.dosyalar, isEmpty, reason: 'sahipsiz dosya kalmasın');
      expect(await ilanlar(), isEmpty);
    });

    test(
      'yüklerken fotoğraf telefondan silinirse kalanlar beklenmez',
      () async {
        final fotolar = [for (var i = 0; i < 20; i++) foto('$i.jpg')];
        await expectLater(
          servis.publishPost(
            veri: _veri(),
            resimler: [for (final f in fotolar) ResimGirdisi.dosya(f)],
            videolar: const [],
            onIlerleme: (_, _) {
              if (fotolar[5].existsSync()) fotolar[5].deleteSync();
            },
          ),
          hataBasligi('Bir şeyler ters gitti'),
        );
        await pumpEventQueue();
        expect(depo.baslayanlar.length, lessThan(12));
        expect(depo.dosyalar, isEmpty);
        expect(await ilanlar(), isEmpty);
      },
    );

    test('durdurulan yükleme hiçbir iz bırakmaz', () async {
      depo.takil = true;
      final iptal = YuklemeIptali();
      final is_ = servis.publishPost(
        veri: _veri(),
        resimler: [
          for (var i = 0; i < 5; i++) ResimGirdisi.dosya(foto('$i.jpg')),
        ],
        videolar: const [],
        iptal: iptal,
      );
      final bekle = expectLater(is_, hataBasligi('Yükleme durduruldu'));
      while (depo.bekleyen < 3) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(depo.baslayanlar, hasLength(3), reason: 'aynı anda en çok üç');
      iptal.iptalEt();
      await bekle;
      expect(depo.baslayanlar, hasLength(3), reason: 'yenisi başlamaz');
      expect(depo.dosyalar, isEmpty);
      expect(await ilanlar(), isEmpty);
    });

    test('oturum yoksa dosya yüklemeye hiç başlanmaz', () async {
      final oturumsuz = PostUploadService(db: db, depo: depo, uid: null);
      await expectLater(
        oturumsuz.publishPost(
          veri: _veri(),
          resimler: [ResimGirdisi.dosya(foto('a.jpg'))],
          videolar: const [],
        ),
        throwsA(isA<PostYuklemeHatasi>()),
      );
      expect(depo.baslayanlar, isEmpty);
    });
  });

  group('düzenleme', () {
    const eskiA = 'https://depo/post_images/ben_x/a.jpg';
    const eskiB = 'https://depo/post_images/ben_x/b.jpg';
    final yayin = Timestamp.fromDate(DateTime(2026, 11, 3, 10));

    setUp(() async {
      for (final url in [eskiA, eskiB]) {
        depo.dosyalar[url.substring('https://depo/'.length)] = null;
      }
      await db.collection('Posts').doc('p1').set({
        'userId': 'ben',
        'paylasimTuru': PostType.ikinciEl,
        'tarih': yayin,
        'durum': IlanDurumu.aktif,
        'konumLat': 39.9,
        'konumLng': 41.2,
        'resimler': [eskiA, eskiB],
        'videolar': <String>[],
        'video_resim': <String>[],
      });
    });

    Future<Map<String, dynamic>> oku() async =>
        (await db.collection('Posts').doc('p1').get()).data()!;

    test('çıkarılan fotoğraf silinir; yayın tarihi ve tür değişmez', () async {
      await servis.updatePost(
        postId: 'p1',
        veri: _veri(tur: PostType.bagis, enlem: null, boylam: null),
        resimler: [
          ResimGirdisi.dosya(foto('yeni.jpg')),
          ResimGirdisi.url(eskiB),
        ],
        videolar: const [],
      );
      await pumpEventQueue();
      final ilan = await oku();
      final resimler = (ilan['resimler'] as List).cast<String>();
      expect(resimler, hasLength(2));
      expect(resimler.first, contains('_0.jpg'));
      expect(resimler.last, eskiB);
      expect(ilan['tarih'], yayin, reason: 'akışta öne zıplamaz');
      expect(ilan['paylasimTuru'], PostType.ikinciEl);
      expect(ilan['guncellenmeTarihi'], isA<Timestamp>());
      expect(ilan, isNot(contains('konumLat')), reason: 'pin kaldırıldı');
      expect(depo.dosyalar.keys, isNot(contains('post_images/ben_x/a.jpg')));
      expect(depo.dosyalar.keys, contains('post_images/ben_x/b.jpg'));
    });

    test('kayıt reddedilirse yeni dosyalar silinir, eskiler durur', () async {
      final reddeden = PostUploadService(
        db: _Reddeden(db),
        depo: depo,
        uid: 'ben',
      );
      await expectLater(
        reddeden.updatePost(
          postId: 'p1',
          veri: _veri(),
          resimler: [ResimGirdisi.dosya(foto('yeni.jpg'))],
          videolar: const [],
        ),
        hataBasligi('Bu işlem için yetkin yok'),
      );
      await pumpEventQueue();
      expect(depo.dosyalar.keys, {
        'post_images/ben_x/a.jpg',
        'post_images/ben_x/b.jpg',
      });
    });

    test('başkasının ve silinmiş ilan düzenlenemez', () async {
      await db.collection('Posts').doc('p1').update({'userId': 'baska'});
      Future<void> dene(String id) => servis.updatePost(
        postId: id,
        veri: _veri(),
        resimler: [ResimGirdisi.dosya(foto('yeni.jpg'))],
        videolar: const [],
      );
      await expectLater(dene('p1'), hataBasligi('Bu ilan sana ait değil'));
      await expectLater(dene('yok'), hataBasligi('İlan bulunamadı'));
      expect(depo.baslayanlar, isEmpty);
    });
  });

  test(
    'silinen ilanın bütün dosyaları gider; eksik dosya engel olmaz',
    () async {
      depo.dosyalar['post_images/ben_x/a.jpg'] = null;
      depo.dosyalar['post_videos/ben_x/v.mp4'] = null;
      await servis.ilanMedyasiniSil({
        'resimler': [
          'https://depo/post_images/ben_x/a.jpg',
          'https://depo/post_images/ben_x/yok.jpg',
          '',
          null,
        ],
        'videolar': ['https://depo/post_videos/ben_x/v.mp4'],
        'video_resim': null,
      });
      expect(depo.dosyalar, isEmpty);
    },
  );
}
