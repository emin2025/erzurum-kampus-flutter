import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:erzurum_kampus/core/dostca_hata.dart';
import 'package:erzurum_kampus/core/turkce.dart';
import 'package:erzurum_kampus/notlar/not_servisi.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import 'NoteRequestModel.dart';

/// Yeni isteğin sonucu.
enum IstekSonucu {
  acildi,

  /// Bağlantı yok; internet gelince kendiliğinden paylaşılacak.
  sirada,

  /// Aynı ders için bekleyen isteği zaten var.
  zatenVar,

  /// Aynı anda açık tutulabilecek istek sayısına ulaştı.
  sinirDoldu,
}

/// İsteği karşılamanın sonucu.
enum KarsilamaSonucu { tamam, baskasiKarsiladi, istekSilinmis }

/// Not isteklerinin okuma/yazma işleri.
class NoteRequestService {
  NoteRequestService({FirebaseFirestore? db, FirebaseAuth? auth})
      : _db = db ?? FirebaseFirestore.instance,
        _auth = auth ?? FirebaseAuth.instance,
        _notlar = db == null && auth == null
            ? NotServisi.instance
            : NotServisi(db: db, auth: auth);

  static NoteRequestService? _tek;
  static NoteRequestService get instance => _tek ??= NoteRequestService();

  /// Testler sahte veriyle çalışan servisi verir; `null` eskisine döner.
  @visibleForTesting
  static set testServisi(NoteRequestService? servis) => _tek = servis;

  /// Aynı anda bekleyebilecek istek sayısı (liste tek kişiyle dolmasın).
  static const enFazlaBekleyen = 10;

  final FirebaseFirestore _db;
  final FirebaseAuth _auth;
  final NotServisi _notlar;

  String? get uid => _auth.currentUser?.uid;
  FirebaseFirestore get db => _db;

  CollectionReference<Map<String, dynamic>> get _istekler =>
      _db.collection('noteRequests');

  Stream<List<NoteRequest>> _dinle(Query<Map<String, dynamic>> q) =>
      q.snapshots().map((s) => s.docs.map(NoteRequest.belgeden).toList());

  /// Herkesin istekleri, en yeniden eskiye.
  Stream<List<NoteRequest>> istekler({
    required bool karsilanan,
    int sinir = 60,
  }) =>
      _dinle(
        _istekler
            .where('durum',
                isEqualTo: karsilanan
                    ? NoteRequest.karsilandi
                    : NoteRequest.bekliyor)
            .orderBy('timestamp', descending: true)
            .limit(sinir),
      );

  /// Kendi isteklerim (bekleyen ve karşılanan).
  Stream<List<NoteRequest>> isteklerim({int sinir = 60}) {
    final u = uid;
    if (u == null) return Stream.value(const []);
    return _dinle(_benimkiler(u).limit(sinir));
  }

  Query<Map<String, dynamic>> _benimkiler(String u) => _istekler
      .where('userId', isEqualTo: u)
      .orderBy('timestamp', descending: true);

  Future<IstekSonucu> istekAc({
    required String ders,
    required String bolum,
    String donem = '',
    String sinavTipi = 'Genel',
    String aciklama = '',
  }) async {
    final u = uid;
    if (u == null) {
      throw FirebaseException(plugin: 'notlar', code: 'unauthenticated');
    }
    final dersAdi = Turkce.sadelestir(ders);

    final bekleyen = (await _benimkiler(u).limit(40).get())
        .docs
        .map(NoteRequest.belgeden)
        .where((i) => !i.isKarsilandi)
        .toList();
    if (bekleyen.any((i) => i.ayniIstek(dersAdi, sinavTipi))) {
      return IstekSonucu.zatenVar;
    }
    if (bekleyen.length >= enFazlaBekleyen) return IstekSonucu.sinirDoldu;

    final ben = await _notlar.profilim();
    final ulasti = await DostcaHata.yaz(_istekler.doc().set({
      'userId': u,
      'userAd': ben.ad.isEmpty ? 'Kampüs öğrencisi' : ben.ad,
      'userPhotoUrl': ben.foto,
      'dersAdi': dersAdi,
      'bolum': Turkce.sadelestir(bolum),
      'fakulte': '',
      'donem': donem,
      'sinavTipi': sinavTipi,
      'aciklama': aciklama.trim(),
      'durum': NoteRequest.bekliyor,
      'searchKeys': NoteRequest.aramaOnEkleri(dersAdi),
      'timestamp': FieldValue.serverTimestamp(),
    }));
    await _notlar.bolumuHatirla(bolum);
    return ulasti ? IstekSonucu.acildi : IstekSonucu.sirada;
  }

  /// Sunucuya ulaştıysa true, bağlantı yokken sıraya alındıysa false.
  Future<bool> sil(String istekId) =>
      DostcaHata.yaz(_istekler.doc(istekId).delete());

  /// İsteği paylaşılan notla karşılar; isteyene bildirimi sunucu gönderir
  /// (functions/index.js → notTalebiBildirimi).
  ///
  /// Not yüklenirken istek silinmiş ya da başkası karşılamış olabilir. Öyleyse
  /// üstüne yazılmaz: isteyen kişi ilk gelen notu görmeye devam eder.
  Future<KarsilamaSonucu> karsila({
    required String istekId,
    required String notId,
    required String baslik,
    required String paylasimTuru,
    double? fiyat,
  }) {
    final u = uid;
    if (u == null) {
      throw FirebaseException(plugin: 'notlar', code: 'unauthenticated');
    }
    final ref = _istekler.doc(istekId);
    return _db.runTransaction((t) async {
      final b = await t.get(ref);
      if (!b.exists) return KarsilamaSonucu.istekSilinmis;
      if (NoteRequest.belgeden(b).isKarsilandi) {
        return KarsilamaSonucu.baskasiKarsiladi;
      }
      t.update(ref, {
        'durum': NoteRequest.karsilandi,
        'karsilayanNoteId': notId,
        'karsilayanUserId': u,
        'karsilanmaTarihi': FieldValue.serverTimestamp(),
        'karsilayanPaylasimTuru': paylasimTuru,
        'karsilayanBaslik': baslik,
        'karsilayanFiyat': ?fiyat,
        'sunucuBildirimi': true,
      });
      return KarsilamaSonucu.tamam;
    });
  }
}
