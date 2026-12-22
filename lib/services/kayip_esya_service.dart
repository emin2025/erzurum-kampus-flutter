import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:erzurum_kampus/core/turkce.dart';
import 'package:erzurum_kampus/screens/FilterOptions.dart';
import 'package:flutter/foundation.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  KayipEsyaService — kayıp eşya ilanı yayınlandıktan sonraki akış
//
//  "Buldum" ilanı + eşyanın üzerindeki isim:
//    1. İsim, users.adAnahtar indeksiyle aranır ("NİHAT DOĞAN", "nihat dogan"
//       ve "Nihat Doğan" aynı kişiye çıkar). Henüz anahtarı olmayan eski
//       hesaplar için tamAd'ın birkaç yazımı da denenir.
//    2. Eşleşen kişiye Erzurum Kampüs hesabından ilan kartı gider; bildirimi
//       kartı gören sunucu gönderir (functions/index.js).
//  Her kayıp eşya ilanı sahibine de durumuna uygun bir teşekkür / geçmiş
//  olsun mesajı gider.
//
//  Hiçbir hata ilan vermeyi bozmaz: her adım kendi içinde yakalanır.
// ─────────────────────────────────────────────────────────────────────────────

class KayipEsyaSonucu {
  const KayipEsyaSonucu({this.eslesenKisiSayisi = 0});

  /// İlandaki isimle eşleşip haber verilen kullanıcı sayısı.
  final int eslesenKisiSayisi;

  bool get sahibineHaberVerildi => eslesenKisiSayisi > 0;

  static const bos = KayipEsyaSonucu();
}

class KayipEsyaService {
  KayipEsyaService({FirebaseFirestore? db}) : _dbOzel = db;
  static final KayipEsyaService instance = KayipEsyaService();

  /// Mesajları gönderen "Erzurum Kampüs" destek hesabı.
  static const adminUid = 'N5TiYfraLRZLTY7hrNUgHKT7t7O2';

  /// Yaygın isimlerde gereksiz bildirim yağmurunu önlemek için üst sınır.
  static const _enFazlaEslesme = 5;

  final FirebaseFirestore? _dbOzel;
  FirebaseFirestore get _db => _dbOzel ?? FirebaseFirestore.instance;

  /// Yeni kayıp eşya ilanından sonra çağrılır.
  ///
  /// [tesekkurEt] false ise ilan sahibine mesaj gitmez (ör. düzenlemede
  /// isim sonradan eklendiğinde yalnızca sahibine haber verilir).
  Future<KayipEsyaSonucu> ilanYayinlandi({
    required String postId,
    required String ilanSahibiUid,
    required String? kayipTuru,
    required String aciklama,
    required String sahipAdi,
    String? kapakResmiUrl,
    bool tesekkurEt = true,
  }) async {
    if (postId.isEmpty || ilanSahibiUid.isEmpty) return KayipEsyaSonucu.bos;

    // Eski ilanlarda tür yok: isim alanı yalnızca bulunan eşyada anlamlıydı.
    final buldum = kayipTuru != KayipTuru.kaybettim;
    final adAra  = buldum && Turkce.aramaAnahtari(sahipAdi).contains(' ');

    var eslesenler = const <String>[];
    if (adAra) {
      try {
        eslesenler = await _sahibiBul(sahipAdi, haric: ilanSahibiUid)
            .timeout(const Duration(seconds: 8));
      } catch (e) {
        debugPrint('KayipEsyaService: sahip aranamadı → $e');
      }
    }

    final gorevler = <Future<void>>[
      for (final uid in eslesenler)
        _guvenli(() => _adminMesajiGonder(
              aliciUid : uid,
              mesaj    : '📢 Üzerinde senin adın yazan bir eşya bulundu! Hemen ilana göz at.',
              postId   : postId,
              resimUrl : kapakResmiUrl,
              aciklama : aciklama,
              mesajTuru: 'kayipEsyaAdmin',
              // Eşya sahibine bildirimi sunucu gönderir.
              bildir   : true,
            )),
      if (tesekkurEt)
        _guvenli(() => _adminMesajiGonder(
              aliciUid   : ilanSahibiUid,
              mesaj      : _ilanSahibineMesaj(buldum: buldum, eslesti: eslesenler.isNotEmpty),
              postId     : postId,
              resimUrl   : kapakResmiUrl,
              aciklama   : aciklama,
              mesajTuru  : 'text',
            )),
    ];
    await Future.wait(gorevler);

    return KayipEsyaSonucu(eslesenKisiSayisi: eslesenler.length);
  }

