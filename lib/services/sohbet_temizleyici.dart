import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../core/dostca_hata.dart';

/// "Sohbeti temizle": mesajlar yalnızca temizleyen kişi için gizlenir
/// (`deletedFor`), karşı tarafta kalır; kişinin gelen kutusundaki satır silinir.
///
/// Sohbet ekranı ve mesaj listesi aynı kuralı kullansın diye tek yerde durur.
abstract final class SohbetTemizleyici {
  /// Firestore bir batch'te en fazla 500 işlem kabul eder.
  @visibleForTesting
  static const parca = 450;

  static String sohbetKimligi(String a, String b) =>
      a.compareTo(b) < 0 ? '${a}_$b' : '${b}_$a';

  /// Temizler. Sunucu onayladıysa `true`; çevrimdışı olduğu için işlem sıraya
  /// alındıysa `false` (bağlantı gelince kendiliğinden tamamlanır).
  /// Gerçek hatalar fırlatılır.
  static Future<bool> temizle({
    required String benim,
    required String diger,
    FirebaseFirestore? db,
  }) async {
    final firestore = db ?? FirebaseFirestore.instance;
    final mesajlar = await firestore
        .collection('chats')
        .doc(sohbetKimligi(benim, diger))
        .collection('messages')
        .get();

    final gizlenecekler = [
      for (final doc in mesajlar.docs)
        if (!((doc.data()['deletedFor'] as List?) ?? const []).contains(benim))
          doc.reference,
    ];

    // Çevrimdışıysa ilk parça sıraya girer; gerisi beklemeden sıraya eklenir.
    var cevrimici = true;
    for (var i = 0; i < gizlenecekler.length; i += parca) {
      final batch = firestore.batch();
      for (final ref in gizlenecekler.skip(i).take(parca)) {
        batch.update(ref, {
          'deletedFor': FieldValue.arrayUnion([benim]),
        });
      }
      if (cevrimici) {
        cevrimici = await DostcaHata.yaz(batch.commit());
      } else {
        unawaited(batch.commit().catchError(
            (Object e) => debugPrint('Sohbet temizleme parçası yazılamadı: $e')));
      }
    }

    final gelenKutusu = firestore
        .collection('users')
        .doc(benim)
        .collection('inbox')
        .doc(diger)
        .delete();
    if (cevrimici) {
      cevrimici = await DostcaHata.yaz(gelenKutusu);
    } else {
      unawaited(gelenKutusu.catchError(
          (Object e) => debugPrint('Gelen kutusu satırı silinemedi: $e')));
    }
    return cevrimici;
  }
}
