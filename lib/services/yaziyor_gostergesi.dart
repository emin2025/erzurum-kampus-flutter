import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  "yazıyor…" göstergesi
//
//    typing/{sohbet}/users/{yazan} : { typing: true, ts }
//
//  Yazan taraf ilk harfte haber verir, yazmayı sürdürdükçe arada bir yeniler,
//  durunca siler. Eskiden kayıt üç saniyede bir silinip yeniden yazılıyordu:
//  gösterge karşıda yanıp sönüyor, uzun bir mesaj onlarca yazma ediyordu.
//
//  Uygulama yazarken kapanırsa kayıt silinemez. Okuyan taraf bu yüzden eski
//  kaydı saymaz, yenilenmeyen göstergeyi de bir süre sonra söndürür.
// ─────────────────────────────────────────────────────────────────────────────

/// Yazan taraf.
class YaziyorYazici {
  YaziyorYazici(
    this._kayit, {
    this.tazeleme = const Duration(seconds: 8),
    this.sessizlik = const Duration(seconds: 4),
  });

  final DocumentReference<Map<String, dynamic>> _kayit;

  /// Yazma sürerken karşı tarafa en sık bu arayla haber verilir.
  final Duration tazeleme;

  /// Bu kadar süre harf yazılmazsa "durdu" sayılır.
  final Duration sessizlik;

  bool _acik = false;
  bool _yenilenebilir = false;
  Timer? _yenileme;
  Timer? _durma;

  /// Kullanıcı bir harf yazdı.
  void yaziyor() {
    if (!_acik || _yenilenebilir) {
      _acik = true;
      _yenilenebilir = false;
      _yenileme?.cancel();
      _yenileme = Timer(tazeleme, () => _yenilenebilir = true);
      _dene(_kayit.set({'typing': true, 'ts': FieldValue.serverTimestamp()}));
    }
    _durma?.cancel();
    _durma = Timer(sessizlik, durdu);
  }

  /// Mesaj gönderildi, kutu boşaldı, yazma kesildi ya da ekran kapandı.
  void durdu() {
    _yenileme?.cancel();
    _durma?.cancel();
    if (!_acik) return;
    _acik = false;
    _dene(_kayit.delete());
  }

  static void _dene(Future<void> islem) => unawaited(
    islem.catchError((Object e) {
      debugPrint('Yazıyor bilgisi yazılamadı: $e');
    }),
  );
}

/// Okuyan taraf: karşıdaki şu an yazıyor mu?
class YaziyorOkuyucu extends ValueNotifier<bool> {
  YaziyorOkuyucu(
    DocumentReference<Map<String, dynamic>> kayit, {
    this.omur = const Duration(seconds: 12),
  }) : super(false) {
    _abonelik = kayit.snapshots().listen(
      _geldi,
      onError: (Object e) => debugPrint('Yazıyor bilgisi okunamadı: $e'),
    );
  }

  /// Yenilenmeyen gösterge bu süre sonunda söner.
  final Duration omur;

  late final StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>
  _abonelik;
  Timer? _sonme;

  /// Sunucudan henüz bir şey gelmedi: eldeki kayıt geçen seferden kalmış
  /// olabilir.
  bool _ilk = true;

  void _geldi(DocumentSnapshot<Map<String, dynamic>> kayit) {
    final ilk = _ilk;
    if (!kayit.metadata.isFromCache) _ilk = false;
    _sonme?.cancel();
    if (!kayit.exists || (ilk && !_yeni(kayit.data()?['ts']))) {
      value = false;
      return;
    }
    value = true;
    _sonme = Timer(omur, () => value = false);
  }

  bool _yeni(Object? ts) =>
      ts is Timestamp &&
      DateTime.now().difference(ts.toDate()) < const Duration(seconds: 20);

  @override
  void dispose() {
    _abonelik.cancel();
    _sonme?.cancel();
    super.dispose();
  }
}
