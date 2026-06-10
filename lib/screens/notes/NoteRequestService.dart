import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

import 'NoteRequestModel.dart';

class NoteRequestService {
  static final NoteRequestService instance = NoteRequestService._();
  NoteRequestService._();

  static const _appId = '91f1b684-c228-4c9a-9fa6-14a1bf370680';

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
    final userPhotoUrl = userData['profilResmiUrl'] as String? ?? '';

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

  Future<void> talepKarsilandi({
    required String talepId,
    required String requesterId,
    required String noteId,
    required String karsilayanUserId,
  }) async {
    // 1. Not bilgilerini al
    final noteDoc = await _db.collection('notes').doc(noteId).get();
    final noteData = noteDoc.data() ?? {};
    final paylasimTuru = noteData['paylasimTuru'] as String? ?? 'bagis';
    final baslik = noteData['baslik'] as String? ?? '';
    final fiyat = (noteData['fiyat'] as num?)?.toDouble();

    // 2. Firestore güncelle
    await _db.collection('noteRequests').doc(talepId).update({
      'durum': 'karsilandi',
      'karsilayanNoteId': noteId,
      'karsilayanUserId': karsilayanUserId,
      'karsilanmaTarihi': FieldValue.serverTimestamp(),
      'karsilayanPaylasimTuru': paylasimTuru,
      'karsilayanBaslik': baslik,
      if (fiyat != null) 'karsilayanFiyat': fiyat,
    });

    // 2. Bildirim gönder
    try {
      final rc = FirebaseRemoteConfig.instance;
      await rc.fetchAndActivate();
      final apiKey = rc.getString('onesignal_rest_api_key');
      if (apiKey.isEmpty) return;

      final userDoc = await _db.collection('users').doc(requesterId).get();
      final pushToken = userDoc.data()?['pushToken'] as String?;
      if (pushToken == null || pushToken.isEmpty) return;

      // Talebin ders adını al
      final talepDoc =
          await _db.collection('noteRequests').doc(talepId).get();
      final dersAdi =
          talepDoc.data()?['dersAdi'] as String? ?? 'İstediğiniz ders';

      await http.post(
        Uri.parse('https://onesignal.com/api/v1/notifications'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Basic $apiKey',
        },
        body: jsonEncode({
          'app_id': _appId,
          'include_player_ids': [pushToken],
          'headings': {'en': 'Not Talebiniz Karşılandı! 🎉'},
          'contents': {
            'en':
                '"$dersAdi" için not talebiniz karşılandı. Hemen kontrol et!',
          },
          'data': {'type': 'noteTalep', 'noteId': noteId},
        }),
      );
    } catch (_) {
      // Bildirim başarısız olursa sessizce geç
    }
  }
}
