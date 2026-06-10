import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:uuid/uuid.dart';

import 'Note.dart';

class NoteService {
  static final NoteService instance = NoteService._();
  NoteService._();

  final _db = FirebaseFirestore.instance;
  final _storage = FirebaseStorage.instance;
  final _auth = FirebaseAuth.instance;

  String? get _uid => _auth.currentUser?.uid;

  // ── NOT YÜKLEME ────────────────────────────────────────────────────────────

  Future<String> notYukle({
    required File pdfDosyasi,
    File? kapakResmi,
    List<File> previewResimler = const [],
    required Map<String, dynamic> metadata,
    required void Function(double) onIlerleme,
  }) async {
    final uid = _auth.currentUser!.uid;
    final noteId = const Uuid().v4();
    final yol = 'notes/$uid/$noteId';

    final bool isSatis = metadata['paylasimTuru'] == 'satis';

    // Toplam adım: PDF + kapak (isteğe bağlı) + preview görseller
    final toplamAdim =
        1 + (kapakResmi != null ? 1 : 0) + previewResimler.length;
    int tamamlanan = 0;

    // 1. PDF yükle
    final pdfRef = _storage.ref('$yol/not.pdf');
    await pdfRef.putFile(pdfDosyasi,
        SettableMetadata(contentType: 'application/pdf'));
    final pdfUrl = await pdfRef.getDownloadURL();
    tamamlanan++;
    onIlerleme(tamamlanan / toplamAdim);

    // 2. Kapak resmi (isteğe bağlı)
    String? kapakUrl;
    if (kapakResmi != null) {
      final kapakRef = _storage.ref('$yol/kapak.jpg');
      await kapakRef.putFile(
          kapakResmi, SettableMetadata(contentType: 'image/jpeg'));
      kapakUrl = await kapakRef.getDownloadURL();
      tamamlanan++;
      onIlerleme(tamamlanan / toplamAdim);
    }

    // 3. Preview görseller
    final List<String> previewUrller = [];
    for (int i = 0; i < previewResimler.length; i++) {
      final ref = _storage.ref('$yol/preview_$i.jpg');
      await ref.putFile(previewResimler[i],
          SettableMetadata(contentType: 'image/jpeg'));
      previewUrller.add(await ref.getDownloadURL());
      tamamlanan++;
      onIlerleme(tamamlanan / toplamAdim);
    }

    // 4. Firestore kaydı
    // Satış notları için dosyaUrl kamuya görünmez — sadece özel alt koleksiyonda saklanır.
    // Ücretsiz notlarda direkt erişilebilir.
    final Map<String, dynamic> veri = {
      ...metadata,
      if (!isSatis) 'dosyaUrl': pdfUrl, // ücretsiz → herkese açık
      if (kapakUrl != null) 'kapakResmiUrl': kapakUrl,
      'previewResimler': previewUrller,
      'indirmeSayisi': 0,
      'begeniSayisi': 0,
      'talepSayisi': 0,
      'timestamp': FieldValue.serverTimestamp(),
    };

    await _db.collection('notes').doc(noteId).set(veri);

    // Satış notu: PDF URL'yi hem private alt koleksiyona hem satıcının kendi
    // kullanıcı dokümanına yaz. talepOnayla satıcının kendi verisini okuyacak,
    // böylece güvenlik kuralı sorunu oluşmaz.
    if (isSatis) {
      await Future.wait([
        _db
            .collection('notes')
            .doc(noteId)
            .collection('private')
            .doc('dosya')
            .set({'url': pdfUrl, 'ts': FieldValue.serverTimestamp()}),
        _db
            .collection('users')
            .doc(uid)
            .collection('notePdfs')
            .doc(noteId)
            .set({'url': pdfUrl, 'ts': FieldValue.serverTimestamp()}),
      ]);
    }

    return noteId;
  }

  // ── NOT LİSTELEME ──────────────────────────────────────────────────────────

