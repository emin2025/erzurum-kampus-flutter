/// Uygulama yöneticisi (Erzurum Kampüs hesabı).
///
/// Güvenlik kurallarındaki yönetici kimliğiyle aynı olmalı; değişirse
/// Firestore ve Storage kurallarındaki `yonetici()` fonksiyonu da güncellenir.
abstract final class Yonetici {
  static const uid = 'N5TiYfraLRZLTY7hrNUgHKT7t7O2';

  static bool mi(String? kullaniciUid) => kullaniciUid == uid;
}
