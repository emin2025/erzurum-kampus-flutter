import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:erzurum_kampus/core/dostca_hata.dart';
import 'package:erzurum_kampus/core/turkce.dart';
import 'package:erzurum_kampus/services/profil_fotografi.dart';
import 'package:flutter/foundation.dart';

class UserInfo {
  final String ad;
  final String soyad;
  const UserInfo({required this.ad, required this.soyad});
  String get tamAd => '$ad $soyad'.trim();
  String get adKucuk => Turkce.kucuk(ad);
}

class PostCacheService {
  PostCacheService._();
  static final PostCacheService instance = PostCacheService._();

  /// Yalnızca testlerde verilir.
  @visibleForTesting
  FirebaseFirestore? testDb;

  FirebaseFirestore get _db => testDb ?? FirebaseFirestore.instance;

  // ── Önbellek ──────────────────────────────────────────────────────────────
  // Değerler değil Future'lar saklanır: aynı satıcının on kartı aynı anda
  // açıldığında on ayrı istek yerine hepsi tek isteği bekler.
  final Map<String, Future<Map<String, dynamic>?>> _kullaniciBelgeleri = {};
  final Map<String, Future<Set<String>>> _favoriKumeleri = {};
  final Map<String, bool> _videoVarCache = {};

  void clearAll() {
    _kullaniciBelgeleri.clear();
    _favoriKumeleri.clear();
    _videoVarCache.clear();
  }

  /// Kullanıcı adını ya da fotoğrafını değiştirdi: bir sonraki istek yeniden
  /// okur. (Haber vermek için KullaniciOlaylari.degisti kullanılır.)
  void kullaniciDegisti(String uid) => _kullaniciBelgeleri.remove(uid);

  /// İlan düzenlendi ya da silindi: o ilana ait önbelleği unut ki
  /// kartlar ve detay eski video bilgisini göstermesin.
  void ilanDegisti(String postId) => _videoVarCache.remove(postId);

  /// Kullanıcı belgesi; uid başına oturumda bir okuma. Bağlantı hatasında
  /// sonuç tutulmaz, sonraki kart yeniden dener.
  Future<Map<String, dynamic>?> _kullaniciBelgesi(String userId) =>
      _kullaniciBelgeleri[userId] ??= () async {
        try {
          final doc = await _db
              .collection('users')
              .doc(userId)
              .get();
          return doc.data();
        } catch (e) {
          _kullaniciBelgeleri.remove(userId);
          return null;
        }
      }();

  // ══════════════════════════════════════════════════════════════════════════
  //  PROFİL FOTOĞRAFI
  // ══════════════════════════════════════════════════════════════════════════
  /// Gelen kutusu, sohbet ve profil ekranıyla aynı kural: belgedeki adres,
  /// yoksa Storage'daki eski yol (bkz. [ProfilFotografi]).
  Future<String?> getProfilUrl(String userId) async {
    if (userId.isEmpty) return null;
    return ProfilFotografi.coz(userId, await _kullaniciBelgesi(userId));
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  KULLANICI ADI
  // ══════════════════════════════════════════════════════════════════════════
  Future<UserInfo?> getKullaniciAdi(String userId) async {
    if (userId.isEmpty) return null;
    final data = await _kullaniciBelgesi(userId);
    if (data == null) return null;
    return UserInfo(
      ad: Turkce.isimFormatla('${data['ad'] ?? ''}'),
      soyad: Turkce.isimFormatla('${data['soyad'] ?? ''}'),
    );
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  FAVORİ DURUMU
  // ══════════════════════════════════════════════════════════════════════════
  /// Kullanıcının favorileri tek sorguyla bir kez okunur; kartlar bu kümeye
  /// bakar (eskiden her kart ayrı bir belge okuyordu).
  Future<Set<String>> _favoriler(String uid) =>
      _favoriKumeleri[uid] ??= () async {
        try {
          final q = await _db
              .collection('users')
              .doc(uid)
              .collection('favorites')
              .get();
          return {
            for (final d in q.docs) ...[
              d.id,
              if (d.data()['postId'] case final String id when id.isNotEmpty) id,
            ],
          };
        } catch (e) {
          _favoriKumeleri.remove(uid);
          rethrow;
        }
      }();

  Future<bool> isFavori({
    required String currentUserId,
    required String postId,
  }) async {
    if (currentUserId.isEmpty || postId.isEmpty) return false;
    try {
      return (await _favoriler(currentUserId)).contains(postId);
    } catch (e) {
      return false;
    }
  }

  /// Favoriyi yazar. Yazma hemen başlar (art arda dokunuşlar sırayla gider);
  /// kalbin ve geri almanın kuralı [FavoriServisi]'ndedir.
  Future<void> favoriYaz({
    required String currentUserId,
    required String postId,
    required bool favori,
  }) async {
    final ref = _db
        .collection('users')
        .doc(currentUserId)
        .collection('favorites')
        .doc(postId);
    // Çevrim dışıyken yazma sıraya alınır, bağlantı gelince gönderilir.
    final yazma = DostcaHata.yaz(favori
        ? ref.set({
            'postId': postId,
            'timestamp': FieldValue.serverTimestamp(),
          })
        : ref.delete());
    favoriIsaretle(currentUserId, postId, favori).ignore();
    await yazma;
  }

  /// Bellekteki favori kümesini günceller: sonradan açılan kartların kalbi
  /// doğru görünsün.
  Future<void> favoriIsaretle(String uid, String postId, bool favori) async {
    final kume = await _favoriler(uid);
    favori ? kume.add(postId) : kume.remove(postId);
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  VİDEO VAR MI
  // ══════════════════════════════════════════════════════════════════════════
  Future<bool> videoVarMi({
    required String postId,
    List<String>? videoResimFromPost,
    List<String>? videolarFromPost,
  }) async {
    if (videoResimFromPost != null && videoResimFromPost.isNotEmpty) {
      _videoVarCache[postId] = true;
      return true;
    }
    // İlan belgesi zaten elde: video bilgisi için onu yeniden okumaya gerek yok.
    if (videolarFromPost != null) return videolarFromPost.isNotEmpty;

    if (postId.isEmpty) return false;
    if (_videoVarCache.containsKey(postId)) return _videoVarCache[postId]!;

    try {
      final doc = await _db
          .collection('Posts')
          .doc(postId)
          .get();
      final videolar = doc.data()?['videolar'] as List?;
      final varMi = videolar != null && videolar.isNotEmpty;
      _videoVarCache[postId] = varMi;
      return varMi;
    } catch (e) {
      return false;
    }
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  VİDEO URL'LERİ
  // ══════════════════════════════════════════════════════════════════════════
  Future<List<String>> getVideoUrls(String postId) async {
    if (postId.isEmpty) return [];

    try {
      final doc = await _db
          .collection('Posts')
          .doc(postId)
          .get();
      if (!doc.exists) return [];
      final videolar = doc.data()?['videolar'] as List?;
      if (videolar == null || videolar.isEmpty) return [];
      return videolar.map((e) => e.toString()).toList();
    } catch (e) {
      return [];
    }
  }
}
