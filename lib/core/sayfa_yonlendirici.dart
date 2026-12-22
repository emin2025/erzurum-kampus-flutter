import 'package:flutter/widgets.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  SayfaYonlendirici — bildirim ve bağlantıdan açılan sayfalar
//
//  Uygulama kapalıyken bildirime ya da paylaşılan bağlantıya dokunulunca
//  istek, açılış animasyonu sürerken gelir. Açılış bitince bütün sayfalar
//  kaldırılıp akışa geçildiği için o arada açılan sayfa kaybolabiliyordu;
//  geri tuşu da açılışa döndürüyordu.
//
//  Açılış/giriş ekranı görünürken istek bekletilir, akışa geçilince akışın
//  üstünde açılır. Oturum kapalıysa giriş yapıldıktan sonra açılır.
// ─────────────────────────────────────────────────────────────────────────────

typedef SayfaAcici = void Function(NavigatorState nav);

abstract final class SayfaYonlendirici {
  static GlobalKey<NavigatorState>? navigatorKey;

  /// Şu an ekranda olan açılış/giriş ekranları.
  static final Set<Object> _girisEkranlari = {};
  static SayfaAcici? _bekleyen;

  /// Sayfayı hemen ya da giriş ekranı kalkınca açar. Birden fazla istek
  /// beklerse sonuncusu geçerlidir.
  static void ac(SayfaAcici acici) {
    final nav = navigatorKey?.currentState;
    if (nav == null || _girisEkranlari.isNotEmpty) {
      _bekleyen = acici;
      return;
    }
    acici(nav);
  }

  static void girisAcildi(Object ekran) => _girisEkranlari.add(ekran);

  /// Giriş ekranı kalktı (akışa geçildi ya da geri dönüldü).
  static void girisKapandi(Object ekran) {
    _girisEkranlari.remove(ekran);
    if (_bekleyen == null || _girisEkranlari.isNotEmpty) return;
    // Sürmekte olan sayfa değişimi yerleşsin.
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        final acici = _bekleyen;
        if (acici == null) return;
        _bekleyen = null;
        ac(acici);
      })
      ..ensureVisualUpdate();
  }
}