  Stream<List<Note>> notlarStream({String? paylasimTuru}) {
    Query<Map<String, dynamic>> q = _db
        .collection('notes')
        .orderBy('timestamp', descending: true)
        .limit(150);
    if (paylasimTuru != null && paylasimTuru != 'hepsi') {
      q = q.where('paylasimTuru', isEqualTo: paylasimTuru);
    }
    return q.snapshots().map((s) =>
        s.docs.map((d) => Note.fromMap(d.data(), d.id)).toList());
  }

  Stream<List<Note>> benimNotlarim() {
    final uid = _uid;
    if (uid == null) return const Stream.empty();
    return _db
        .collection('notes')
        .where('userId', isEqualTo: uid)
        .orderBy('timestamp', descending: true)
        .snapshots()
        .map((s) => s.docs.map((d) => Note.fromMap(d.data(), d.id)).toList());
  }

  // ── BEĞENİ ─────────────────────────────────────────────────────────────────

  Future<bool> begeniToggle(String noteId) async {
    final uid = _uid;
    if (uid == null) return false;
    final ref =
        _db.collection('notes').doc(noteId).collection('likes').doc(uid);
    final doc = await ref.get();
    if (doc.exists) {
      await ref.delete();
      await _db
          .collection('notes')
          .doc(noteId)
          .update({'begeniSayisi': FieldValue.increment(-1)});
      return false;
    } else {
      await ref.set({'ts': FieldValue.serverTimestamp()});
      await _db
          .collection('notes')
          .doc(noteId)
          .update({'begeniSayisi': FieldValue.increment(1)});
      return true;
    }
  }

  Future<bool> begeniKontrol(String noteId) async {
    final uid = _uid;
    if (uid == null) return false;
    final doc = await _db
        .collection('notes')
        .doc(noteId)
        .collection('likes')
        .doc(uid)
        .get();
    return doc.exists;
  }

  // ── İNDİRME ────────────────────────────────────────────────────────────────

  Future<void> indirmeSayisiArttir(String noteId) =>
      _db.collection('notes').doc(noteId).update({
        'indirmeSayisi': FieldValue.increment(1),
      });

  // ── TAM PDF ERİŞİMİ (ücretsiz veya onaylanmış alıcı) ──────────────────────

  Future<String?> tamPdfUrlGetir(String noteId) async {
    final uid = _uid;
    if (uid == null) return null;

    // Önce notun kendisini kontrol et (ücretsiz notlar için)
    final noteDoc = await _db.collection('notes').doc(noteId).get();
    final data = noteDoc.data();
    if (data == null) return null;

    // Ücretsiz ise dosyaUrl direkt not belgesinde
    if (data['paylasimTuru'] == 'bagis') {
      return data['dosyaUrl'] as String?;
    }

    // Satış: ya sahip ya da onaylanmış alıcı olmalı
    final isSahip = data['userId'] == uid;
    if (isSahip) {
      final privateDoc = await _db
          .collection('notes')
          .doc(noteId)
          .collection('private')
          .doc('dosya')
          .get();
      return privateDoc.data()?['url'] as String?;
    }

    // Alıcı onaylı mı? URL onaylananlar belgesine yazılmıştır.
    final onayDoc = await _db
        .collection('notes')
        .doc(noteId)
        .collection('onaylananlar')
        .doc(uid)
        .get();
    if (onayDoc.exists) {
      return onayDoc.data()?['pdfUrl'] as String?;
    }

    return null; // erişim yok
  }

  // ── TALEP SİSTEMİ ──────────────────────────────────────────────────────────

  /// Alıcı talep oluşturur
  Future<void> talepOlustur(String noteId, {String mesaj = ''}) async {
    final uid = _uid;
    if (uid == null) return;

    final userDoc =
        await _db.collection('users').doc(uid).get();
    final userData = userDoc.data();
    final ad =
        '${userData?['ad'] ?? ''} ${userData?['soyad'] ?? ''}'.trim();
    final photo = userData?['profilResmiUrl'] as String? ?? '';

    // Talep belgesi: notes/{noteId}/talepler/{buyerUid}
    await _db
        .collection('notes')
        .doc(noteId)
        .collection('talepler')
        .doc(uid)
        .set({
      'userAd': ad.isEmpty ? 'Kullanıcı' : ad,
      'userPhotoUrl': photo,
      'mesaj': mesaj,
      'durum': 'bekliyor',
      'timestamp': FieldValue.serverTimestamp(),
    });

    // Talep sayacını artır
    await _db
        .collection('notes')
        .doc(noteId)
        .update({'talepSayisi': FieldValue.increment(1)});
  }

