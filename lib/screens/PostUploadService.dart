import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:erzurum_kampus/screens/FilterOptions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  PostUploadService — ilan medyasını Storage'a, ilanı Firestore'a yazar
//
//  • Medya 3'lü paralel yüklenir; ilerleme bayt bazında raporlanır.
//  • Bir dosya bile başarısız olursa kalan yüklemeler iptal edilir ve
//    yüklenenler silinir (Storage'da sahipsiz dosya kalmaz).
//  • Firestore kaydı başarısız olursa yüklenen medya geri alınır.
//  • Düzenlemede eski medya ancak kayıt BAŞARILI olduktan sonra silinir.
//  • Düzenleme ilanın yayın tarihini değiştirmez (akışta öne zıplamaz);
//    değişiklik zamanı 'guncellenmeTarihi' alanına yazılır.
//  • Tüm hatalar kullanıcıya gösterilebilir PostYuklemeHatasi'na çevrilir.
// ─────────────────────────────────────────────────────────────────────────────

// ═════════════════════════════════════════════════════════════════════════════
//  Girdi / çıktı modelleri
// ═════════════════════════════════════════════════════════════════════════════

/// İlanın metin ve seçim alanları (medya hariç).
class IlanVerisi {
  const IlanVerisi({
    required this.paylasimTuru,
    required this.kategori,
    required this.altKategori,
    required this.konum,
    required this.konumLat,
    required this.konumLng,
    required this.fiyat,
    required this.aciklama,
    required this.esyaDurumu,
    required this.hedefKitle,
    required this.universite,
    required this.etiketler,
    required this.kayipEsyaSahibi,
    required this.kayipTuru,
  });

  final String paylasimTuru;
  final String kategori;
  final String altKategori;
  final String konum;
  final double? konumLat;
  final double? konumLng;

  /// Tam TL; yalnızca ikinci el ilanlarda dolu.
  final int? fiyat;
  final String aciklama;
  final String esyaDurumu;
  final String hedefKitle;
  final String universite;
  final List<String> etiketler;
  final String kayipEsyaSahibi;

  /// Yalnızca kayıp eşya ilanlarında: KayipTuru.buldum | KayipTuru.kaybettim
  final String? kayipTuru;

  bool get kayipEsya => paylasimTuru == PostType.kayipEsya;
  bool get koordinatVar => konumLat != null && konumLng != null;

  /// Önceki sürümlerle birebir aynı alanlar. 'fiyat' metin olarak kalır
  /// ("1500" ya da "-"): teklif ekranı bu alanı double.tryParse ile okur.
  Map<String, dynamic> temelAlanlar() => {
        'paylasimTuru'   : paylasimTuru,
        'kategori'       : kategori,
        'altKategori'    : altKategori,
        'konum'          : konum,
        'fiyat'          : fiyat?.toString() ?? '-',
        'aciklama'       : aciklama,
        'esyaDurumu'     : esyaDurumu,
        'hedefKitle'     : hedefKitle,
        'universite'     : universite,
        'etiketler'      : etiketler,
        'kayipEsyaSahibi': kayipEsyaSahibi,
      };

  /// Bu sürümle gelen alanlar.
  Map<String, dynamic> yeniAlanlar() => {
        if (kayipEsya && kayipTuru != null) 'kayipTuru': kayipTuru,
        if (fiyat != null) 'fiyatSayi': fiyat,
      };
}

/// Sıralı fotoğraf girdisi: yüklenecek yeni dosya ya da korunacak mevcut URL.
class ResimGirdisi {
  ResimGirdisi.dosya(File this.dosya) : url = null;
  ResimGirdisi.url(String this.url) : dosya = null;

  final File? dosya;
  final String? url;
}

/// Sıralı video girdisi: yeni (dosya + kapak) ya da mevcut (URL + kapak URL).
class VideoGirdisi {
  VideoGirdisi.dosya(File this.dosya, File this.kapak)
      : url = null,
        kapakUrl = null;
  VideoGirdisi.url(String this.url, this.kapakUrl)
      : dosya = null,
        kapak = null;

  final File? dosya;
  final File? kapak;
  final String? url;
  final String? kapakUrl;
}

enum YuklemeAsamasi { medya, kayit }

/// [oran] 0–1 arası; [asama] medya yüklemesi mi, Firestore kaydı mı.
typedef YuklemeIlerlemesi = void Function(double oran, YuklemeAsamasi asama);

