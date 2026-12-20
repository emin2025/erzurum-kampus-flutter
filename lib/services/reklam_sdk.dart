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
