import 'dart:async';

import '../notlar/not_servisi.dart';
import '../screens/PostCacheService.dart';
import 'profil_fotografi.dart';
import 'sohbet_kisileri.dart';

/// "Bu kullanıcının adı ya da fotoğrafı değişti" haberi.
///
/// Kartlar, akışın üst çubuğu ve mesaj listesi kişi bilgisini oturum boyunca
/// önbellekte tutar. Profil düzenlenince eski ad ve fotoğraf uygulama kapanana
/// kadar görünmeye devam ediyordu; artık bilgiyi değiştiren ekran buradan haber
/// verir, gösteren yerler kendini yeniler.
abstract final class KullaniciOlaylari {
  static final StreamController<String> _akis =
      StreamController<String>.broadcast();

  /// Değişen kullanıcının uid'i.
  static Stream<String> get akis => _akis.stream;

  static void degisti(String uid) {
    if (uid.isEmpty) return;
    PostCacheService.instance.kullaniciDegisti(uid);
    ProfilFotografi.unut(uid);
    SohbetKisileri.unut(uid);
    NotServisi.instance.kisiDegisti(uid);
    _akis.add(uid);
  }
}
