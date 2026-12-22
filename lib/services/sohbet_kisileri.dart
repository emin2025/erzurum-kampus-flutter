import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../core/turkce.dart';
import 'profil_fotografi.dart';

/// Mesaj listesinde ve sohbet başlığında görünen kişi bilgisi.
@immutable
class KisiBilgisi {
  const KisiBilgisi({required this.ad, this.foto, this.silinmis = false});

  static const kapali = KisiBilgisi(ad: 'Silinmiş hesap', silinmis: true);

  /// Kullanıcı belgesinden; belgede fotoğraf adresi yoksa [foto] null kalır.
  factory KisiBilgisi.belgeden(Map<String, dynamic> veri) {
    String alan(String ad) => (veri[ad] ?? '').toString();
    final tam = Turkce.sadelestir('${alan('ad')} ${alan('soyad')}');
    final ad = Turkce.isimFormatla(tam.isEmpty ? alan('tamAd') : tam);
    return KisiBilgisi(
      ad: ad.isEmpty ? 'Kullanıcı' : ad,
      foto: ProfilFotografi.belgeden(veri),
    );
  }

  final String ad;
  final String? foto;
  final bool silinmis;

  KisiBilgisi fotografla(String? foto) =>
      KisiBilgisi(ad: ad, foto: foto, silinmis: silinmis);

  @override
  bool operator ==(Object other) =>
      other is KisiBilgisi &&
      other.ad == ad &&
      other.foto == foto &&
      other.silinmis == silinmis;

  @override
  int get hashCode => Object.hash(ad, foto, silinmis);
}

/// Mesajlaşılan kişilerin bilgisi, oturum boyunca bellekte.
///
/// Liste her açılışta kişileri yeniden okumasın, satırlar "Kullanıcı" yazıp
/// sonra değişmesin. Sohbet ekranı kişinin belgesini zaten canlı izler;
/// oradaki güncel ad ve fotoğraf buraya da işlenir.
abstract final class SohbetKisileri {
  static final Map<String, KisiBilgisi> _bilinen = {};
  static final Map<String, Future<KisiBilgisi?>> _istekler = {};

  static KisiBilgisi? hazir(String uid) => _bilinen[uid];

  static void guncelle(String uid, KisiBilgisi kisi) => _bilinen[uid] = kisi;

  /// Kişiyi getirir. Okunamadıysa null; sonraki çağrı yeniden dener.
  static Future<KisiBilgisi?> getir(String uid, {FirebaseFirestore? db}) {
    final bilinen = _bilinen[uid];
    if (bilinen != null) return Future.value(bilinen);
    return _istekler[uid] ??= _oku(uid, db ?? FirebaseFirestore.instance)
        .whenComplete(() {
          // Silinen Future döndürülmez: whenComplete onu, yani kendisini
          // beklerdi.
          _istekler.remove(uid);
        });
  }

  static Future<KisiBilgisi?> _oku(String uid, FirebaseFirestore db) async {
    try {
      final belge = await db.collection('users').doc(uid).get();
      final veri = belge.data();
      if (veri == null) {
        // Yalnızca sunucu "yok" diyorsa hesap kapatılmıştır.
        if (belge.metadata.isFromCache) return null;
        return _bilinen[uid] = KisiBilgisi.kapali;
      }
      return _bilinen[uid] = KisiBilgisi.belgeden(veri);
    } catch (e) {
      debugPrint('Sohbet kişisi okunamadı: $e');
      return null;
    }
  }

  /// Fotoğraf adresi belgeye yazılmamış eski hesaplar için depoda arar.
  /// Ad bu aramayı beklemeden gösterilsin diye ayrı çağrılır.
  static Future<KisiBilgisi> fotografiTamamla(
    String uid,
    KisiBilgisi kisi,
  ) async {
    if (kisi.silinmis || kisi.foto != null) return kisi;
    final foto = await ProfilFotografi.depodan(uid);
    if (foto == null) return kisi;
    return _bilinen[uid] = kisi.fotografla(foto);
  }

  /// [uid] verilmezse hepsini unutur (oturum kapandı).
  static void unut([String? uid]) =>
      uid == null ? _bilinen.clear() : _bilinen.remove(uid);
}
