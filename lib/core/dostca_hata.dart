import 'dart:async';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';

/// Teknik hataları kullanıcıya gösterilecek nazik cümlelere çevirir.
///
/// Ekranlar aynı hatayı aynı sözlerle anlatsın diye tek yerde durur.
abstract final class DostcaHata {
  static const baglanti =
      'İnternet bağlantını kontrol edip tekrar dener misin?';
  static const yetki =
      'Bu işlem için yetkin görünmüyor. Çıkış yapıp tekrar giriş yapmayı dener misin?';
  static const genel = 'Birazdan tekrar dener misin?';

  static String metin(Object e) {
    if (e is SocketException || e is TimeoutException) return baglanti;
    if (e is FirebaseException) {
      return switch (e.code) {
        'unavailable' || 'network-request-failed' || 'deadline-exceeded' ||
        'retry-limit-exceeded' => baglanti,
        'permission-denied' || 'unauthenticated' || 'unauthorized' => yetki,
        _ => genel,
      };
    }
    return genel;
  }

  /// Firestore yazmaları çevrimdışıyken sıraya alınır ve bağlantı gelince
  /// kendiliğinden gönderilir. Yazma [sure] içinde onaylanırsa `true`,
  /// sıraya alındıysa `false` döner; gerçek hatalar fırlatılır.
  static Future<bool> yaz(Future<void> islem,
      {Duration sure = const Duration(seconds: 12)}) async {
    try {
      await islem.timeout(sure);
      return true;
    } on TimeoutException {
      return false;
    }
  }
}
