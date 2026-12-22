import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:erzurum_kampus/core/dostca_hata.dart';
import 'package:erzurum_kampus/services/engelleme_servisi.dart';
import 'package:erzurum_kampus/widgets/kampus_bildirim.dart';
import 'package:erzurum_kampus/widgets/kampus_onay.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Engelleme ve engeli kaldırma: onay, kayıt, sonuç bildirimi.
///
/// İlan menüsü, profil, sohbet ve "Engellenen Kullanıcılar" sayfası aynı
/// soruyu sorar ve aynı sonucu gösterir.
abstract final class EngellemeAkisi {
  /// Onay ister, engeller. Engellendiyse `true`. [onaylandi], kullanıcı
  /// "Engelle"ye basınca çağrılır (gösterge döndürmek için).
  static Future<bool> engelle(
    BuildContext context, {
    required String benim,
    required String hedef,
    required String kaynak,
    VoidCallback? onaylandi,
    FirebaseFirestore? db,
  }) async {
    if (benim.isEmpty || hedef.isEmpty || benim == hedef) return false;
    final onay = await kampusOnay(
      context,
      baslik: 'Bu kişi engellensin mi?',
      mesaj: 'İlanlarını görmezsin ve sana mesaj atamaz. Engeli istediğin '
          'zaman menüdeki "Engellenen Kullanıcılar" bölümünden kaldırabilirsin.',
      onay: 'Engelle',
      tehlikeli: true,
      ikon: Icons.block_rounded,
    );
    if (!onay) return false;
    onaylandi?.call();

    try {
      final ulasti = await EngellemeServisi.engelle(
        benim: benim,
        hedef: hedef,
        kaynak: kaynak,
        db: db,
      );
      HapticFeedback.mediumImpact();
      KampusToast.bilgi(
        'Kullanıcı engellendi',
        mesaj: ulasti
            ? 'Artık ilanlarını görmeyeceksin, sana mesaj da atamaz.'
            : 'Bağlantın yavaş; engel internet gelince tamamlanacak.',
        ikon: Icons.person_off_rounded,
      );
      return true;
    } catch (e) {
      debugPrint('Engelleme başarısız: $e');
      KampusToast.hata('Kullanıcı engellenemedi', mesaj: DostcaHata.metin(e));
      return false;
    }
  }

  /// Engeli kaldırır. Kolayca geri alınabildiği için onay sorulmaz;
  /// bildirimdeki "Geri Al" ile yeniden engellenir.
  static Future<bool> kaldir({
    required String benim,
    required String hedef,
    required String kaynak,
    FirebaseFirestore? db,
  }) async {
    if (benim.isEmpty || hedef.isEmpty) return false;
    try {
      final ulasti = await EngellemeServisi.kaldir(benim: benim, hedef: hedef, db: db);
      HapticFeedback.lightImpact();
      KampusToast.basari(
        'Engel kaldırıldı',
        mesaj: ulasti
            ? 'İlanlarını yeniden görebilir, mesajlaşabilirsin.'
            : 'Bağlantın yavaş; internet gelince tamamlanacak.',
        ikon: Icons.person_rounded,
        aksiyonEtiketi: 'Geri Al',
        aksiyon: () => unawaited(
          _geriAl(benim: benim, hedef: hedef, kaynak: kaynak, db: db),
        ),
      );
      return true;
    } catch (e) {
      debugPrint('Engel kaldırılamadı: $e');
      KampusToast.hata('Engel kaldırılamadı', mesaj: DostcaHata.metin(e));
      return false;
    }
  }

  static Future<void> _geriAl({
    required String benim,
    required String hedef,
    required String kaynak,
    FirebaseFirestore? db,
  }) async {
    try {
      await EngellemeServisi.engelle(benim: benim, hedef: hedef, kaynak: kaynak, db: db);
      KampusToast.bilgi('Geri alındı',
          mesaj: 'Bu kişi yeniden engellendi.', ikon: Icons.undo_rounded);
    } catch (e) {
      debugPrint('Engel geri alınamadı: $e');
      KampusToast.hata('Geri alınamadı', mesaj: DostcaHata.metin(e));
    }
  }
}
