import 'dart:async';

import 'package:erzurum_kampus/core/dostca_hata.dart';
import 'package:erzurum_kampus/screens/PostCacheService.dart';
import 'package:erzurum_kampus/widgets/kampus_bildirim.dart';
import 'package:flutter/material.dart';

/// Bir ilan favorilere eklendi ya da çıkarıldı.
typedef FavoriOlayi = ({String postId, bool favori});

/// Favori kalbi: akış kartı, ilan detayı ve profildeki Favoriler sekmesi.
///
/// Dokununca bütün ekranlarda hemen değişir, kayıt arkadan yazılır; yazılamazsa
/// geri alınır. Bağlantı yavaşken de art arda dokunulabilir: son dokunuş
/// geçerlidir. (Eskiden sunucunun cevabı bekleniyordu ve detayda favoriye
/// eklenen ilanın kalbi akışta boş kalıyordu.)
abstract final class FavoriServisi {
  static final StreamController<FavoriOlayi> _akis =
      StreamController<FavoriOlayi>.broadcast(sync: true);
  static final Map<String, _Dokunuslar> _surenler = {};

  static Stream<FavoriOlayi> get akis => _akis.stream;

  /// Kalp dolu mu? Yazması süren dokunuş, önceden okunmuş bilgiden önce gelir.
  static Future<bool> durum({
    required String uid,
    required String postId,
  }) async {
    final kayitli = await PostCacheService.instance
        .isFavori(currentUserId: uid, postId: postId);
    return _surenler[postId]?.istenen ?? kayitli;
  }

  static Future<void> degistir({
    required String uid,
    required String postId,
    required bool favori,
  }) async {
    if (uid.isEmpty || postId.isEmpty) return;
    final d = _surenler.putIfAbsent(postId, () => _Dokunuslar(!favori));
    final sira = ++d.son;
    d.istenen = favori;
    d.suren++;
    _akis.add((postId: postId, favori: favori));
    try {
      await PostCacheService.instance
          .favoriYaz(currentUserId: uid, postId: postId, favori: favori);
      d.kayitli = favori;
      if (favori && sira == d.son) _ilkFavori();
    } catch (e) {
      debugPrint('Favori yazılamadı: $e');
      // Arkasından bir daha dokunulduysa sonucu o belirler.
      if (sira != d.son) return;
      PostCacheService.instance
          .favoriIsaretle(uid, postId, d.kayitli)
          .ignore();
      _akis.add((postId: postId, favori: d.kayitli));
      KampusToast.hata(
        favori ? 'Favorilere eklenemedi' : 'Favorilerden kaldırılamadı',
        mesaj: DostcaHata.metin(e),
      );
    } finally {
      if (--d.suren == 0) _surenler.remove(postId);
    }
  }

  /// İlk favoride bir kez: nerede bulacağını söyler. Sonrasında kalbin
  /// kendisi yeterli geri bildirimdir.
  static void _ilkFavori() {
    const anahtar = 'favori.ilk';
    if (KapatilanIpuclari.durum(anahtar) ?? true) return;
    unawaited(KapatilanIpuclari.kapat(anahtar));
    KampusToast.basari(
      'Favorilerine eklendi',
      mesaj: 'Beğendiğin ilanları profilindeki Favoriler bölümünde bulursun.',
      ikon: Icons.favorite_rounded,
    );
  }
}

/// Bir ilanın kalbine, yazması henüz sürerken yapılan dokunuşlar.
class _Dokunuslar {
  _Dokunuslar(this.kayitli) : istenen = kayitli;

  /// Sunucudaki son durum: yazma reddedilirse kalp buna döner.
  bool kayitli;

  /// Son dokunuşun istediği durum.
  bool istenen;
  int son = 0;
  int suren = 0;
}
