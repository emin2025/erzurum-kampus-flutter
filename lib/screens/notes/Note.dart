import 'package:cloud_firestore/cloud_firestore.dart';

class Note {
  final String id;
  final String userId;
  final String userAd;
  final String userPhotoUrl;
  final String baslik;
  final String aciklama;
  final String ders;
  final String universite;
  final String bolum;
  final String donem;
  final List<String> etiketler;
  final String paylasimTuru; // 'bagis' | 'satis'
  final double? fiyat;

  // 'pdf' → PDF notu (mevcut), 'metin' → Metin + görsel (Instagram stili)
  final String notTuru;

  // Metin notu içeriği (notTuru == 'metin' için)
  final String? icerik;

  // Metin notuna eklenen görseller (maks 4), notTuru == 'metin' için
  final List<String> resimler;

  // Ücretsiz notlar için herkese açık tam PDF URL'si.
  // Satış notları için null — dosya sadece onaylanan alıcılara ayrı servisten verilir.
  final String? dosyaUrl;

  final String? kapakResmiUrl;

  // Satış notları için önizleme görselleri (notun ilk sayfalarının fotoğrafları).
  // Herkes görebilir, içeriği tanıtır.
  final List<String> previewResimler;

  final int sayfaSayisi;
  final int indirmeSayisi;
  final int begeniSayisi;
  final int talepSayisi;
  final double degerlendirmeOrt;   // 0.0 – 5.0
  final int degerlendirmeSayisi;
  final DateTime? timestamp;

  const Note({
    required this.id,
    required this.userId,
    required this.userAd,
    required this.userPhotoUrl,
    required this.baslik,
    required this.aciklama,
    required this.ders,
    required this.universite,
    required this.bolum,
    required this.donem,
    required this.etiketler,
    required this.paylasimTuru,
    this.fiyat,
    this.notTuru = 'pdf',
    this.icerik,
    this.resimler = const [],
    this.dosyaUrl,
    this.kapakResmiUrl,
    required this.previewResimler,
    required this.sayfaSayisi,
    required this.indirmeSayisi,
    required this.begeniSayisi,
    required this.talepSayisi,
    this.degerlendirmeOrt = 0.0,
    this.degerlendirmeSayisi = 0,
    this.timestamp,
  });

  bool get isFree => paylasimTuru == 'bagis';
  bool get isMetin => notTuru == 'metin';

  factory Note.fromMap(Map<String, dynamic> data, String docId) {
    return Note(
      id: docId,
      userId: data['userId'] as String? ?? '',
      userAd: data['userAd'] as String? ?? 'Kullanıcı',
      userPhotoUrl: data['userPhotoUrl'] as String? ?? '',
      baslik: data['baslik'] as String? ?? '',
      aciklama: data['aciklama'] as String? ?? '',
      ders: data['ders'] as String? ?? '',
      universite: data['universite'] as String? ?? '',
      bolum: data['bolum'] as String? ?? '',
      donem: data['donem'] as String? ?? '',
      etiketler: List<String>.from(data['etiketler'] as List? ?? []),
      paylasimTuru: data['paylasimTuru'] as String? ?? 'bagis',
      fiyat: (data['fiyat'] as num?)?.toDouble(),
      notTuru: data['notTuru'] as String? ?? 'pdf',
      icerik: data['icerik'] as String?,
      resimler: List<String>.from(data['resimler'] as List? ?? []),
      dosyaUrl: data['dosyaUrl'] as String?,
      kapakResmiUrl: data['kapakResmiUrl'] as String?,
      previewResimler:
          List<String>.from(data['previewResimler'] as List? ?? []),
      sayfaSayisi: data['sayfaSayisi'] as int? ?? 0,
      indirmeSayisi: data['indirmeSayisi'] as int? ?? 0,
      begeniSayisi: data['begeniSayisi'] as int? ?? 0,
      talepSayisi: data['talepSayisi'] as int? ?? 0,
      degerlendirmeOrt: (data['degerlendirmeOrt'] as num?)?.toDouble() ?? 0.0,
      degerlendirmeSayisi: data['degerlendirmeSayisi'] as int? ?? 0,
      timestamp: (data['timestamp'] as Timestamp?)?.toDate(),
    );
  }

  Map<String, dynamic> toMap() => {
        'userId': userId,
        'userAd': userAd,
        'userPhotoUrl': userPhotoUrl,
        'baslik': baslik,
        'aciklama': aciklama,
        'ders': ders,
        'universite': universite,
        'bolum': bolum,
        'donem': donem,
        'etiketler': etiketler,
        'paylasimTuru': paylasimTuru,
        if (fiyat != null) 'fiyat': fiyat,
        'notTuru': notTuru,
        if (icerik != null) 'icerik': icerik,
        'resimler': resimler,
        if (dosyaUrl != null) 'dosyaUrl': dosyaUrl,
        if (kapakResmiUrl != null) 'kapakResmiUrl': kapakResmiUrl,
        'previewResimler': previewResimler,
        'sayfaSayisi': sayfaSayisi,
        'indirmeSayisi': indirmeSayisi,
        'begeniSayisi': begeniSayisi,
        'talepSayisi': talepSayisi,
        'timestamp': FieldValue.serverTimestamp(),
      };
}

// ── Değerlendirme modeli ──────────────────────────────────────────────────────

class NoteDegerlendirme {
  final String id; // buyerUid
  final String buyerAd;
  final String buyerPhotoUrl;
  final int yildiz; // 1-5
  final String yorum;
  final DateTime? timestamp;

  const NoteDegerlendirme({
    required this.id,
    required this.buyerAd,
    required this.buyerPhotoUrl,
    required this.yildiz,
    required this.yorum,
    this.timestamp,
  });

  factory NoteDegerlendirme.fromMap(Map<String, dynamic> data, String docId) {
    return NoteDegerlendirme(
      id: docId,
      buyerAd: data['buyerAd'] as String? ?? 'Kullanıcı',
      buyerPhotoUrl: data['buyerPhotoUrl'] as String? ?? '',
      yildiz: data['yildiz'] as int? ?? 5,
      yorum: data['yorum'] as String? ?? '',
      timestamp: (data['timestamp'] as Timestamp?)?.toDate(),
    );
  }
}

// ── Talep modeli ──────────────────────────────────────────────────────────────

class NoteTalep {
  final String id; // buyerUid
  final String userAd;
  final String userPhotoUrl;
  final String mesaj;
  // 'bekliyor' | 'onaylandi' | 'reddedildi'
  final String durum;
  final DateTime? timestamp;

  const NoteTalep({
    required this.id,
    required this.userAd,
    required this.userPhotoUrl,
    required this.mesaj,
    required this.durum,
    this.timestamp,
  });

  factory NoteTalep.fromMap(Map<String, dynamic> data, String docId) {
    return NoteTalep(
      id: docId,
      userAd: data['userAd'] as String? ?? 'Kullanıcı',
      userPhotoUrl: data['userPhotoUrl'] as String? ?? '',
      mesaj: data['mesaj'] as String? ?? '',
      durum: data['durum'] as String? ?? 'bekliyor',
      timestamp: (data['timestamp'] as Timestamp?)?.toDate(),
    );
  }
}
