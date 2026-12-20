import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:uuid/uuid.dart';
import 'package:erzurum_kampus/services/profil_fotografi.dart';

import 'NoteRequestModel.dart';

class NoteRequestService {
  static final NoteRequestService instance = NoteRequestService._();
  NoteRequestService._();

  final _db   = FirebaseFirestore.instance;
  final _auth = FirebaseAuth.instance;

  String? get _uid => _auth.currentUser?.uid;

  List<String> _searchKeys(String dersAdi) {
    final kelimeler = dersAdi.toLowerCase().trim().split(RegExp(r'\s+'));
    final keys = <String>{};
    for (final kelime in kelimeler) {
      for (int i = 1; i <= kelime.length; i++) {
        keys.add(kelime.substring(0, i));
      }
    }
    return keys.toList();
  }

  // ── TALEP OLUŞTUR ──────────────────────────────────────────────────────────

  Future<String> talepOlustur(Map<String, dynamic> form) async {
    final uid = _uid;
    if (uid == null) throw Exception('Giriş yapmalısınız.');

    final userDoc = await _db.collection('users').doc(uid).get();
    final userData = userDoc.data() ?? {};
    final userAd =
        '${userData['ad'] ?? ''} ${userData['soyad'] ?? ''}'.trim().isEmpty
            ? 'Kullanıcı'
            : '${userData['ad'] ?? ''} ${userData['soyad'] ?? ''}'.trim();
    final userPhotoUrl = ProfilFotografi.belgeden(userData) ?? '';

    final talepId = const Uuid().v4();
    final dersAdi = form['dersAdi'] as String? ?? '';
    final veri = {
      ...form,
      'userId': uid,
      'userAd': userAd,
      'userPhotoUrl': userPhotoUrl,
      'durum': 'bekliyor',
      'searchKeys': _searchKeys(dersAdi),
      'timestamp': FieldValue.serverTimestamp(),
    };
    await _db.collection('noteRequests').doc(talepId).set(veri);
    return talepId;
  }

  // ── TALEPLER STREAM (feed) ─────────────────────────────────────────────────

  Stream<List<NoteRequest>> talepleriDinle({String? durumFiltre}) {
    Query<Map<String, dynamic>> q = _db
        .collection('noteRequests')
        .orderBy('timestamp', descending: true)
        .limit(100);
    if (durumFiltre != null) {
      q = q.where('durum', isEqualTo: durumFiltre);
    }
    return q.snapshots().map((s) =>
        s.docs.map((d) => NoteRequest.fromMap(d.data(), d.id)).toList());
  }

  // ── KULLANICININ KENDİ TALEPLERİ ──────────────────────────────────────────

  Stream<List<NoteRequest>> benimTaleplerim() {
    final uid = _uid;
    if (uid == null) return const Stream.empty();
    return _db
        .collection('noteRequests')
        .where('userId', isEqualTo: uid)
        .orderBy('timestamp', descending: true)
        .snapshots()
        .map((s) =>
            s.docs.map((d) => NoteRequest.fromMap(d.data(), d.id)).toList());
  }

  // ── ARAMA (searchKeys array-contains) ─────────────────────────────────────

  Stream<List<NoteRequest>> dersAdiAra(String kelime) {
    final q = kelime.toLowerCase().trim();
    if (q.isEmpty) return talepleriDinle();
    return _db
        .collection('noteRequests')
        .where('searchKeys', arrayContains: q)
        .orderBy('timestamp', descending: true)
        .limit(80)
        .snapshots()
        .map((s) =>
            s.docs.map((d) => NoteRequest.fromMap(d.data(), d.id)).toList());
  }

  // ── TALEBI SİL ────────────────────────────────────────────────────────────

  Future<void> talepSil(String talepId) =>
      _db.collection('noteRequests').doc(talepId).delete();

  // ── TALEBİ KARŞILA ────────────────────────────────────────────────────────

  /// Talep sahibine "talebin karşılandı" bildirimini sunucu gönderir
  /// (functions/index.js → notTalebiBildirimi).
  Future<void> talepKarsilandi({
    required String talepId,
    required String noteId,
    required String karsilayanUserId,
  }) async {
    // 1. Not bilgilerini al
    final noteDoc = await _db.collection('notes').doc(noteId).get();
    final noteData = noteDoc.data() ?? {};
    final paylasimTuru = noteData['paylasimTuru'] as String? ?? 'bagis';
    final baslik = noteData['baslik'] as String? ?? '';
    final fiyat = (noteData['fiyat'] as num?)?.toDouble();

    // 2. Talebi karşılandı olarak işaretle
    await _db.collection('noteRequests').doc(talepId).update({
      'durum': 'karsilandi',
      'karsilayanNoteId': noteId,
      'karsilayanUserId': karsilayanUserId,
      'karsilanmaTarihi': FieldValue.serverTimestamp(),
      'karsilayanPaylasimTuru': paylasimTuru,
      'karsilayanBaslik': baslik,
      if (fiyat != null) 'karsilayanFiyat': fiyat,
      'sunucuBildirimi': true,
    });
  }
}