  /// Alıcının mevcut talep durumunu stream olarak dinle
  Stream<String?> talepDurumStream(String noteId) {
    final uid = _uid;
    if (uid == null) return Stream.value(null);
    return _db
        .collection('notes')
        .doc(noteId)
        .collection('talepler')
        .doc(uid)
        .snapshots()
        .map((d) => d.exists ? (d.data()?['durum'] as String?) : null);
  }

  /// Satıcı: tüm talepleri gerçek zamanlı listele
  Stream<List<NoteTalep>> taleplerStream(String noteId) {
    return _db
        .collection('notes')
        .doc(noteId)
        .collection('talepler')
        .orderBy('timestamp', descending: true)
        .snapshots()
        .map((s) =>
            s.docs.map((d) => NoteTalep.fromMap(d.data(), d.id)).toList());
  }

  /// Satıcı: talebi onayla → alıcı onaylananlar listesine eklenir
  Future<void> talepOnayla(String noteId, String buyerUid) async {
    final sellerUid = _uid;
    if (sellerUid == null) return;

    // Satıcı kendi kullanıcı dokümanından PDF URL'sini okur — güvenlik kuralı sorunu olmaz
    final pdfDoc = await _db
        .collection('users')
        .doc(sellerUid)
        .collection('notePdfs')
        .doc(noteId)
        .get();
    final pdfUrl = pdfDoc.data()?['url'] as String?;

    final batch = _db.batch();

    // Talebi onaylandı olarak işaretle
    final talepRef = _db
        .collection('notes')
        .doc(noteId)
        .collection('talepler')
        .doc(buyerUid);
    batch.update(talepRef, {'durum': 'onaylandi'});

    // Onaylananlar listesine ekle; PDF URL'sini de yaz → alıcı private'a erişmeden okur
    final onayRef = _db
        .collection('notes')
        .doc(noteId)
        .collection('onaylananlar')
        .doc(buyerUid);
    batch.set(onayRef, {
      'ts': FieldValue.serverTimestamp(),
      if (pdfUrl != null) 'pdfUrl': pdfUrl,
    });

    // Alıcının erişim listesine not ID'sini ekle → kolay sorgulama için
    final erisimRef = _db
        .collection('users')
        .doc(buyerUid)
        .collection('erisimNotlari')
        .doc(noteId);
    batch.set(erisimRef, {'ts': FieldValue.serverTimestamp()});

    await batch.commit();
  }

  /// Satıcı: talebi reddet
  Future<void> talepReddet(String noteId, String buyerUid) async {
    await _db
        .collection('notes')
        .doc(noteId)
        .collection('talepler')
        .doc(buyerUid)
        .update({'durum': 'reddedildi'});

    await _db
        .collection('notes')
        .doc(noteId)
        .update({'talepSayisi': FieldValue.increment(-1)});
  }

  // ── ERİŞİLEBİLİR NOTLAR (onaylanan alıcı) ─────────────────────────────────

  /// Kullanıcının satın alıp erişim kazandığı notları gerçek zamanlı döner.
  Stream<List<Note>> erisilebilirNotlarStream() {
    final uid = _uid;
    if (uid == null) return const Stream.empty();

    return _db
        .collection('users')
        .doc(uid)
        .collection('erisimNotlari')
        .snapshots()
        .asyncMap((snap) async {
      if (snap.docs.isEmpty) return <Note>[];
      final ids = snap.docs.map((d) => d.id).toList();
      final results = <Note>[];
      // whereIn max 10'lu gruplarda çalışır
      for (int i = 0; i < ids.length; i += 10) {
        final dilim = ids.sublist(i, (i + 10).clamp(0, ids.length));
        final notSnap = await _db
            .collection('notes')
            .where(FieldPath.documentId, whereIn: dilim)
            .get();
        results.addAll(notSnap.docs.map((d) => Note.fromMap(d.data(), d.id)));
      }
      return results;
    });
  }

