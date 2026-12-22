import 'package:cloud_firestore/cloud_firestore.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  IletisimBilgisi — e-posta ve telefon nerede durur?
//
//  users/{uid}                 : giriş yapan herkes okuyabilir (profil ekranı)
//  users/{uid}/ozel/iletisim   : yalnızca sahibi okuyabilir (firestore.rules)
//
//  Eskiden ikisi de herkese açık belgedeydi: ekranda gösterilmese bile başka
//  bir kullanıcı e-postayı ve numarayı okuyabilirdi. Artık e-posta hep özel
//  belgede durur. Telefon da orada durur; sahibi "tüm kullanıcılara görünsün"
//  derse herkese açık belgeye [gorunurAlani] ile birlikte yazılır.
//
//  Numara aynı anda iki yerde tutulmaz; biri eskiyip diğeriyle çelişmesin.
// ─────────────────────────────────────────────────────────────────────────────

abstract final class IletisimBilgisi {
  static const koleksiyon = 'ozel';
  static const gorunurAlani = 'telefonGorunur';

  static DocumentReference<Map<String, dynamic>> ozelBelge(
    FirebaseFirestore db,
    String uid,
  ) =>
      db.collection('users').doc(uid).collection(koleksiyon).doc('iletisim');

  static String _metin(Map<String, dynamic>? veri, String alan) =>
      '${veri?[alan] ?? ''}'.trim();

  /// Profilde gösterilecek numara. Sahibi açıkça izin vermediyse boştur;
  /// eski sürümlerin sormadan yazdığı numaralar da böylece gizli kalır.
  static String gorunenTelefon(Map<String, dynamic>? profil) =>
      profil?[gorunurAlani] == true ? _metin(profil, 'telefon') : '';

  /// Sahibinin düzenleme ekranındaki numarası ve görünürlük seçimi.
  static ({String telefon, bool gorunur}) sahibine({
    required Map<String, dynamic>? profil,
    required Map<String, dynamic>? ozel,
  }) {
    // Herkese açık belgede numara varsa o daha yenidir: ya sahibi görünür
    // yaptı ya da eski bir sürümden az önce girdi.
    final acik = _metin(profil, 'telefon');
    return acik.isEmpty
        ? (telefon: _metin(ozel, 'telefon'), gorunur: false)
        : (telefon: acik, gorunur: profil?[gorunurAlani] == true);
  }

  /// Numarayı seçime göre doğru belgeye yazar, ötekinden siler.
  static void telefonuYaz(
    WriteBatch toplu, {
    required DocumentReference<Map<String, dynamic>> kullanici,
    required DocumentReference<Map<String, dynamic>> ozel,
    required String telefon,
    required bool gorunur,
  }) {
    final acik = gorunur && telefon.isNotEmpty;
    toplu
      ..set(
        kullanici,
        {
          'telefon': acik ? telefon : FieldValue.delete(),
          gorunurAlani: acik,
        },
        SetOptions(merge: true),
      )
      ..set(
        ozel,
        {
          'telefon':
              acik || telefon.isEmpty ? FieldValue.delete() : telefon,
        },
        SetOptions(merge: true),
      );
  }

  /// Eski sürümlerin herkese açık belgeye yazdıkları: özel belgeye taşınacak
  /// ve açık belgeden silinecek alanlar. Taşınacak bir şey yoksa `null`.
  ///
  /// Sunucudaki karşılığı functions/iletisim.js; ikisi aynı kuralı uygular.
  static ({Map<String, Object> ozel, Map<String, Object> acik})? tasinacaklar(
    Map<String, dynamic> profil,
  ) {
    final eposta = _metin(profil, 'email');
    final telefon = _metin(profil, 'telefon');
    final gizliTelefon = telefon.isNotEmpty && profil[gorunurAlani] != true;
    if (!profil.containsKey('email') && !gizliTelefon) return null;
    return (
      ozel: {
        if (eposta.isNotEmpty) 'email': eposta,
        if (gizliTelefon) 'telefon': telefon,
      },
      acik: {
        if (profil.containsKey('email')) 'email': FieldValue.delete(),
        if (gizliTelefon) 'telefon': FieldValue.delete(),
      },
    );
  }
}
