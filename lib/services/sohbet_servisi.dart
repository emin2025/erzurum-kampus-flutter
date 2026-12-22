import 'dart:async';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../core/dostca_hata.dart';
import '../screens/sohbet/sohbet_modeli.dart';
import 'sohbet_temizleyici.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  SohbetServisi — sohbetin bütün yazma işlemleri
//
//    chats/{a_b}/messages/{mesaj}
//    users/{kişi}/inbox/{karşı taraf}   mesaj listesindeki satır
//
//  Mesaj ile iki tarafın liste satırı TEK işlemde yazılır. Eskiden önce mesaj,
//  cevabı gelince satırlar yazılıyordu: karşı taraf sohbeti açıkken okusa bile
//  arkadan gelen satır onu yeniden "okunmamış" yapıyor, bağlantı arada
//  kesilirse mesaj gidip listede hiç görünmüyordu.
// ─────────────────────────────────────────────────────────────────────────────

class SohbetServisi {
  SohbetServisi({
    required this.benim,
    required this.diger,
    FirebaseFirestore? db,
  }) : _db = db ?? FirebaseFirestore.instance;

  final String benim;
  final String diger;
  final FirebaseFirestore _db;

  static const geriAlindiOzeti = 'Bu mesaj geri alındı';
  static const fotografOzeti = '📷 Fotoğraf';

  late final String sohbetId = SohbetTemizleyici.sohbetKimligi(benim, diger);

  late final CollectionReference<Map<String, dynamic>> mesajlar = _db
      .collection('chats')
      .doc(sohbetId)
      .collection('messages');

  DocumentReference<Map<String, dynamic>> yaziyorKaydi(String kisi) =>
      _db.collection('typing').doc(sohbetId).collection('users').doc(kisi);

  DocumentReference<Map<String, dynamic>> _satir(String sahip, String karsi) =>
      _db.collection('users').doc(sahip).collection('inbox').doc(karsi);

  /// Bu sohbetteki en yeni mesajın zamanı. Telefonun saati geri kalmışsa yeni
  /// mesaj eskilerin arasına karışmasın diye hesaba katılır.
  int enYeniZaman = 0;

  int _siradakiZaman() {
    final simdi = DateTime.now().millisecondsSinceEpoch;
    final ileride = enYeniZaman - simdi;
    // Saati günlerce ileride olan bir telefonun mesajı örnek alınmaz.
    final taban = ileride > Duration.millisecondsPerDay ? 0 : enYeniZaman + 1;
    return enYeniZaman = math.max(simdi, taban);
  }

  // ── Gönderme ───────────────────────────────────────────────────────────────

  ({String id, Future<void> onay}) metinGonder(
    String metin, {
    YanitBilgisi? yanit,
  }) => _gonder(tur: 'text', metin: metin, yanit: yanit, ozet: metin);

  ({String id, Future<void> onay}) ilanGonder(
    PostTeklif ilan, {
    String metin = '',
    YanitBilgisi? yanit,
  }) => _gonder(
    tur: 'teklif',
    metin: metin.isEmpty ? SohbetMesaji.yazisizIlan : metin,
    ilan: ilan,
    yanit: yanit,
    ozet: '${ilan.rozet}: ${ilan.baslik}',
  );

  ({String id, Future<void> onay}) fotografGonder(String url, {double? oran}) =>
      _gonder(
        tur: 'image',
        metin: '',
        fotograf: url,
        oran: oran,
        ozet: fotografOzeti,
      );

