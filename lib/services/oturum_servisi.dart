import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../giris/giris_servisi.dart';
import '../screens/PostCacheService.dart';
import '../screens/VideoPlayerManager.dart';
import 'aktif_sohbet.dart';
import 'kullanici_profil_senkron.dart';
import 'sohbet_fotograflari.dart';
import 'sohbet_kisileri.dart';
import 'sohbet_taslaklari.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  OturumServisi — çevrimiçi bilgisi ve güvenli çıkış
//
//  Çıkışta iki sorun vardı:
//   • "Çevrimdışı oldu" bilgisi oturum kapandıktan SONRA yazılıyordu; artık
//     yetki olmadığı için reddediliyor, kişi çıkış yaptığı hâlde arkadaşlarına
//     hep "çevrimiçi" görünüyordu.
//   • İnternet yokken bildirim kimliğinin silinmesi bitmeden beklendiği için
//     çıkış hiç tamamlanmıyordu.
//  Şimdi ikisi tek yazmada, oturum açıkken yapılır; cevap gecikirse çıkış
//  beklemez.
// ─────────────────────────────────────────────────────────────────────────────

abstract final class OturumServisi {
  /// Son yazılan durum: uygulama öne ve arkaya geçerken aynı bilgi yeniden
  /// yazılmaz.
  static (String, bool)? _sonDurum;

  static void cevrimiciYaz(String uid, bool cevrimici, {FirebaseFirestore? db}) {
    final durum = (uid, cevrimici);
    if (_sonDurum == durum) return;
    _sonDurum = durum;
    (db ?? FirebaseFirestore.instance).collection('users').doc(uid).update({
      'isOnline': cevrimici,
      'lastSeen': FieldValue.serverTimestamp(),
      'activeChat': AktifSohbet.alan(cevrimici: cevrimici),
    }).catchError((Object e) {
      debugPrint('Çevrimiçi bilgisi yazılamadı: $e');
      // Yeni hesabın belgesi henüz oluşmamış olabilir; sonraki geçişte denenir.
      if (_sonDurum == durum) _sonDurum = null;
    });
  }

  /// Oturumu kapatır. Bu telefona artık bildirim gelmez, kişi çevrimdışı
  /// görünür ve cihazda tutulan kişi bilgileri unutulur.
  static Future<void> cikisYap({
    FirebaseAuth? auth,
    FirebaseFirestore? db,
    Duration bekleme = const Duration(seconds: 3),
  }) async {
    final a = auth ?? FirebaseAuth.instance;
    final k = a.currentUser;
    VideoPlayerManager.instance.pauseAll();
    if (k != null) {
      try {
        await (db ?? FirebaseFirestore.instance)
            .collection('users')
            .doc(k.uid)
            .update({
          'pushToken': FieldValue.delete(),
          'activeChat': FieldValue.delete(),
          'isOnline': false,
          'lastSeen': FieldValue.serverTimestamp(),
        }).timeout(bekleme);
      } catch (e) {
        // Bağlantı yok: yazma sırada kalır, kullanıcı bekletilmez.
        debugPrint('Çıkış bilgisi yazılamadı: $e');
      }
      // Sonraki Google girişinde hesap seçilebilsin.
      if (k.providerData.any((p) => p.providerId == 'google.com')) {
        unawaited(_googleCikis());
      }
    }
    await a.signOut();
    unut();
  }

  static Future<void> _googleCikis() async {
    try {
      await GirisServisi.googleHazirla();
      await GoogleSignIn.instance.signOut();
    } catch (_) {}
  }

  /// Oturuma bağlı bellek içi bilgileri temizler.
  static void unut() {
    _sonDurum = null;
    PostCacheService.instance.clearAll();
    KullaniciProfilSenkron.sifirla();
    AktifSohbet.unut();
    SohbetTaslaklari.unut();
    SohbetFotograflari.unut();
    SohbetKisileri.unut();
  }
}
