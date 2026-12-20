import 'package:firebase_storage/firebase_storage.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  ProfilFotografi — bir kullanıcının profil fotoğrafını bulmanın tek kuralı
//
//  1. users/{uid}.profilResmiUrl   (profil düzenlemede yüklenen)
//  2. users/{uid}.photoUrl         (Google ile girişten gelen)
//  3. Storage: profil_images/{uid}_.jpg  (adresi belgeye yazılmamış eski hesaplar)
//
//  Kayıt sırasında profilResmiUrl boş metin olarak yazılıyor. Bazı ekranlar
//  bu boş adresi "fotoğraf var" sayıp boş avatar çiziyordu; gelen kutusu ve
//  sohbet ise doğru kuralı kullanıyordu. Bütün ekranlar artık buradan okur.
// ─────────────────────────────────────────────────────────────────────────────

abstract final class ProfilFotografi {
  /// Storage aramaları: uid başına uygulama oturumunda en fazla bir istek.
  /// Aynı anda soran ekranlar aynı isteği bekler.
  static final _depoAramalari = <String, Future<String?>>{};

  static String? _adres(Object? v) {
    if (v is! String) return null;
    final s = v.trim();
    return s.startsWith('http') ? s : null;
  }

  /// Kullanıcı belgesinde yazılı adres; yoksa null.
  static String? belgeden(Map<String, dynamic>? veri) => veri == null
      ? null
      : _adres(veri['profilResmiUrl']) ?? _adres(veri['photoUrl']);

  /// Belgede adres yoksa Storage'daki eski yolu arar.
  /// Dosya yoksa sonuç (null) hatırlanır; bağlantı hatasında bir sonraki
  /// çağrı yeniden dener.
  static Future<String?> depodan(String uid) {
    if (uid.isEmpty) return Future.value(null);
    return _depoAramalari[uid] ??= () async {
      try {
        return await FirebaseStorage.instance
            .ref('profil_images/${uid}_.jpg')
            .getDownloadURL();
      } on FirebaseException catch (e) {
        if (e.code != 'object-not-found' && e.code != 'unauthorized') {
          _depoAramalari.remove(uid);
        }
        return null;
      } catch (_) {
        _depoAramalari.remove(uid);
        return null;
      }
    }();
  }

  /// Belge verisi elindeyse önce ona bakar, yoksa Storage'a.
  static Future<String?> coz(String uid, Map<String, dynamic>? veri) async =>
      belgeden(veri) ?? await depodan(uid);

  /// Kullanıcı fotoğrafını değiştirdi: eski arama sonucunu unut.
  static void unut(String uid) => _depoAramalari.remove(uid);
}
