import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../notlar/not_servisi.dart';

/// Ders notlarında ve not isteklerinde duran isim / fotoğraf kopyaları.
///
/// Listeler her satır için kullanıcı belgesi okumasın diye not kaydına
/// paylaşanın adı ve fotoğrafı da yazılır. Fotoğraf değişince eski bağlantı
/// geçersiz olur: kopyalar güncellenmezse kişinin bütün notlarında kırık
/// fotoğraf ve eski ad kalır.
abstract final class ProfilKopyalari {
  static const _koleksiyonlar = ['notes', 'noteRequests'];

  /// Değişen kopyaları yazar. Arka planda çalışır; olmazsa sessizce geçilir,
  /// profil bir sonraki kayıtta yeniden denenir.
  static Future<void> guncelle({
    required String uid,
    required String ad,
    required String foto,
    FirebaseFirestore? db,
  }) async {
    if (uid.isEmpty || ad.isEmpty) return;
    final d = db ?? FirebaseFirestore.instance;
    var notDegisti = false;
    for (final koleksiyon in _koleksiyonlar) {
      try {
        final kayitlar = await d
            .collection(koleksiyon)
            .where('userId', isEqualTo: uid)
            .limit(400) // bir toplu yazmanın sınırı 500
            .get();
        final toplu = d.batch();
        var adet = 0;
        for (final b in kayitlar.docs) {
          final v = b.data();
          if (v['userAd'] == ad && v['userPhotoUrl'] == foto) continue;
          toplu.update(b.reference, {'userAd': ad, 'userPhotoUrl': foto});
          adet++;
        }
        if (adet == 0) continue;
        await toplu.commit();
        if (koleksiyon == 'notes') notDegisti = true;
      } catch (e) {
        debugPrint('Profil kopyaları güncellenemedi ($koleksiyon): $e');
      }
    }
    if (notDegisti) NotOlaylari.bildir();
  }
}
