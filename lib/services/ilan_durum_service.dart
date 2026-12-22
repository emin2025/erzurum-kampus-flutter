import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:erzurum_kampus/screens/FilterOptions.dart';
import 'package:erzurum_kampus/services/ilan_olaylari.dart';
import 'package:flutter/foundation.dart';

/// İlanın yaşam döngüsü: aktif ⇄ tamamlandı.
///
/// Tamamlanan ilan (satıldı, teslim edildi, sahibine ulaştı, bulundu) akıştan
/// kalkar, sahibinin profilinde rozetiyle görünmeye devam eder ve istenirse
/// yeniden yayına alınır. Silmekten farkı: geçmiş ve sohbetlerdeki ilan
/// bağlantıları bozulmaz.
class IlanDurumService {
  IlanDurumService({FirebaseFirestore? db}) : _dbOzel = db;

  static IlanDurumService? _tek;
  static IlanDurumService get instance => _tek ??= IlanDurumService();

  /// Testler sahte veriyle çalışan servisi verir; `null` eskisine döner.
  @visibleForTesting
  static set testServisi(IlanDurumService? servis) => _tek = servis;

  final FirebaseFirestore? _dbOzel;
  FirebaseFirestore get _db => _dbOzel ?? FirebaseFirestore.instance;

  static const _zamanAsimi = Duration(seconds: 12);

  /// İlanı "tamamlandı" yapar. Döner: true → sunucuya ulaştı, false →
  /// çevrim dışı; bağlantı gelince kendiliğinden gönderilecek.
  Future<bool> tamamla(String postId) => _degistir(postId, IlanDurumu.tamamlandi, {
        'durum': IlanDurumu.tamamlandi,
        'tamamlanmaTarihi': FieldValue.serverTimestamp(),
      });

  /// İlanı yeniden yayına alır.
  Future<bool> yenidenAc(String postId) => _degistir(postId, IlanDurumu.aktif, {
        'durum': IlanDurumu.aktif,
        'tamamlanmaTarihi': FieldValue.delete(),
      });

  Future<bool> _degistir(
    String postId,
    String durum,
    Map<String, Object> alanlar,
  ) async {
    bool ulasti;
    try {
      await _db.collection('Posts').doc(postId).update(alanlar).timeout(_zamanAsimi);
      ulasti = true;
    } on TimeoutException {
      ulasti = false; // Firestore yazımı sıraya aldı
    }
    IlanOlaylari.yayinla(IlanDegisti(postId, durum: durum));
    return ulasti;
  }
}
