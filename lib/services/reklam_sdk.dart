import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  ReklamSdk — reklam SDK'sı ilk reklam gerektiğinde başlar
//
//  Eskiden main() içinde runApp'ten önce bekleniyordu: ilk kurulumda bu
//  birkaç saniye sürüyor ve uygulama o süre hiç açılmıyordu. Flutter 3.41'de
//  Dart kodu Android ana iş parçacığında çalıştığından SDK'nın kurulumu
//  (WebView, aracı ağlar) o anda ekrandaki animasyonu da takılatıyor.
//
//  Artık ilk reklam alanı kurulduğunda, kısa bir beklemeden sonra başlar:
//  akış önce kendi ilanlarını ve fotoğraflarını yükler, reklam arkadan gelir.
// ─────────────────────────────────────────────────────────────────────────────

abstract final class ReklamSdk {
  static Future<void>? _hazir;

  /// İlk çağrıda [_bekleme] sonra SDK'yı başlatır; sonraki çağrılar aynı
  /// işi bekler. Reklam yüklemeden önce `await ReklamSdk.hazir()`.
  static Future<void> hazir() => _hazir ??= () async {
        await Future<void>.delayed(_bekleme);
        try {
          await MobileAds.instance.initialize();
        } catch (_) {
          // Başlatma başarısızsa reklam isteği SDK'yı kendisi başlatmayı dener.
        }
      }();

  static const _bekleme = Duration(milliseconds: 1500);
}

/// Reklam birimleri. AdMob'da iPhone ve Android ayrı uygulamadır; her birim
/// yalnızca kendi uygulamasında reklam gösterir. (Eskiden Android de iPhone'un
/// şerit reklam kimliğini kullanıyordu.)
abstract final class ReklamBirimi {
  static bool get _ios => defaultTargetPlatform == TargetPlatform.iOS;

  /// Akış ve profildeki şerit reklam.
  static String get serit => _ios
      ? 'ca-app-pub-6471838151370976/9707258808'
      : 'ca-app-pub-6471838151370976/4881322438';

  /// İlan verirken çıkan tam sayfa reklam.
  static String get gecis => _ios
      ? 'ca-app-pub-6471838151370976/3307233929'
      : 'ca-app-pub-6471838151370976/8647190518';
}
