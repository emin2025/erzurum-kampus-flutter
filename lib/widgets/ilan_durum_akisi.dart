import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:erzurum_kampus/core/ilan_metinleri.dart';
import 'package:erzurum_kampus/services/ilan_durum_service.dart';
import 'package:erzurum_kampus/widgets/kampus_bildirim.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// İlanı "tamamlandı" yapma ve yeniden yayına alma akışı: onay, yazım,
/// bildirim. Seçenekler menüsü ve ilan detayı aynı akışı kullanır.
abstract final class IlanDurumAkisi {
  /// Onay ister, ilanı tamamlandı yapar. Döner: durum değiştiyse true.
  static Future<bool> tamamla(
    BuildContext context, {
    required String postId,
    String? paylasimTuru,
    String? kayipTuru,
    VoidCallback? onaylandi,
  }) async {
    final etiket = IlanMetinleri.tamamlandiEtiketi(paylasimTuru, kayipTuru);
    final onay = await showDialog<bool>(
      context: context,
      builder: (_) => _TamamlaOnayi(etiket: etiket),
    );
    if (onay != true) return false;
    onaylandi?.call();

    try {
      final ulasti = await IlanDurumService.instance.tamamla(postId);
      HapticFeedback.mediumImpact();
      final tebrik = IlanMetinleri.tamamlandiTebrigi(paylasimTuru, kayipTuru);
      KampusToast.basari(
        tebrik.baslik,
        mesaj: ulasti
            ? tebrik.mesaj
            : 'Bağlantın yavaş; internet gelince kaydedilecek.',
        ikon: Icons.check_circle_rounded,
        aksiyonEtiketi: 'Geri Al',
        aksiyon: () => unawaited(yenidenAc(postId, geriAlma: true)),
      );
      return true;
    } catch (e) {
      debugPrint('İlan durumu değiştirilemedi: $e');
      KampusToast.hata('İlan güncellenemedi', mesaj: _dostca(e));
      return false;
    }
  }

  /// İlanı yeniden yayına alır. Döner: durum değiştiyse true.
  static Future<bool> yenidenAc(String postId, {bool geriAlma = false}) async {
    try {
      final ulasti = await IlanDurumService.instance.yenidenAc(postId);
      if (geriAlma) {
        KampusToast.bilgi('Geri alındı',
            mesaj: 'İlanın yeniden yayında.', ikon: Icons.undo_rounded);
      } else {
        KampusToast.basari(
          'İlanın yeniden yayında',
          mesaj: ulasti
              ? 'Akışta tekrar görünüyor.'
              : 'Bağlantın yavaş; internet gelince akışa dönecek.',
          ikon: Icons.replay_rounded,
        );
      }
      return true;
    } catch (e) {
      debugPrint('İlan yeniden açılamadı: $e');
      KampusToast.hata('İlan güncellenemedi', mesaj: _dostca(e));
      return false;
    }
  }

  static String _dostca(Object e) => switch (e) {
        TimeoutException() || FirebaseException(code: 'unavailable') =>
          'İnternet bağlantını kontrol edip tekrar dener misin?',
        FirebaseException(code: 'not-found') =>
          'İlan bulunamadı; silinmiş olabilir.',
        FirebaseException(code: 'permission-denied' || 'unauthenticated') =>
          'Bu işlem için yetkin görünmüyor. Çıkış yapıp tekrar giriş yapmayı dener misin?',
        _ => 'Birazdan tekrar dener misin?',
      };
}

/// Tamamlanan ilanın fotoğrafını hafifçe soldurur (doygunluk %35).
const ColorFilter ilanTamamlandiFiltresi = ColorFilter.matrix(<double>[
  0.48819, 0.46488, 0.04693, 0, 0, //
  0.13819, 0.81488, 0.04693, 0, 0, //
  0.13819, 0.46488, 0.39693, 0, 0, //
  0, 0, 0, 1, 0, //
]);

/// "Satıldı", "Teslim Edildi"… rozeti. Fotoğrafın üstünde de okunur:
/// koyu yeşil-mavi geçiş, beyaz yazı (kontrast ≥ 5:1).
class IlanTamamlandiRozeti extends StatelessWidget {
  const IlanTamamlandiRozeti({super.key, required this.etiket, this.buyuk = false});

  final String etiket;
  final bool buyuk;

  static const _gradyan = [Color(0xFF047857), Color(0xFF0369A1)];

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: buyuk ? 14 : 11,
        vertical: buyuk ? 7 : 6,
      ),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: _gradyan,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: _gradyan.first.withValues(alpha: 0.35),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.check_circle_rounded,
              color: Colors.white, size: buyuk ? 16 : 14),
          const SizedBox(width: 5),
          Text(
            etiket,
            style: TextStyle(
              color: Colors.white,
              fontSize: buyuk ? 13 : 12,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

/// Seçenekler menüsündeki onay pencereleriyle aynı görünüm.
class _TamamlaOnayi extends StatelessWidget {
  const _TamamlaOnayi({required this.etiket});

  final String etiket;

  static const _yesil = Color(0xFF047857);

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 60,
              height: 60,
              decoration: const BoxDecoration(
                color: Color(0xFFECFDF5),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.check_circle_rounded, color: _yesil, size: 30),
            ),
            const SizedBox(height: 16),
            Text(
              '"$etiket" olarak işaretlensin mi?',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: Color(0xFF1E1B4B),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'İlan akıştan kalkar; profilinde "$etiket" rozetiyle görünmeye '
              'devam eder. İstediğin zaman yeniden yayına alabilirsin.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                color: Color(0xFF64748B),
                height: 1.5,
              ),
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context, false),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14)),
                      side: const BorderSide(color: Color(0xFFE2E8F0)),
                    ),
                    child: const Text('Vazgeç',
                        style: TextStyle(
                            color: Color(0xFF64748B), fontWeight: FontWeight.w700)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(context, true),
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                      backgroundColor: _yesil,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14)),
                    ),
                    child: const Text('Evet, İşaretle',
                        style: TextStyle(fontWeight: FontWeight.w800)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
