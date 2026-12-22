import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/dostca_hata.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  EngellemeServisi — bir kullanıcıyı engellemenin tek kuralı
//
//  users/{ben}/blockedUsers/{engellenen}
//    blockedUserId : engellenen kişi
//    blockedAt     : ne zaman
//    source        : nereden (profil | ilan | sohbet)
//
//  Sohbet ekranı eskiden yalnızca `timestamp` yazıyordu; "Engellenen
//  Kullanıcılar" sayfası `blockedAt`e göre sıraladığı için sohbetten
//  engellenen kişi listede hiç görünmüyor ve oradan engeli kaldırılamıyordu.
//  Liste artık sıralamayı kendisi yapar, eski kayıtlar da görünür.
// ─────────────────────────────────────────────────────────────────────────────

class EngelKaydi {
  const EngelKaydi({required this.uid, required this.tarih});
  final String uid;
  final DateTime? tarih;
}

abstract final class EngellemeServisi {
  static CollectionReference<Map<String, dynamic>> _liste(
          FirebaseFirestore? db, String benim) =>
      (db ?? FirebaseFirestore.instance)
          .collection('users')
          .doc(benim)
          .collection('blockedUsers');

  /// Engeller. Sunucu onayladıysa `true`, çevrimdışı olduğu için sıraya
  /// alındıysa `false` (bağlantı gelince tamamlanır). Gerçek hatalar fırlatılır.
  static Future<bool> engelle({
    required String benim,
    required String hedef,
    required String kaynak,
    FirebaseFirestore? db,
  }) =>
      DostcaHata.yaz(_liste(db, benim).doc(hedef).set({
        'blockedUserId': hedef,
        'blockedAt': FieldValue.serverTimestamp(),
        'source': kaynak,
      }));

  static Future<bool> kaldir({
    required String benim,
    required String hedef,
    FirebaseFirestore? db,
  }) =>
      DostcaHata.yaz(_liste(db, benim).doc(hedef).delete());

  /// Bu kişiyi engelledim mi? (canlı)
  static Stream<bool> engelliMi({
    required String benim,
    required String hedef,
    FirebaseFirestore? db,
  }) =>
      _liste(db, benim).doc(hedef).snapshots().map((s) => s.exists);

  /// Engellediklerim, en son engellenen en üstte (canlı).
  static Stream<List<EngelKaydi>> kayitlar(String benim,
          {FirebaseFirestore? db}) =>
      _liste(db, benim).snapshots().map((q) => sirala([
            for (final d in q.docs) EngelKaydi(uid: d.id, tarih: tarihi(d.data())),
          ]));

  /// Yeni kayıtlarda `blockedAt`, eski sohbet kayıtlarında `timestamp`.
  static DateTime? tarihi(Map<String, dynamic> veri) {
    final v = veri['blockedAt'] ?? veri['timestamp'];
    if (v is Timestamp) return v.toDate();
    if (v is int) return DateTime.fromMillisecondsSinceEpoch(v);
    return null;
  }

  /// Tarihi henüz sunucudan gelmeyen (az önce engellenen) kayıt en üstte.
  static List<EngelKaydi> sirala(List<EngelKaydi> kayitlar) =>
      kayitlar
        ..sort((a, b) {
          final ta = a.tarih, tb = b.tarih;
          if (ta == null && tb == null) return a.uid.compareTo(b.uid);
          if (ta == null) return -1;
          if (tb == null) return 1;
          return tb.compareTo(ta);
        });
}
