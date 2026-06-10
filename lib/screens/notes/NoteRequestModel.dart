import 'package:cloud_firestore/cloud_firestore.dart';

class NoteRequest {
  final String id;
  final String userId;
  final String userAd;
  final String userPhotoUrl;
  final String dersAdi;
  final String fakulte;
  final String bolum;
  final String donem;
  final String sinavTipi; // 'Vize' | 'Final' | 'Büt' | 'Quiz' | 'Genel'
  final String aciklama;
  final String durum; // 'bekliyor' | 'karsilandi'
  final String? karsilayanUserId;
  final String? karsilayanNoteId;
  final String? karsilayanPaylasimTuru; // 'bagis' | 'satis'
  final String? karsilayanBaslik;
  final double? karsilayanFiyat;
  final DateTime? timestamp;

  const NoteRequest({
    required this.id,
    required this.userId,
    required this.userAd,
    required this.userPhotoUrl,
    required this.dersAdi,
    required this.fakulte,
    required this.bolum,
    required this.donem,
    required this.sinavTipi,
    required this.aciklama,
    required this.durum,
    this.karsilayanUserId,
    this.karsilayanNoteId,
    this.karsilayanPaylasimTuru,
    this.karsilayanBaslik,
    this.karsilayanFiyat,
    this.timestamp,
  });

  bool get isKarsilandi => durum == 'karsilandi';

  factory NoteRequest.fromMap(Map<String, dynamic> data, String docId) {
    return NoteRequest(
      id: docId,
      userId: data['userId'] as String? ?? '',
      userAd: data['userAd'] as String? ?? 'Kullanıcı',
      userPhotoUrl: data['userPhotoUrl'] as String? ?? '',
      dersAdi: data['dersAdi'] as String? ?? '',
      fakulte: data['fakulte'] as String? ?? '',
      bolum: data['bolum'] as String? ?? '',
      donem: data['donem'] as String? ?? '',
      sinavTipi: data['sinavTipi'] as String? ?? 'Genel',
      aciklama: data['aciklama'] as String? ?? '',
      durum: data['durum'] as String? ?? 'bekliyor',
      karsilayanUserId: data['karsilayanUserId'] as String?,
      karsilayanNoteId: data['karsilayanNoteId'] as String?,
      karsilayanPaylasimTuru: data['karsilayanPaylasimTuru'] as String?,
      karsilayanBaslik: data['karsilayanBaslik'] as String?,
      karsilayanFiyat: (data['karsilayanFiyat'] as num?)?.toDouble(),
      timestamp: (data['timestamp'] as Timestamp?)?.toDate(),
    );
  }

  Map<String, dynamic> toMap() => {
        'userId': userId,
        'userAd': userAd,
        'userPhotoUrl': userPhotoUrl,
        'dersAdi': dersAdi,
        'fakulte': fakulte,
        'bolum': bolum,
        'donem': donem,
        'sinavTipi': sinavTipi,
        'aciklama': aciklama,
        'durum': durum,
        if (karsilayanUserId != null) 'karsilayanUserId': karsilayanUserId,
        if (karsilayanNoteId != null) 'karsilayanNoteId': karsilayanNoteId,
        if (karsilayanPaylasimTuru != null)
          'karsilayanPaylasimTuru': karsilayanPaylasimTuru,
        if (karsilayanBaslik != null) 'karsilayanBaslik': karsilayanBaslik,
        if (karsilayanFiyat != null) 'karsilayanFiyat': karsilayanFiyat,
        // Arama için: dersAdi'nin kelime bazlı lowercase listesi
        'searchKeys': _searchKeys(dersAdi),
        'timestamp': FieldValue.serverTimestamp(),
      };

  static List<String> _searchKeys(String dersAdi) {
    final kelimeler = dersAdi.toLowerCase().trim().split(RegExp(r'\s+'));
    final keys = <String>{};
    // Her kelimeyi ve tüm prefixlerini ekle (Firestore array-contains için)
    for (final kelime in kelimeler) {
      for (int i = 1; i <= kelime.length; i++) {
        keys.add(kelime.substring(0, i));
      }
    }
    return keys.toList();
  }
}
