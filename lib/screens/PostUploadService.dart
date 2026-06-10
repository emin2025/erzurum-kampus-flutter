import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:uuid/uuid.dart';

/// Firebase Storage yükleme + Firestore kaydetme servisi.
class PostUploadService {
  PostUploadService._();
  static final PostUploadService instance = PostUploadService._();

  final _db      = FirebaseFirestore.instance;
  final _storage = FirebaseStorage.instance;
  final _auth    = FirebaseAuth.instance;
  final _uuid    = const Uuid();

  String get _uid => _auth.currentUser!.uid;

  // ══════════════════════════════════════════════════════════════════════════
  //  YENİ İLAN YAYINLA
  //  Döndürür: oluşturulan Firestore document ID (hata olursa exception fırlatır)
  // ══════════════════════════════════════════════════════════════════════════

  Future<String> publishPost({
    required String paylasimTuru,
    required String konum,
    required String fiyat,
    required String aciklama,
    required String kategori,
    required String altKategori,
    required String universite,
    required String esyaDurumu,
    required String hedefKitle,
    required List<String> etiketler,
    required String kayipEsyaSahibi,
    required List<File> imageFiles,
    required List<File> videoFiles,
    required List<File> thumbnailFiles,
    required Function(double) onProgress,
    double? konumLat,
    double? konumLng,
  }) async {
    // Her ilan için benzersiz bir klasör oluşturuyoruz.
    // Böylece eş zamanlı yüklemelerde dosyalar birbirinin üzerine yazmaz.
    final folder = '${_uid}_${_uuid.v4()}';

    final int totalFiles =
        imageFiles.length + videoFiles.length + thumbnailFiles.length;
    int uploadedFiles = 0;

    void _tick() {
      uploadedFiles++;
      onProgress(uploadedFiles / (totalFiles == 0 ? 1 : totalFiles));
    }

    // ── 1. FOTOĞRAFLARI YÜKLE ─────────────────────────────────────────────
    final List<String> yuklenenResimler = [];
    for (int i = 0; i < imageFiles.length; i++) {
      final ref = _storage.ref('post_images/$folder/${_uuid.v4()}_$i.jpg');
      final task = ref.putFile(
        imageFiles[i],
        SettableMetadata(contentType: 'image/jpeg'),
      );
      final snap = await task;
      final url  = await snap.ref.getDownloadURL();
      yuklenenResimler.add(url);
      _tick();
    }

    // ── 2. VİDEOLARI YÜKLE ───────────────────────────────────────────────
    final List<String> yuklenenVideolar = [];
    for (int i = 0; i < videoFiles.length; i++) {
      final ref = _storage.ref('post_videos/$folder/${_uuid.v4()}_$i.mp4');
      final task = ref.putFile(
        videoFiles[i],
        SettableMetadata(contentType: 'video/mp4'),
      );
      final snap = await task;
      final url  = await snap.ref.getDownloadURL();
      yuklenenVideolar.add(url);
      _tick();
    }

    // ── 3. THUMBNAIL'LARI YÜKLE ──────────────────────────────────────────
    final List<String> yuklenenThumbnails = [];
    for (int i = 0; i < thumbnailFiles.length; i++) {
      final ref = _storage.ref('post_thumbnails/$folder/${_uuid.v4()}_$i.jpg');
      final task = ref.putFile(
        thumbnailFiles[i],
        SettableMetadata(contentType: 'image/jpeg'),
      );
      final snap = await task;
      final url  = await snap.ref.getDownloadURL();
      yuklenenThumbnails.add(url);
      _tick();
    }

    // ── 4. FIRESTORE'A KAYDET ─────────────────────────────────────────────
    // Önce ref alıyoruz ki ID'yi önceden bilip hem belgeye hem data'ya yazabilelim.
    final docRef = _db.collection('Posts').doc();
    final docId  = docRef.id;

    await docRef.set({
      'documentId':      docId,
      'userId':          _uid,
      'tarih':           FieldValue.serverTimestamp(),
      'paylasimTuru':    paylasimTuru,
      'kategori':        kategori,
      'altKategori':     altKategori,
      'konum':           konum,
      if (konumLat != null) 'konumLat': konumLat,
      if (konumLng != null) 'konumLng': konumLng,
      'fiyat':           fiyat,
      'aciklama':        aciklama,
      'esyaDurumu':      esyaDurumu,
      'hedefKitle':      hedefKitle,
      'universite':      universite,
      'etiketler':       etiketler,
      'kayipEsyaSahibi': kayipEsyaSahibi,
      'resimler':        yuklenenResimler,
      'videolar':        yuklenenVideolar,
      'video_resim':     yuklenenThumbnails,
    });

    return docId; // ← NewPostScreen bu ID'yi alıp bildirime iletecek
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  GÜNCELLE
  // ══════════════════════════════════════════════════════════════════════════

  Future<void> updatePost({
    required String postId,
    required String konum,
    required String fiyat,
    required String aciklama,
    required String kategori,
    required String altKategori,
    required List<File> imageFiles,
    required List<File> videoFiles,
    required List<File> thumbnailFiles,
    void Function(double progress)? onProgress,
    double? konumLat,
    double? konumLng,
    List<String>? existingImageUrls,
    List<String>? existingVideoUrls,
    List<String>? existingThumbUrls,
  }) async {
    // Firestore'dan eski URL listelerini al; kullanıcının sildiği dosyaları Storage'dan sil
    final snap = await _db.collection('Posts').doc(postId).get();
    if (snap.exists) {
      final keptImgs   = existingImageUrls ?? <String>[];
      final keptVids   = existingVideoUrls ?? <String>[];
      final keptThumbs = existingThumbUrls ?? <String>[];

      final oldImgs   = List<String>.from((snap.data()?['resimler']    as List?) ?? []);
      final oldVids   = List<String>.from((snap.data()?['videolar']    as List?) ?? []);
      final oldThumbs = List<String>.from((snap.data()?['video_resim'] as List?) ?? []);

      for (final url in oldImgs)   { if (!keptImgs.contains(url))   _deleteUrl(url); }
      for (final url in oldVids)   { if (!keptVids.contains(url))   _deleteUrl(url); }
      for (final url in oldThumbs) { if (!keptThumbs.contains(url)) _deleteUrl(url); }
    }

    final folder = '${_uid}_${_uuid.v4()}';
    final newImgs   = <String>[];
    final newVids   = <String>[];
    final newThumbs = <String>[];

    final int total = imageFiles.length + videoFiles.length + thumbnailFiles.length;
    int done = 0;
    void tick() { done++; onProgress?.call(done / (total == 0 ? 1 : total)); }

    for (final f in imageFiles) {
      final ref = _storage.ref('post_images/$folder/${_uuid.v4()}.jpg');
      await ref.putFile(f, SettableMetadata(contentType: 'image/jpeg'));
      newImgs.add(await ref.getDownloadURL());
      tick();
    }
    for (final f in videoFiles) {
      final ref = _storage.ref('post_videos/$folder/${_uuid.v4()}.mp4');
      await ref.putFile(f, SettableMetadata(contentType: 'video/mp4'));
      newVids.add(await ref.getDownloadURL());
      tick();
    }
    for (final f in thumbnailFiles) {
      final ref = _storage.ref('post_thumbnails/$folder/${_uuid.v4()}_thumb.jpg');
      await ref.putFile(f, SettableMetadata(contentType: 'image/jpeg'));
      newThumbs.add(await ref.getDownloadURL());
      tick();
    }

    // Korunan mevcut URL'ler + yeni yüklenen URL'ler birleştirilir
    final finalImgs   = [...?existingImageUrls, ...newImgs];
    final finalVids   = [...?existingVideoUrls, ...newVids];
    final finalThumbs = [...?existingThumbUrls, ...newThumbs];

    await _db.collection('Posts').doc(postId).update({
      'konum':       konum,
      if (konumLat != null) 'konumLat': konumLat,
      if (konumLng != null) 'konumLng': konumLng,
      'fiyat':       fiyat,
      'aciklama':    aciklama,
      'kategori':    kategori,
      'altKategori': altKategori,
      'tarih':       FieldValue.serverTimestamp(),
      'resimler':    finalImgs,
      'videolar':    finalVids,
      'video_resim': finalThumbs,
    });
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  DÜZENLEME MODU — mevcut veriyi çek
  // ══════════════════════════════════════════════════════════════════════════

  Future<Map<String, dynamic>?> fetchPostForEdit(String postId) async {
    final snap = await _db.collection('Posts').doc(postId).get();
    return snap.exists ? snap.data() : null;
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  YARDIMCI — Eski medya URL'lerini Storage'dan sil
  // ══════════════════════════════════════════════════════════════════════════

  // ══════════════════════════════════════════════════════════════════════════
  //  KAYIP EŞYA — Admin hesabından ilanı mesaj olarak gönder
  // ══════════════════════════════════════════════════════════════════════════

  static const _adminUid = 'N5TiYfraLRZLTY7hrNUgHKT7t7O2';

  Future<void> sendKayipEsyaAdminMessage({
    required String postOwnerId,
    required String postId,
    required String? firstImageUrl,
    required String aciklama,
    String? kayipEsyaSahibiAdi,
  }) async {
    if (postOwnerId.isEmpty || postId.isEmpty) return;

    // 1. Poster'a düz teşekkür mesajı (text tipinde — normal balon olarak görünür)
    const posterMsg =
        '🙏 Kayıp eşya ilanını paylaştığın için teşekkürler! Umarız eşya sahibine bir an önce ulaşır.';
    await _sendAdminChatMessage(
      toUserId: postOwnerId,
      message: posterMsg,
      postId: postId,
      resimUrl: firstImageUrl,
      aciklama: aciklama,
      messageType: 'text',
    );

    // 2. Kaybeden kişiyi isimle ara — bulunursa özel kayipEsyaAdmin kartı gönder
    if (kayipEsyaSahibiAdi != null && kayipEsyaSahibiAdi.trim().isNotEmpty) {
      try {
        final snap = await _db
            .collection('users')
            .where('tamAd', isEqualTo: kayipEsyaSahibiAdi.trim())
            .limit(1)
            .get();
        if (snap.docs.isNotEmpty) {
          final kaybedanUid = snap.docs.first.id;
          if (kaybedanUid != postOwnerId) {
            const kaybedanMsg =
                '📢 Adına kayıp eşya ilanı yayımlandı! Biri senin eşyanı bulmuş olabilir, hemen ilana göz at.';
            await _sendAdminChatMessage(
              toUserId: kaybedanUid,
              message: kaybedanMsg,
              postId: postId,
              resimUrl: firstImageUrl,
              aciklama: aciklama,
              messageType: 'kayipEsyaAdmin',
            );
          }
        }
      } catch (_) {}
    }
  }

  Future<void> _sendAdminChatMessage({
    required String toUserId,
    required String message,
    required String postId,
    String? resimUrl,
    String? aciklama,
    String messageType = 'kayipEsyaAdmin',
  }) async {
    final chatId = toUserId.compareTo(_adminUid) < 0
        ? '${toUserId}_$_adminUid'
        : '${_adminUid}_$toUserId';

    final ts     = DateTime.now().millisecondsSinceEpoch;
    final msgRef =
        _db.collection('chats').doc(chatId).collection('messages').doc();

    await msgRef.set({
      'senderId'   : _adminUid,
      'receiverId' : toUserId,
      'message'    : message,
      'messageType': messageType,
      'postId'     : postId,
      'resimUrl'   : resimUrl,
      'aciklama'   : aciklama ?? '',
      'timestamp'  : ts,
      'seen'       : false,
      'messageId'  : msgRef.id,
      'deletedFor' : <String>[],
    });

    final batch = _db.batch();
    batch.set(
      _db.collection('users').doc(_adminUid).collection('inbox').doc(toUserId),
      {
        'otherUserId': toUserId,
        'lastMessage': message,
        'timestamp'  : ts,
        'seen'       : true,
      },
      SetOptions(merge: true),
    );
    batch.set(
      _db.collection('users').doc(toUserId).collection('inbox').doc(_adminUid),
      {
        'otherUserId': _adminUid,
        'lastMessage': message,
        'timestamp'  : ts,
        'seen'       : false,
      },
      SetOptions(merge: true),
    );
    await batch.commit();
  }

  void _deleteUrl(String url) {
    try { _storage.refFromURL(url).delete(); } catch (_) {}
  }
}