class YayinSonucu {
  const YayinSonucu({required this.postId, required this.resimUrlleri});

  final String postId;
  final List<String> resimUrlleri;

  String? get kapakResmi => resimUrlleri.isEmpty ? null : resimUrlleri.first;
}

/// Kullanıcıya doğrudan gösterilebilecek hata.
class PostYuklemeHatasi implements Exception {
  const PostYuklemeHatasi(this.baslik, this.mesaj, [this.neden]);

  final String baslik;
  final String mesaj;
  final Object? neden;

  static const _baglanti = PostYuklemeHatasi(
    'İnternet bağlantısı yok',
    'Bağlantını kontrol edip tekrar dener misin? Girdiğin bilgiler yerinde duruyor.',
  );

  factory PostYuklemeHatasi.from(Object e) {
    if (e is PostYuklemeHatasi) return e;
    if (e is SocketException || e is TimeoutException) return _baglanti;
    if (e is FirebaseException) {
      switch (e.code) {
        case 'unavailable':
        case 'network-request-failed':
        case 'deadline-exceeded':
        case 'retry-limit-exceeded':
          return _baglanti;
        case 'permission-denied':
        case 'unauthorized':
          return PostYuklemeHatasi(
              'Bu işlem için yetkin yok',
              'Çıkış yapıp tekrar giriş yapmayı dener misin?', e);
        case 'unauthenticated':
          return PostYuklemeHatasi(
              'Oturumun kapanmış',
              'Tekrar giriş yapıp deneyebilirsin; bilgilerin yerinde duruyor.', e);
        case 'quota-exceeded':
        case 'resource-exhausted':
          return PostYuklemeHatasi(
              'Sunucu şu an çok yoğun',
              'Birkaç dakika sonra tekrar dener misin?', e);
        case 'canceled':
          return PostYuklemeHatasi(
              'Yükleme yarıda kaldı',
              'İstersen hemen tekrar deneyebilirsin.', e);
        case 'not-found':
        case 'object-not-found':
          return PostYuklemeHatasi(
              'İlan bulunamadı',
              'Silinmiş ya da kaldırılmış olabilir.', e);
      }
    }
    return PostYuklemeHatasi(
      'Bir şeyler ters gitti',
      'İlanın kaydedilemedi. Girdiğin bilgiler yerinde duruyor; tekrar dener misin?',
      e,
    );
  }

  @override
  String toString() => 'PostYuklemeHatasi($baslik — $mesaj; neden: $neden)';
}

// ═════════════════════════════════════════════════════════════════════════════
//  Servis
// ═════════════════════════════════════════════════════════════════════════════

class PostUploadService {
  PostUploadService._();
  static final PostUploadService instance = PostUploadService._();

  final _db      = FirebaseFirestore.instance;
  final _storage = FirebaseStorage.instance;
  final _auth    = FirebaseAuth.instance;
  final _uuid    = const Uuid();

  static const int _esZamanliYukleme = 3;

  /// Eski sürümün düzenlemede güncellediği alanlar — Firestore kuralları yeni
  /// alanları henüz tanımıyorsa yedek olarak yalnızca bunlar yazılır.
  static const _eskiGuncellemeAlanlari = {
    'konum', 'konumLat', 'konumLng', 'fiyat', 'aciklama', 'kategori',
    'altKategori', 'resimler', 'videolar', 'video_resim',
  };