  // ── METİN NOTU PAYLAŞ ─────────────────────────────────────────────────────

  Future<String> metinNotuPaylas({
    required List<File> resimler,
    required Map<String, dynamic> metadata,
    required void Function(double) onIlerleme,
  }) async {
    final uid = _auth.currentUser!.uid;
    final noteId = const Uuid().v4();
    final yol = 'notes/$uid/$noteId';

    final List<String> resimUrller = [];
    final int toplamAdim = resimler.isEmpty ? 1 : resimler.length;

    for (int i = 0; i < resimler.length; i++) {
      final ref = _storage.ref('$yol/resim_$i.jpg');
      await ref.putFile(
          resimler[i], SettableMetadata(contentType: 'image/jpeg'));
      resimUrller.add(await ref.getDownloadURL());
      onIlerleme((i + 1) / toplamAdim);
    }

    final veri = {
      ...metadata,
      'notTuru': 'metin',
      'resimler': resimUrller,
      'indirmeSayisi': 0,
      'begeniSayisi': 0,
      'talepSayisi': 0,
      'timestamp': FieldValue.serverTimestamp(),
    };

    await _db.collection('notes').doc(noteId).set(veri);
    onIlerleme(1.0);
    return noteId;
  }

  // ── NOT GÜNCELLE ───────────────────────────────────────────────────────────

  Future<void> notGuncelle(String noteId, Map<String, dynamic> guncellemeler) =>
      _db.collection('notes').doc(noteId).update(guncellemeler);

  // ── ŞİKAYET ────────────────────────────────────────────────────────────────

  /// Bir notu şikayet et. Kullanıcı başına bir kez.
  Future<bool> sikayetEt(String noteId, String sebep) async {
    final uid = _uid;
    if (uid == null) return false;
    final ref = _db
        .collection('notes')
        .doc(noteId)
        .collection('sikayetler')
        .doc(uid);
    final existing = await ref.get();
    if (existing.exists) return false; // zaten şikayet edilmiş
    await ref.set({
      'sebep': sebep,
      'timestamp': FieldValue.serverTimestamp(),
    });
    return true;
  }

  Future<bool> sikayetKontrol(String noteId) async {
    final uid = _uid;
    if (uid == null) return false;
    final doc = await _db
        .collection('notes')
        .doc(noteId)
        .collection('sikayetler')
        .doc(uid)
        .get();
    return doc.exists;
  }

  // ── KULLANICININ NOTLARI (profil için) ─────────────────────────────────────

  Stream<List<Note>> kullanicininNotlari(String userId) {
    return _db
        .collection('notes')
        .where('userId', isEqualTo: userId)
        .orderBy('timestamp', descending: true)
        .snapshots()
        .map((s) => s.docs.map((d) => Note.fromMap(d.data(), d.id)).toList());
  }

  // ── NOT SİL ────────────────────────────────────────────────────────────────

  Future<void> notSil(String noteId) =>
      _db.collection('notes').doc(noteId).delete();

  // ── DEĞERLENDİRME SİSTEMİ ─────────────────────────────────────────────────

