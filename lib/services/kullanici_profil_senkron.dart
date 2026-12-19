import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:erzurum_kampus/core/turkce.dart';
import 'package:flutter/foundation.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  KullaniciProfilSenkron — kullanıcı belgesindeki türetilmiş isim alanları
//
//  tamAd     : "Nihat Doğan"   (ad + soyad, boşlukları sadeleştirilmiş)
//  adAnahtar : "nihat dogan"   (kayıp eşya eşleştirmesinin indeksli anahtarı)
//
//  Profil düzenlemede ad/soyad değişince tamAd eskiden güncellenmiyordu;
//  ayrıca eski hesaplarda adAnahtar yok. Uygulama her açılışta bunları bir
//  kez doğrular, eksik ya da eskiyse düzeltir.
// ─────────────────────────────────────────────────────────────────────────────

abstract final class KullaniciProfilSenkron {
  static String? _senkronlananUid;

  /// ad + soyad'dan türetilen alanlar. Kayıt, profil düzenleme ve senkron
  /// aynı kuralı kullanır.
  static Map<String, String> isimAlanlari(String ad, String soyad) {
    final tamAd = Turkce.sadelestir('$ad $soyad');
    return {'tamAd': tamAd, 'adAnahtar': Turkce.aramaAnahtari(tamAd)};
  }

  /// Oturum açan kullanıcının isim alanlarını doğrular (oturum başına bir kez).
  /// Yeni kayıtta belge birkaç saniye geç oluşabilir; bu yüzden birkaç kez dener.
  static Future<void> senkronEt(String uid) async {
    if (_senkronlananUid == uid) return;
    _senkronlananUid = uid;

    final ref = FirebaseFirestore.instance.collection('users').doc(uid);
    for (var deneme = 0; deneme < 3; deneme++) {
      try {
        final veri = (await ref.get()).data();
        if (veri != null) {
          final ad    = (veri['ad'] ?? '').toString();
          final soyad = (veri['soyad'] ?? '').toString();
          if (Turkce.sadelestir('$ad $soyad').isEmpty) return;

          final degisenler = <String, String>{
            for (final alan in isimAlanlari(ad, soyad).entries)
              if (veri[alan.key] != alan.value) alan.key: alan.value,
          };
          if (degisenler.isNotEmpty) await ref.update(degisenler);
          return;
        }
      } on FirebaseException catch (e) {
        debugPrint('Profil senkronu: ${e.code}');
        if (e.code == 'permission-denied') return;
      } catch (e) {
        debugPrint('Profil senkronu: $e');
      }
      await Future<void>.delayed(const Duration(seconds: 4));
    }
    _senkronlananUid = null; // olmadı → bir sonraki oturumda yeniden denenir
  }

  /// Çıkış yapılınca çağrılır; aynı cihazda başka hesap açılırsa o da senkronlanır.
  static void sifirla() => _senkronlananUid = null;
}