  String _uidGerekli() {
    final uid = _auth.currentUser?.uid;
    if (uid == null) {
      throw const PostYuklemeHatasi(
          'Oturumun kapanmış', 'Tekrar giriş yapıp deneyebilirsin; bilgilerin yerinde duruyor.');
    }
    return uid;
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  YENİ İLAN
  // ══════════════════════════════════════════════════════════════════════════

  Future<YayinSonucu> publishPost({
    required IlanVerisi veri,
    required List<ResimGirdisi> resimler,
    required List<VideoGirdisi> videolar,
    YuklemeIlerlemesi? onIlerleme,
  }) async {
    try {
      final uid    = _uidGerekli();
      final docRef = _db.collection('Posts').doc();

      final medya = await _medyayiYukle(
        uid: uid, resimler: resimler, videolar: videolar, onIlerleme: onIlerleme);
      onIlerleme?.call(1, YuklemeAsamasi.kayit);

      final temel = <String, dynamic>{
        'documentId' : docRef.id,
        'userId'     : uid,
        'tarih'      : FieldValue.serverTimestamp(),
        ...veri.temelAlanlar(),
        if (veri.koordinatVar) 'konumLat': veri.konumLat,
        if (veri.koordinatVar) 'konumLng': veri.konumLng,
        'resimler'   : medya.resimler,
        'videolar'   : medya.videolar,
        'video_resim': medya.kapaklar,
      };
      final yeni = <String, dynamic>{
        'durum': IlanDurumu.aktif,
        ...veri.yeniAlanlar(),
      };

      try {
        await _yeniAlanlarlaYaz(
          yeniIle: () => docRef.set({...temel, ...yeni}),
          eskiIle: () => docRef.set(temel),
        );
      } catch (_) {
        await medya.geriAl();
        rethrow;
      }

      return YayinSonucu(postId: docRef.id, resimUrlleri: medya.resimler);
    } catch (e) {
      throw PostYuklemeHatasi.from(e);
    }
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  DÜZENLE
  // ══════════════════════════════════════════════════════════════════════════

  Future<YayinSonucu> updatePost({
    required String postId,
    required IlanVerisi veri,
    required List<ResimGirdisi> resimler,
    required List<VideoGirdisi> videolar,
    YuklemeIlerlemesi? onIlerleme,
  }) async {
    try {
      final uid    = _uidGerekli();
      final docRef = _db.collection('Posts').doc(postId);
      final snap   = await docRef.get();
      if (!snap.exists) {
        throw const PostYuklemeHatasi('İlan bulunamadı', 'Silinmiş ya da kaldırılmış olabilir.');
      }
      final eski = snap.data()!;
      if (eski['userId'] != uid) {
        throw const PostYuklemeHatasi(
            'Bu ilan sana ait değil', 'Yalnızca kendi ilanlarını düzenleyebilirsin.');
      }

      final medya = await _medyayiYukle(
        uid: uid, resimler: resimler, videolar: videolar, onIlerleme: onIlerleme);
      onIlerleme?.call(1, YuklemeAsamasi.kayit);

      // İlan türü yayından sonra değişmez; yayın tarihi korunur.
      final temel = <String, dynamic>{
        ...veri.temelAlanlar()..remove('paylasimTuru'),
        // Pin kaldırıldıysa eski koordinat da silinsin (eskiden kalıyordu).
        'konumLat'   : veri.koordinatVar ? veri.konumLat : FieldValue.delete(),
        'konumLng'   : veri.koordinatVar ? veri.konumLng : FieldValue.delete(),
        'resimler'   : medya.resimler,
        'videolar'   : medya.videolar,
        'video_resim': medya.kapaklar,
      };
      final yeni = <String, dynamic>{
        ...veri.yeniAlanlar(),
        'guncellenmeTarihi': FieldValue.serverTimestamp(),
      };

      try {
        await _yeniAlanlarlaYaz(
          yeniIle: () => docRef.update({...temel, ...yeni}),
          eskiIle: () => docRef.update({
            for (final e in temel.entries)
              if (_eskiGuncellemeAlanlari.contains(e.key)) e.key: e.value,
          }),
        );
      } catch (_) {
        await medya.geriAl();
        rethrow;
      }

      // Kayıt başarılı → artık kullanılmayan eski dosyaları temizle.
      final kalanlar = {...medya.resimler, ...medya.videolar, ...medya.kapaklar};
      for (final alan in const ['resimler', 'videolar', 'video_resim']) {
        final liste = eski[alan];
        if (liste is! List) continue;
        for (final url in liste.map((e) => e.toString())) {
          if (!kalanlar.contains(url)) _urlSil(url);
        }
      }

      return YayinSonucu(postId: postId, resimUrlleri: medya.resimler);
    } catch (e) {
      throw PostYuklemeHatasi.from(e);
    }
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  DÜZENLEME İÇİN VERİ
  // ══════════════════════════════════════════════════════════════════════════

  Future<Map<String, dynamic>?> fetchPostForEdit(String postId) async {
    final snap = await _db
        .collection('Posts')
        .doc(postId)
        .get()
        .timeout(const Duration(seconds: 12));
    return snap.exists ? snap.data() : null;
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  Yardımcılar
  // ══════════════════════════════════════════════════════════════════════════

  /// Yeni alanlarla yazmayı dener. Firestore kuralları yeni alanlara henüz
  /// izin vermiyorsa (permission-denied) eski alan setiyle bir kez daha dener;
  /// böylece kurallar güncellenene kadar ilan verme asla kırılmaz.
  Future<void> _yeniAlanlarlaYaz({
    required Future<void> Function() yeniIle,
    required Future<void> Function() eskiIle,
  }) async {
    try {
      await yeniIle();
    } on FirebaseException catch (e) {
      if (e.code != 'permission-denied') rethrow;
      debugPrint('Firestore kuralları yeni ilan alanlarını reddetti; eski alan '
          'setiyle yazılıyor. Kurallara ekleyin: durum, kayipTuru, fiyatSayi, '
          'guncellenmeTarihi, esyaDurumu, hedefKitle, universite, etiketler, kayipEsyaSahibi');
      await eskiIle();
    }
  }

  Future<_YuklenenMedya> _medyayiYukle({
    required String uid,
    required List<ResimGirdisi> resimler,
    required List<VideoGirdisi> videolar,
    YuklemeIlerlemesi? onIlerleme,
  }) async {
    // Her ilan için benzersiz klasör: eş zamanlı yüklemeler çakışmaz.
    final klasor = '${uid}_${_uuid.v4()}';
    final parcalar = <_YuklemeParcasi>[];

    final resimParcalari = <_YuklemeParcasi?>[];
    for (var i = 0; i < resimler.length; i++) {
      final dosya = resimler[i].dosya;
      if (dosya == null) {
        resimParcalari.add(null);
        continue;
      }
      final p = _YuklemeParcasi(
          dosya, 'post_images/$klasor/${_uuid.v4()}_$i.${_uzanti(dosya, 'jpg')}');
      parcalar.add(p);
      resimParcalari.add(p);
    }

    final videoParcalari = <(_YuklemeParcasi, _YuklemeParcasi)?>[];
    for (var i = 0; i < videolar.length; i++) {
      final v = videolar[i];
      if (v.dosya == null || v.kapak == null) {
        videoParcalari.add(null);
        continue;
      }
      final video = _YuklemeParcasi(
          v.dosya!, 'post_videos/$klasor/${_uuid.v4()}_$i.${_uzanti(v.dosya!, 'mp4')}');
      final kapak = _YuklemeParcasi(
          v.kapak!, 'post_thumbnails/$klasor/${_uuid.v4()}_$i.jpg');
      parcalar..add(video)..add(kapak);
      videoParcalari.add((video, kapak));
    }

    await _paralelYukle(parcalar, onIlerleme);

    final resimUrl = <String>[];
    for (var i = 0; i < resimler.length; i++) {
      final url = resimParcalari[i]?.url ?? resimler[i].url;
      if (url != null && url.isNotEmpty) resimUrl.add(url);
    }

    final videoUrl = <String>[];
    final kapakUrl = <String>[];
    for (var i = 0; i < videolar.length; i++) {
      final yeni = videoParcalari[i];
      final url   = yeni?.$1.url ?? videolar[i].url;
      final kapak = yeni?.$2.url ?? videolar[i].kapakUrl;
      if (url == null || url.isEmpty) continue;
      videoUrl.add(url);
      if (kapak != null && kapak.isNotEmpty) kapakUrl.add(kapak);
    }

    return _YuklenenMedya(
      resimler: resimUrl,
      videolar: videoUrl,
      kapaklar: kapakUrl,
      yeniRefler: [for (final p in parcalar) if (p.ref != null) p.ref!],
    );
  }

  Future<void> _paralelYukle(
      List<_YuklemeParcasi> parcalar, YuklemeIlerlemesi? onIlerleme) async {
    if (parcalar.isEmpty) {
      onIlerleme?.call(1, YuklemeAsamasi.medya);
      return;
    }

    for (final p in parcalar) {
      p.boyut = math.max(1, await p.dosya.length());
    }
    final toplam = parcalar.fold<int>(0, (t, p) => t + p.boyut);

    void bildir() {
      final aktarilan =
          parcalar.fold<int>(0, (t, p) => t + math.min(p.aktarilan, p.boyut));
      onIlerleme?.call(aktarilan / toplam, YuklemeAsamasi.medya);
    }

    var sira = 0;
    var hataOldu = false;
    final aktifGorevler = <UploadTask>{};

    Future<void> isci() async {
      while (!hataOldu) {
        final index = sira++;
        if (index >= parcalar.length) return;
        final p = parcalar[index];

        final gorev = _storage.ref(p.yol).putFile(
              p.dosya,
              SettableMetadata(
                contentType: _icerikTuru(p.yol),
                // Dosya adları benzersiz (uuid) → uzun süre önbelleklenebilir.
                cacheControl: 'public, max-age=31536000',
              ),
            );
        aktifGorevler.add(gorev);
        final abonelik = gorev.snapshotEvents.listen(
          (s) {
            p.aktarilan = s.bytesTransferred;
            bildir();
          },
          onError: (_) {},
        );

        try {
          final snap = await gorev;
          p.ref = snap.ref;
          p.aktarilan = p.boyut;
          bildir();
          p.url = await snap.ref.getDownloadURL();
        } catch (_) {
          if (!hataOldu) {
            hataOldu = true;
            for (final g in aktifGorevler) {
              if (!identical(g, gorev)) g.cancel().ignore();
            }
          }
          rethrow;
        } finally {
          aktifGorevler.remove(gorev);
          await abonelik.cancel();
        }
      }
    }

    try {
      await Future.wait(List.generate(
        math.min(_esZamanliYukleme, parcalar.length),
        (_) => isci(),
      ));
    } catch (_) {
      for (final p in parcalar) {
        p.ref?.delete().ignore();
      }
      rethrow;
    }
  }

  static String _uzanti(File dosya, String varsayilan) {
    final yol = dosya.path;
    final nokta = yol.lastIndexOf('.');
    final ayirici = math.max(yol.lastIndexOf('/'), yol.lastIndexOf(r'\'));
    if (nokta <= ayirici) return varsayilan;
    final uzanti = yol.substring(nokta + 1).toLowerCase();
    final gecerli = uzanti.isNotEmpty &&
        uzanti.length <= 5 &&
        RegExp(r'^[a-z0-9]+$').hasMatch(uzanti);
    return gecerli ? uzanti : varsayilan;
  }

  static String _icerikTuru(String yol) {
    final uzanti = yol.substring(yol.lastIndexOf('.') + 1).toLowerCase();
    return switch (uzanti) {
      'png'  => 'image/png',
      'webp' => 'image/webp',
      'heic' => 'image/heic',
      'heif' => 'image/heif',
      'gif'  => 'image/gif',
      'mp4'  => 'video/mp4',
      'mov'  => 'video/quicktime',
      'm4v'  => 'video/x-m4v',
      '3gp'  => 'video/3gpp',
      'webm' => 'video/webm',
      'mkv'  => 'video/x-matroska',
      _ when yol.startsWith('post_videos/') => 'video/mp4',
      _      => 'image/jpeg',
    };
  }

  void _urlSil(String url) {
    try {
      _storage.refFromURL(url).delete().ignore();
    } catch (_) {}
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  SİLİNEN İLANIN MEDYASI
  // ══════════════════════════════════════════════════════════════════════════

  /// İlan kaydındaki fotoğraf, video ve kapak dosyalarını Storage'dan siler.
  ///
  /// İlan kaydı silindikten sonra çağrılır; tek tek hatalar yutulur (dosya
  /// zaten silinmiş olabilir). Hesap silmede de kullanılır: silinen
  /// kullanıcının fotoğrafları bağlantıyla erişilebilir hâlde kalmasın.
  Future<void> ilanMedyasiniSil(Map<String, dynamic> ilan) async {
    final urller = <String>{
      for (final alan in const ['resimler', 'videolar', 'video_resim'])
        if (ilan[alan] case final List<dynamic> liste)
          for (final url in liste)
            if (url is String && url.startsWith('http')) url,
    };
    await Future.wait(urller.map((url) async {
      try {
        await _storage.refFromURL(url).delete();
      } catch (e) {
        debugPrint('İlan medyası silinemedi: $e');
      }
    }));
  }
}

class _YuklemeParcasi {
  _YuklemeParcasi(this.dosya, this.yol);

  final File dosya;
  final String yol;
  int boyut = 1;
  int aktarilan = 0;
  Reference? ref;
  String? url;
}

class _YuklenenMedya {
  _YuklenenMedya({
    required this.resimler,
    required this.videolar,
    required this.kapaklar,
    required List<Reference> yeniRefler,
  }) : _yeniRefler = yeniRefler;

  final List<String> resimler;
  final List<String> videolar;
  final List<String> kapaklar;
  final List<Reference> _yeniRefler;

  /// Bu işlemde yüklenen dosyaları siler (Firestore kaydı başarısız olduysa).
  Future<void> geriAl() async {
    await Future.wait(_yeniRefler.map((r) => r.delete().catchError((_) {})));
  }
}