  /// Alıcı, erişim onaylandıktan sonra notu değerlendirir.
  Future<void> degerlendirmeYap({
    required String noteId,
    required String sellerUid,
    required int yildiz,
    String yorum = '',
  }) async {
    final uid = _uid;
    if (uid == null) return;

    final userDoc = await _db.collection('users').doc(uid).get();
    final userData = userDoc.data();
    final ad = '${userData?['ad'] ?? ''} ${userData?['soyad'] ?? ''}'.trim();
    final photo = userData?['profilResmiUrl'] as String? ?? '';

    final degRef = _db
        .collection('notes')
        .doc(noteId)
        .collection('degerlendirmeler')
        .doc(uid);

    // Daha önce değerlendirmediyse ekle
    if ((await degRef.get()).exists) return;

    await degRef.set({
      'buyerAd': ad.isEmpty ? 'Kullanıcı' : ad,
      'buyerPhotoUrl': photo,
      'yildiz': yildiz,
      'yorum': yorum,
      'timestamp': FieldValue.serverTimestamp(),
    });

    // Notta ortalama puan güncelle (Firestore transaction ile tutarlı)
    await _db.runTransaction((tx) async {
      final noteDoc = await tx.get(_db.collection('notes').doc(noteId));
      final eskiSayi = noteDoc.data()?['degerlendirmeSayisi'] as int? ?? 0;
      final eskiOrt = (noteDoc.data()?['degerlendirmeOrt'] as num?)?.toDouble() ?? 0.0;
      final yeniSayi = eskiSayi + 1;
      final yeniOrt = ((eskiOrt * eskiSayi) + yildiz) / yeniSayi;
      tx.update(_db.collection('notes').doc(noteId), {
        'degerlendirmeSayisi': yeniSayi,
        'degerlendirmeOrt': double.parse(yeniOrt.toStringAsFixed(1)),
      });
    });

    // Satıcının profil istatistiklerini de güncelle
    await _db.runTransaction((tx) async {
      final sellerDoc = await tx.get(_db.collection('users').doc(sellerUid));
      final eskiSayi = sellerDoc.data()?['degerlendirmeSayisi'] as int? ?? 0;
      final eskiOrt = (sellerDoc.data()?['degerlendirmeOrt'] as num?)?.toDouble() ?? 0.0;
      final yeniSayi = eskiSayi + 1;
      final yeniOrt = ((eskiOrt * eskiSayi) + yildiz) / yeniSayi;
      tx.update(_db.collection('users').doc(sellerUid), {
        'degerlendirmeSayisi': yeniSayi,
        'degerlendirmeOrt': double.parse(yeniOrt.toStringAsFixed(1)),
      });
    });
  }

  /// Alıcı bu notu daha önce değerlendirdi mi?
  Future<bool> degerlendirmeKontrol(String noteId) async {
    final uid = _uid;
    if (uid == null) return true; // giriş yoksa "zaten yapıldı" say
    final doc = await _db
        .collection('notes')
        .doc(noteId)
        .collection('degerlendirmeler')
        .doc(uid)
        .get();
    return doc.exists;
  }

  /// Bir notun tüm değerlendirmeleri (en yeni önce).
  Stream<List<NoteDegerlendirme>> degerlendirmelerStream(String noteId) {
    return _db
        .collection('notes')
        .doc(noteId)
        .collection('degerlendirmeler')
        .orderBy('timestamp', descending: true)
        .limit(20)
        .snapshots()
        .map((s) => s.docs
            .map((d) => NoteDegerlendirme.fromMap(d.data(), d.id))
            .toList());
  }

  // ── UYUŞMAZLIK SİSTEMİ ────────────────────────────────────────────────────

  /// Alıcı işlemle ilgili uyuşmazlık bildirir.
  Future<void> uyusmazlikBildir({
    required String noteId,
    required String sellerUid,
    required String sebep,
    String aciklama = '',
  }) async {
    final uid = _uid;
    if (uid == null) return;

    await _db.collection('uyusmazliklar').add({
      'buyerUid': uid,
      'sellerUid': sellerUid,
      'noteId': noteId,
      'sebep': sebep,
      'aciklama': aciklama,
      'durum': 'acik',
      'timestamp': FieldValue.serverTimestamp(),
    });

    // Satıcının uyuşmazlık sayısını artır; 3'e ulaşınca uyarı bayrağı koy
    await _db.runTransaction((tx) async {
      final sellerDoc = await tx.get(_db.collection('users').doc(sellerUid));
      final mevcutSayi = sellerDoc.data()?['uyusmazlikSayisi'] as int? ?? 0;
      final yeniSayi = mevcutSayi + 1;
      final Map<String, dynamic> updates = {
        'uyusmazlikSayisi': yeniSayi,
        if (yeniSayi >= 3) 'uyariVar': true,
      };
      tx.update(_db.collection('users').doc(sellerUid), updates);
    });
  }
}