  /// `onay` sunucu kabul edince biter. İnternet yokken mesaj telefonda sıraya
  /// girer ve hemen ekranda görünür; o durumda `onay` beklemede kalır.
  ({String id, Future<void> onay}) _gonder({
    required String tur,
    required String metin,
    required String ozet,
    String? fotograf,
    double? oran,
    PostTeklif? ilan,
    YanitBilgisi? yanit,
  }) {
    final mesaj = mesajlar.doc();
    final zaman = _siradakiZaman();
    final satir = {
      'lastMessage': ozet,
      'timestamp': zaman,
      // Listede "Sen:" yazabilmek için. Eski sürümler bu alanı yazmaz;
      // zamanı satırınkiyle aynı değilse geçersizdir.
      'sonGonderen': {'uid': benim, 'ts': zaman},
    };
    final islem = _db.batch()
      ..set(mesaj, {
        'senderId': benim,
        'receiverId': diger,
        'message': metin,
        'imageUrl': fotograf,
        'resimOrani': ?oran,
        'messageType': tur,
        'postTeklif': ilan?.toMap(),
        'timestamp': zaman,
        'seen': false,
        'recalled': false,
        'messageId': mesaj.id,
        'deletedFor': <String>[],
        'replyTo': ?yanit?.toMap(),
        // Bildirimi sunucu gönderir (functions/index.js). Eski sürümler bu
        // alanı yazmaz; onların bildirimini kendileri gönderir.
        'sunucuBildirimi': true,
      })
      ..set(_satir(benim, diger), {
        ...satir,
        'otherUserId': diger,
        'seen': true,
      }, SetOptions(merge: true))
      ..set(_satir(diger, benim), {
        ...satir,
        'otherUserId': benim,
        'seen': false,
      }, SetOptions(merge: true));
    return (id: mesaj.id, onay: islem.commit());
  }

  // ── Mesaj işlemleri ────────────────────────────────────────────────────────
  //  Hepsi: sunucu onayladıysa true, çevrimdışı sıraya alındıysa false.

  /// Mesajı iki taraftan da kaldırır. Sohbetin son mesajıysa listelerdeki
  /// önizlemesi de değişir; geri alınan yazı orada okunmaya devam etmesin.
  Future<bool> geriAl(SohbetMesaji mesaj, {required bool sonMesaj}) async {
    final ulasti = DostcaHata.yaz(
      mesaj.ref.update({
        'recalled': true,
        'message': '',
        'imageUrl': null,
        'postTeklif': null,
        'messageType': 'text',
        'reactions': FieldValue.delete(),
      }),
    );
    if (sonMesaj) {
      for (final satir in [_satir(benim, diger), _satir(diger, benim)]) {
        _arkada(satir.update({'lastMessage': geriAlindiOzeti}));
      }
    }
    return ulasti;
  }

  Future<bool> tepkiVer(SohbetMesaji mesaj, String? tepki) => DostcaHata.yaz(
    mesaj.ref.update({'reactions.$benim': tepki ?? FieldValue.delete()}),
  );

  /// Yalnızca benim ekranımdan kaldırır ([geri] ile geri getirir).
  Future<bool> bendenSil(SohbetMesaji mesaj, {bool geri = false}) =>
      DostcaHata.yaz(
        mesaj.ref.update({
          'deletedFor': geri
              ? FieldValue.arrayRemove([benim])
              : FieldValue.arrayUnion([benim]),
        }),
      );

  /// Son mesajı kendimden sildiysem listemdeki önizleme de ondan önceki
  /// mesaja döner. [mesaj] null: gösterilecek mesaj kalmadı.
  void onizlemeyiYenile(SohbetMesaji? mesaj) => _arkada(
    _satir(benim, diger).update({
      'lastMessage': switch (mesaj) {
        null => '',
        SohbetMesaji(geriAlindi: true) => geriAlindiOzeti,
        SohbetMesaji(tur: MesajTuru.fotograf) => fotografOzeti,
        _ => mesaj.ozet,
      },
    }),
  );

  /// Karşıdan gelen mesajları "görüldü" yapar, listemdeki satırı okunmuş
  /// işaretler.
  void gorulduYap(Iterable<SohbetMesaji> mesajlar) {
    final refler = [for (final m in mesajlar) m.ref];
    for (var i = 0; i < refler.length; i += SohbetTemizleyici.parca) {
      final islem = _db.batch();
      for (final r in refler.skip(i).take(SohbetTemizleyici.parca)) {
        islem.update(r, {'seen': true});
      }
      _arkada(islem.commit());
    }
    satiriOkunduYap();
  }

  void satiriOkunduYap() =>
      _arkada(_satir(benim, diger).update({'seen': true}));

  /// Sonucu beklenmeyen küçük güncellemeler: satır silinmiş olabilir.
  static void _arkada(Future<void> islem) => unawaited(
    islem.catchError((Object e) {
      debugPrint('Sohbet bilgisi güncellenemedi: $e');
    }),
  );
}
