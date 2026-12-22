import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  AktifSohbet — ekranda açık duran sohbet
//
//  users/{ben}.activeChat, sunucuya "bu mesaj için bildirim gönderme, kişi
//  zaten o sohbete bakıyor" der. Üç sorun vardı:
//   • A sohbetindeyken profilden B sohbeti açılıp kapanınca bilgi siliniyor,
//     A ekranda olduğu hâlde her mesajda bildirim geliyordu.
//   • Sohbetten ilana ya da profile geçilince bilgi kalıyor, o sırada gelen
//     mesaj hiç haber verilmiyordu.
//   • Uygulama sohbet açıkken kapanırsa bilgi kalıyor, sonraki açılışta o
//     kişinin mesajlarına bildirim gelmiyordu.
//  Açık sohbetler burada sırayla tutulur; değer yalnızca değişince yazılır.
// ─────────────────────────────────────────────────────────────────────────────

abstract final class AktifSohbet {
  static final List<({Object ekran, String uid, String sohbetId})> _aciklar =
      [];
  static String? _yazilan;
  static FirebaseFirestore? _db;

  /// En üstte duran sohbetin kimliği; sohbet açık değilse null.
  static String? get simdiki => _aciklar.lastOrNull?.sohbetId;

  /// [ekran] görünür oldu.
  static void goster(
    Object ekran, {
    required String uid,
    required String sohbetId,
    FirebaseFirestore? db,
  }) {
    _db = db;
    _aciklar
      ..removeWhere((a) => identical(a.ekran, ekran))
      ..add((ekran: ekran, uid: uid, sohbetId: sohbetId));
    _yaz(uid);
  }

  /// [ekran] kapandı ya da üstüne başka bir sayfa açıldı.
  static void gizle(Object ekran) {
    final i = _aciklar.indexWhere((a) => identical(a.ekran, ekran));
    if (i < 0) return;
    _yaz(_aciklar.removeAt(i).uid);
  }

  /// Çevrimiçi bilgisiyle birlikte yazılacak değer: uygulama öne gelince
  /// açık sohbet, arkaya geçince hiçbiri.
  static Object alan({required bool cevrimici}) {
    _yazilan = cevrimici ? simdiki : null;
    return _yazilan ?? FieldValue.delete();
  }

  /// Oturum kapandı.
  static void unut() {
    _aciklar.clear();
    _yazilan = null;
  }

  static void _yaz(String uid) {
    final deger = simdiki;
    if (deger == _yazilan) return;
    _yazilan = deger;
    unawaited(
      (_db ?? FirebaseFirestore.instance)
          .collection('users')
          .doc(uid)
          .update({'activeChat': deger ?? FieldValue.delete()})
          .catchError((Object e) {
            debugPrint('Açık sohbet bilgisi yazılamadı: $e');
          }),
    );
  }
}
