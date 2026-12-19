import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../core/dostca_hata.dart';
import '../core/yonetici.dart';
import '../screens/PostOptionsBottomSheet.dart' show SikayetPenceresi, SikayetVerisi;
import 'kampus_bildirim.dart';

/// Bir kullanıcıyı (profilden ya da sohbetten) şikâyet etme akışı.
///
/// Şikâyetler `UserReports` koleksiyonuna yazılır. Sohbetten gelen
/// şikâyete `chatId` eklenir; böylece ekip, mesajlar silinse bile hangi
/// konuşmaya bakacağını bilir (hesap silinince mesajlar karşı tarafta kalır).
abstract final class KullaniciSikayeti {
  static const koleksiyon = 'UserReports';

  /// Şikâyet penceresini açar ve sonucu kaydeder. Gönderildiyse `true`.
  static Future<bool> bildir(
    BuildContext context, {
    required String hedefUid,
    String? sohbetId,
    FirebaseFirestore? db,
    FirebaseAuth? auth,
  }) async {
    final uid = (auth ?? FirebaseAuth.instance).currentUser?.uid;
    if (uid == null) {
      KampusToast.bilgi('Önce giriş yapman gerekiyor');
      return false;
    }
    if (uid == hedefUid || hedefUid.isEmpty) return false;
    if (Yonetici.mi(hedefUid)) {
      KampusToast.bilgi('Bu hesap Kampüs ekibine ait',
          mesaj: 'Bir sorun yaşadıysan buradan yazman yeterli, seni dinliyoruz.');
      return false;
    }

    final veri = await showDialog<SikayetVerisi>(
      context: context,
      builder: (_) =>
          const SikayetPenceresi(targetType: 'Kullanıcı', kullanici: true),
    );
    if (veri == null) return false;

    final firestore = db ?? FirebaseFirestore.instance;
    try {
      if (await _dahaOnceBildirildi(firestore, uid, hedefUid)) {
        KampusToast.bilgi(
          'Bu kişiyi zaten bildirmişsin',
          mesaj: 'Ekibimiz inceliyor; tekrar bildirmene gerek yok.',
          ikon: Icons.flag_rounded,
        );
        return false;
      }
      final ulasti = await DostcaHata.yaz(firestore.collection(koleksiyon).add({
        'reportedUserId': hedefUid,
        'reporterUserId': uid,
        'reason':         veri.fullReason,
        'mainCategory':   veri.mainCategory,
        'subCategory':    veri.subCategory,
        'detail':         veri.detail,
        'targetType':     'user',
        'kaynak':         sohbetId != null ? 'sohbet' : 'profil',
        'chatId':         ?sohbetId,
        'timestamp':      FieldValue.serverTimestamp(),
        'status':         'Bekliyor',
      }));
      KampusToast.basari(
        'Bildirimin bize ulaştı',
        mesaj: ulasti
            ? 'Ekibimiz en kısa sürede inceleyecek. İstersen bu kişiyi engelleyebilirsin de.'
            : 'Bağlantın yavaş; bildirimin internet gelince otomatik iletilecek.',
        ikon: Icons.flag_rounded,
      );
      return true;
    } catch (e) {
      debugPrint('Kullanıcı şikâyeti gönderilemedi: $e');
      KampusToast.hata('Bildirimin gönderilemedi', mesaj: DostcaHata.metin(e));
      return false;
    }
  }

  /// Aynı kişinin aynı kullanıcıyı ikinci kez bildirmesini önler. Sorgu
  /// başarısız olursa bildirim yine gönderilir: tekrar eden bir bildirim,
  /// hiç ulaşmayan bir bildirimden iyidir.
  static Future<bool> _dahaOnceBildirildi(
      FirebaseFirestore db, String uid, String hedefUid) async {
    try {
      final onceki = await db.collection(koleksiyon)
          .where('reportedUserId', isEqualTo: hedefUid)
          .where('reporterUserId', isEqualTo: uid)
          .limit(1)
          .get()
          .timeout(const Duration(seconds: 6));
      return onceki.docs.isNotEmpty;
    } catch (e) {
      debugPrint('Önceki şikâyet kontrol edilemedi: $e');
      return false;
    }
  }
}
