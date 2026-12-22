
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:erzurum_kampus/core/zaman.dart';
import 'package:erzurum_kampus/screens/sohbet/sohbet_modeli.dart';
import 'package:erzurum_kampus/services/aktif_sohbet.dart';
import 'package:erzurum_kampus/services/sohbet_mesajlari.dart';
import 'package:erzurum_kampus/services/sohbet_servisi.dart';
import 'package:erzurum_kampus/services/sohbet_taslaklari.dart';
import 'package:erzurum_kampus/services/yaziyor_gostergesi.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late FakeFirebaseFirestore db;
  late SohbetServisi servis;

  setUp(() {
    db = FakeFirebaseFirestore();
    servis = SohbetServisi(benim: 'ali', diger: 'bora', db: db);
  });

  Future<Map<String, dynamic>?> satir(String sahip, String karsi) async =>
      (await db.doc('users/$sahip/inbox/$karsi').get()).data();

  Future<List<SohbetMesaji>> mesajlar([String kim = 'ali']) async {
    final q = await db
        .collection('chats/ali_bora/messages')
        .orderBy('timestamp', descending: true)
        .get();
    return [for (final d in q.docs) SohbetMesaji(d, kim)];
  }

  group('gönderme', () {
    test('mesaj ve iki liste satırı birlikte yazılır', () async {
      final sonuc = servis.metinGonder('Selam');
      await sonuc.onay;
      final m = (await mesajlar()).single;
      expect(m.id, sonuc.id);
      expect(m.metin, 'Selam');
      expect(m.benden, isTrue);
      expect(m.goruldu, isFalse);
      expect(m.belge.data()!['messageId'], sonuc.id);
      expect(m.belge.data()!['sunucuBildirimi'], isTrue);

      final benimki = await satir('ali', 'bora');
      final onunki = await satir('bora', 'ali');
      expect(benimki!['seen'], isTrue);
      expect(onunki!['seen'], isFalse);
      expect(benimki['otherUserId'], 'bora');
      expect(onunki['otherUserId'], 'ali');
      expect(onunki['lastMessage'], 'Selam');
      expect(onunki['timestamp'], m.zaman);
      expect(benimki['sonGonderen'], {'uid': 'ali', 'ts': m.zaman});
    });

    test('art arda ve geri kalmış saatte sıra bozulmaz', () async {
      // Karşı tarafın saati 5 dakika ileride.
      final ileri = DateTime.now().millisecondsSinceEpoch + 5 * 60 * 1000;
      servis.enYeniZaman = ileri;
      await servis.metinGonder('bir').onay;
      await servis.metinGonder('iki').onay;
      final l = await mesajlar();
      expect([for (final m in l) m.metin], ['iki', 'bir']);
      expect(l.last.zaman, ileri + 1);
      expect(l.first.zaman, ileri + 2);
    });

    test('saati günlerce ileride bir mesaj örnek alınmaz', () async {
      final simdi = DateTime.now().millisecondsSinceEpoch;
      servis.enYeniZaman = simdi + 400 * Duration.millisecondsPerDay;
      await servis.metinGonder('bugün').onay;
      expect((await mesajlar()).single.zaman, closeTo(simdi, 60 * 1000));
    });

    test('yazısız ilan kartında yer tutucu metin görünmez', () async {
      await servis
          .ilanGonder(
            const PostTeklif(postId: 'p1', baslik: 'Bisiklet', fiyat: '1.500'),
          )
          .onay;
      final m = (await mesajlar()).single;
      expect(m.tur, MesajTuru.ilan);
      expect(m.metin, isEmpty);
      expect(m.belge.data()!['message'], 'Teklif Verdi'); // eski sürümler için
      expect((await satir('bora', 'ali'))!['lastMessage'], 'Teklif: Bisiklet');
    });
  });

  group('geri alma ve silme', () {
    test('son mesaj geri alınınca listedeki önizleme de gider', () async {
      await servis.metinGonder('gizli').onay;
      final m = (await mesajlar()).single;
      expect(await servis.geriAl(m, sonMesaj: true), isTrue);
      await pumpEventQueue();
      final sonra = (await mesajlar()).single;
      expect(sonra.geriAlindi, isTrue);
      expect(sonra.metin, isEmpty);
      for (final s in [
        await satir('ali', 'bora'),
        await satir('bora', 'ali'),
      ]) {
        expect(s!['lastMessage'], SohbetServisi.geriAlindiOzeti);
      }
    });

    test('eski bir mesaj geri alınınca önizleme değişmez', () async {
      await servis.metinGonder('ilk').onay;
      await servis.metinGonder('son').onay;
      await servis.geriAl((await mesajlar()).last, sonMesaj: false);
      await pumpEventQueue();
      expect((await satir('bora', 'ali'))!['lastMessage'], 'son');
    });

    test(
      '"benim için sil" yalnızca bende gizler, geri getirilebilir',
      () async {
        await servis.metinGonder('mesaj').onay;
        final m = (await mesajlar()).single;
        await servis.bendenSil(m);
        expect((await mesajlar()).single.bendenSilindi, isTrue);
        expect((await mesajlar('bora')).single.bendenSilindi, isFalse);
        await servis.bendenSil(m, geri: true);
        expect((await mesajlar()).single.bendenSilindi, isFalse);
      },
    );

    test('tepki verilir ve kaldırılır', () async {
      await servis.metinGonder('mesaj').onay;
      await servis.tepkiVer((await mesajlar()).single, '👍');
      expect((await mesajlar()).single.tepkim, '👍');
      await servis.tepkiVer((await mesajlar()).single, null);
      expect((await mesajlar()).single.tepkiler, isEmpty);
    });
  });

  test('görüldü: mesajlar ve satır işaretlenir', () async {
    final onun = SohbetServisi(benim: 'bora', diger: 'ali', db: db);
    await onun.metinGonder('bir').onay;
    await onun.metinGonder('iki').onay;
    servis.gorulduYap(await mesajlar());
    await pumpEventQueue();
    expect((await mesajlar()).every((m) => m.goruldu), isTrue);
    expect((await satir('ali', 'bora'))!['seen'], isTrue);
  });

  test('bozuk alanlar mesajı çökertmez', () async {
    await db.doc('chats/ali_bora/messages/x').set({
      'senderId': 'bora',
      'message': 42,
      'timestamp': 1,
      'seen': 'evet',
      'reactions': {'ali': null},
      'postTeklif': 'yok',
      'messageType': 'teklif',
      'replyTo': <String, dynamic>{},
    });
    final m = (await mesajlar()).single;
    expect(m.tur, MesajTuru.metin);
    expect(m.metin, '42');
    expect(m.goruldu, isFalse);
    expect(m.tepkiler, isEmpty);
    expect(m.yanit!.ozet, '…');
  });

  group('mesaj penceresi', () {
    CollectionReference<Map<String, dynamic>> ref() =>
        db.collection('chats/ali_bora/messages');
    Future<void> koy(int i) =>
        ref().doc('m$i').set({'senderId': 'bora', 'timestamp': 1000 + i});

    test('arada okunmamış mesaj kalırsa boşluk oluşmaz', () async {
      for (var i = 0; i < 5; i++) {
        await koy(i);
      }
      final m = SohbetMesajlari(ref(), pencere: 5, sayfa: 5)..baslat();
      addTearDown(m.dispose);
      await pumpEventQueue(times: 30);
      // Tek hamlede pencereden fazla mesaj gelir.
      final islem = db.batch();
      for (var i = 5; i < 20; i++) {
        islem.set(ref().doc('m$i'), {
          'senderId': 'bora',
          'timestamp': 1000 + i,
        });
      }
      await islem.commit();
      await pumpEventQueue(times: 60);
      while (m.dahaVar) {
        await m.eskileriYukle();
      }
      expect(
        [for (final d in m.mesajlar) d.id],
        [for (var i = 19; i >= 0; i--) 'm$i'],
      );
    });
  });

  group('yazıyor', () {
    test('yazarken bir kez yazar, durunca siler', () async {
      final kayit = servis.yaziyorKaydi('ali');
      final y = YaziyorYazici(
        kayit,
        tazeleme: const Duration(milliseconds: 500),
        sessizlik: const Duration(milliseconds: 60),
      );
      var degisim = 0;
      final a = kayit.snapshots().listen((_) => degisim++);
      await pumpEventQueue();
      degisim = 0;
      for (var i = 0; i < 5; i++) {
        y.yaziyor();
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect((await kayit.get()).exists, isTrue);
      expect(degisim, 1);
      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect((await kayit.get()).exists, isFalse);
      await a.cancel();
    });

    test('geçen seferden kalan kayıt sayılmaz, yenisi sayılır', () async {
      final kayit = servis.yaziyorKaydi('bora');
      await kayit.set({
        'typing': true,
        'ts': Timestamp.fromDate(
          DateTime.now().subtract(const Duration(hours: 1)),
        ),
      });
      final o = YaziyorOkuyucu(kayit, omur: const Duration(milliseconds: 80));
      addTearDown(o.dispose);
      await pumpEventQueue();
      expect(o.value, isFalse);
      await kayit.set({'typing': true, 'ts': Timestamp.now()});
      await pumpEventQueue();
      expect(o.value, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 140));
      expect(o.value, isFalse, reason: 'yenilenmeyen gösterge söner');
    });
  });

  group('açık sohbet', () {
    Future<Object?> alan() async {
      await pumpEventQueue();
      return (await db.doc('users/ali').get()).data()!['activeChat'];
    }

    setUp(() async {
      AktifSohbet.unut();
      await db.doc('users/ali').set({'ad': 'Ali'});
    });
    tearDown(AktifSohbet.unut);

    test('iç içe açılan sohbet kapanınca alttaki geri gelir', () async {
      final a = Object(), b = Object();
      AktifSohbet.goster(a, uid: 'ali', sohbetId: 'A', db: db);
      expect(await alan(), 'A');
      AktifSohbet.goster(b, uid: 'ali', sohbetId: 'B', db: db);
      expect(await alan(), 'B');
      AktifSohbet.gizle(a); // B üstteyken A gizlenir
      expect(await alan(), 'B');
      AktifSohbet.goster(a, uid: 'ali', sohbetId: 'A', db: db);
      AktifSohbet.gizle(b);
      expect(await alan(), 'A');
      AktifSohbet.gizle(a);
      expect(await alan(), isNull);
    });

    test('uygulama öne gelince açık sohbet, arkadayken hiçbiri', () {
      AktifSohbet.goster(Object(), uid: 'ali', sohbetId: 'A', db: db);
      expect(AktifSohbet.alan(cevrimici: false), isA<FieldValue>());
      expect(AktifSohbet.alan(cevrimici: true), 'A');
    });
  });

  test('taslak saklanır, boş metin siler', () async {
    var haber = 0;
    void say() => haber++;
    final Listenable degisim = SohbetTaslaklari.degisim..addListener(say);
    addTearDown(() {
      degisim.removeListener(say);
      SohbetTaslaklari.unut();
    });
    SohbetTaslaklari.koy('bora', 'yarım kaldı  ');
    SohbetTaslaklari.koy('bora', 'yarım kaldı');
    await pumpEventQueue();
    expect(SohbetTaslaklari.al('bora'), 'yarım kaldı');
    expect(haber, 1);
    SohbetTaslaklari.koy('bora', '   ');
    expect(SohbetTaslaklari.al('bora'), isNull);
  });

  test('gün ve kısa zaman yazıları', () {
    final simdi = DateTime(2026, 12, 22, 9);
    String gun(DateTime t) => Zaman.gun(t, simdi: simdi);
    String kisa(DateTime t) => Zaman.kisa(t, simdi: simdi);
    expect(gun(DateTime(2026, 12, 22, 1)), 'Bugün');
    expect(gun(DateTime(2026, 12, 21, 23, 59)), 'Dün');
    expect(gun(DateTime(2026, 4, 12)), '12 Nisan');
    expect(gun(DateTime(2025, 4, 12)), '12 Nisan 2025');
    expect(kisa(DateTime(2026, 12, 22, 7, 5)), '07:05');
    expect(kisa(DateTime(2026, 12, 21, 7, 5)), 'Dün');
    expect(kisa(DateTime(2026, 12, 19)), 'Cumartesi');
    expect(kisa(DateTime(2026, 12, 15)), '15 Ara');
    expect(kisa(DateTime(2025, 12, 15)), '15 Ara 2025');
  });
}