  // ── İsimle kullanıcı arama ─────────────────────────────────────────────────

  Future<List<String>> _sahibiBul(String ad, {required String haric}) async {
    final anahtar = Turkce.aramaAnahtari(ad);
    final bulunan = <String>{};
    final kullanicilar = _db.collection('users');

    void ekle(QuerySnapshot<Map<String, dynamic>> snap) {
      for (final d in snap.docs) {
        if (d.id == haric || d.id == adminUid) continue;
        bulunan.add(d.id);
      }
    }

    // 1) Sade anahtar (uygulamanın bu sürümünü açmış her kullanıcıda var)
    ekle(await kullanicilar
        .where('adAnahtar', isEqualTo: anahtar)
        .limit(_enFazlaEslesme)
        .get());

    // 2) Eski hesaplar: tamAd'ın olası yazımları
    if (bulunan.length < _enFazlaEslesme) {
      final sade = Turkce.sadelestir(ad);
      final yazimlar = <String>{
        sade,
        Turkce.isimFormatla(sade),
        Turkce.isimFormatla(sade, asciiKaynak: true),
        Turkce.buyuk(sade),
        Turkce.kucuk(sade),
      }.toList();
      ekle(await kullanicilar
          .where('tamAd', whereIn: yazimlar)
          .limit(_enFazlaEslesme)
          .get());
    }

    return bulunan.take(_enFazlaEslesme).toList();
  }

  // ── Mesaj metinleri ────────────────────────────────────────────────────────

  static String _ilanSahibineMesaj({required bool buldum, required bool eslesti}) {
    if (!buldum) {
      return 'Geçmiş olsun 💙 Kayıp ilanın yayında. Eşyanı gören ya da bulan '
          'biri sana hemen mesaj atabilir; bildirimlerini açık tutmayı unutma.';
    }
    if (eslesti) {
      return 'Bulduğun eşyayı paylaştığın için çok teşekkürler 🙏 Üzerindeki '
          'isimle eşleşen bir kullanıcı bulduk ve ona haber verdik. Sahibi '
          'sana ilan üzerinden mesaj atabilir.';
    }
    return 'Bulduğun eşyayı paylaştığın için çok teşekkürler 🙏 İlanın yayında; '
        'sahibi gördüğünde sana mesaj atabilecek. Eşya sahibine ulaşınca '
        'ilanını kaldırabilirsin.';
  }

  // ── Destek hesabından sohbet mesajı ────────────────────────────────────────

  Future<void> _adminMesajiGonder({
    required String aliciUid,
    required String mesaj,
    required String postId,
    required String? resimUrl,
    required String aciklama,
    required String mesajTuru,
    bool bildir = false,
  }) async {
    final chatId = aliciUid.compareTo(adminUid) < 0
        ? '${aliciUid}_$adminUid'
        : '${adminUid}_$aliciUid';

    final zaman  = DateTime.now().millisecondsSinceEpoch;
    final msgRef = _db.collection('chats').doc(chatId).collection('messages').doc();

    await msgRef.set({
      'senderId'   : adminUid,
      'receiverId' : aliciUid,
      'message'    : mesaj,
      'messageType': mesajTuru,
      'postId'     : postId,
      'resimUrl'   : resimUrl,
      'aciklama'   : aciklama,
      'timestamp'  : zaman,
      'seen'       : false,
      'messageId'  : msgRef.id,
      'deletedFor' : <String>[],
      if (bildir) 'sunucuBildirimi': true,
    });

    final batch = _db.batch()
      ..set(
        _db.collection('users').doc(adminUid).collection('inbox').doc(aliciUid),
        {
          'otherUserId': aliciUid,
          'lastMessage': mesaj,
          'timestamp'  : zaman,
          'seen'       : true,
        },
        SetOptions(merge: true),
      )
      ..set(
        _db.collection('users').doc(aliciUid).collection('inbox').doc(adminUid),
        {
          'otherUserId': adminUid,
          'lastMessage': mesaj,
          'timestamp'  : zaman,
          'seen'       : false,
        },
        SetOptions(merge: true),
      );
    await batch.commit();
  }

  // ── Yardımcılar ────────────────────────────────────────────────────────────

  static Future<void> _guvenli(Future<void> Function() islem) async {
    try {
      await islem();
    } catch (e) {
      debugPrint('KayipEsyaService: $e');
    }
  }
}
