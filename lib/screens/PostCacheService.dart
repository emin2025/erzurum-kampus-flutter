
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:erzurum_kampus/services/profil_fotografi.dart';

class UserInfo {
  final String ad;
  final String soyad;
  const UserInfo({required this.ad, required this.soyad});
  String get tamAd => '$ad $soyad';
  String get adKucuk => ad.toLowerCase();
}

class PostCacheService {
  PostCacheService._();
  static final PostCacheService instance = PostCacheService._();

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

  /// İlan düzenlendi ya da silindi: o ilana ait önbelleği unut ki
  /// kartlar ve detay eski video bilgisini göstermesin.
  void ilanDegisti(String postId) => _videoVarCache.remove(postId);

  /// Kullanıcı belgesi; uid başına oturumda bir okuma. Bağlantı hatasında
  /// sonuç tutulmaz, sonraki kart yeniden dener.
  Future<Map<String, dynamic>?> _kullaniciBelgesi(String userId) =>
      _kullaniciBelgeleri[userId] ??= () async {
        try {
          final doc = await FirebaseFirestore.instance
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
      ad: _capitalize(data['ad'] as String? ?? ''),
      soyad: _capitalize(data['soyad'] as String? ?? ''),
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
          final q = await FirebaseFirestore.instance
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

  Future<bool> toggleFavori({
    required String currentUserId,
    required String postId,
  }) async {
    final kume = await _favoriler(currentUserId);
    final suankiDurum = kume.contains(postId);
    final yeniDurum = !suankiDurum;

    // Hemen işaretle; yazma başarısız olursa geri al.
    yeniDurum ? kume.add(postId) : kume.remove(postId);

    final ref = FirebaseFirestore.instance
        .collection('users')
        .doc(currentUserId)
        .collection('favorites')
        .doc(postId);
    try {
      if (yeniDurum) {
        await ref.set({
          'postId': postId,
          'timestamp': FieldValue.serverTimestamp(),
        });
      } else {
        await ref.delete();
      }
    } catch (e) {
      suankiDurum ? kume.add(postId) : kume.remove(postId);
      rethrow;
    }

    return yeniDurum;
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
      final doc = await FirebaseFirestore.instance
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
      final doc = await FirebaseFirestore.instance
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

  // ── Yardımcı ─────────────────────────────────────────────────────────────
  static String _capitalize(String str) {
    if (str.isEmpty) return str;
    return str[0].toUpperCase() + str.substring(1).toLowerCase();
  }
}