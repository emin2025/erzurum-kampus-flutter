import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:erzurum_kampus/core/turkce.dart';

/// Not isteği: "Bu dersin notu olan var mı?"  (noteRequests/{id})
///
/// Satın alma talebinden farklıdır: istek herkese açıktır, notu olan biri
/// notunu paylaşınca karşılanır ve isteyene haber gider.
class NoteRequest {
  const NoteRequest({
    required this.id,
    required this.userId,
    this.userAd = '',
    this.userPhotoUrl = '',
    this.dersAdi = '',
    this.fakulte = '',
    this.bolum = '',
    this.donem = '',
    this.sinavTipi = 'Genel',
    this.aciklama = '',
    this.durum = bekliyor,
    this.karsilayanUserId,
    this.karsilayanNoteId,
    this.karsilayanPaylasimTuru,
    this.karsilayanBaslik,
    this.karsilayanFiyat,
    this.timestamp,
  });

  static const bekliyor = 'bekliyor';
  static const karsilandi = 'karsilandi';

  static const sinavTipleri = ['Genel', 'Vize', 'Final', 'Büt', 'Quiz'];

  final String id;
  final String userId;
  final String userAd;
  final String userPhotoUrl;
  final String dersAdi;
  final String fakulte;
  final String bolum;
  final String donem;
  final String sinavTipi;
  final String aciklama;
  final String durum;
  final String? karsilayanUserId;
  final String? karsilayanNoteId;

  /// 'bagis' | 'satis'
  final String? karsilayanPaylasimTuru;
  final String? karsilayanBaslik;
  final double? karsilayanFiyat;
  final DateTime? timestamp;

  bool get isKarsilandi => durum == karsilandi;

  /// Aynı ders ve aynı sınav için ikinci istek açılmasın diye.
  bool ayniIstek(String ders, String sinav) =>
      sinavTipi == sinav &&
      Turkce.aramaAnahtari(dersAdi) == Turkce.aramaAnahtari(ders);

  /// Aranan bütün kelimeler istekte geçiyor mu? Büyük/küçük harf ve Türkçe
  /// karakter farkı önemsizdir ("yapilari" → "Veri Yapıları").
  bool eslesir(String aranan) {
    final kelimeler = Turkce.aramaAnahtari(aranan);
    if (kelimeler.isEmpty) return true;
    final metin = Turkce.aramaAnahtari(
      '$dersAdi $bolum $fakulte $sinavTipi $aciklama',
    );
    return kelimeler.split(' ').every(metin.contains);
  }

  factory NoteRequest.fromMap(Map<String, dynamic> d, String id) {
    String metin(String alan) => switch (d[alan]) {
          final String s => s.trim(),
          _ => '',
        };
    String? varsa(String alan) {
      final m = metin(alan);
      return m.isEmpty ? null : m;
    }

    final zaman = d['timestamp'];
    return NoteRequest(
      id: id,
      userId: metin('userId'),
      userAd: metin('userAd'),
      userPhotoUrl: metin('userPhotoUrl'),
      dersAdi: metin('dersAdi'),
      fakulte: metin('fakulte'),
      bolum: metin('bolum'),
      donem: metin('donem'),
      sinavTipi: varsa('sinavTipi') ?? 'Genel',
      aciklama: metin('aciklama'),
      durum: d['durum'] == karsilandi ? karsilandi : bekliyor,
      karsilayanUserId: varsa('karsilayanUserId'),
      karsilayanNoteId: varsa('karsilayanNoteId'),
      karsilayanPaylasimTuru: varsa('karsilayanPaylasimTuru'),
      karsilayanBaslik: varsa('karsilayanBaslik'),
      karsilayanFiyat: (d['karsilayanFiyat'] as num?)?.toDouble(),
      timestamp: zaman is Timestamp ? zaman.toDate() : null,
    );
  }

  factory NoteRequest.belgeden(DocumentSnapshot<Map<String, dynamic>> b) =>
      NoteRequest.fromMap(b.data() ?? const {}, b.id);

  /// Sunucuda aramaya hazır ön ekler: "Veri Yapıları" → v, ve, ver, veri, y…
  static List<String> aramaOnEkleri(String dersAdi) => {
        for (final kelime in Turkce.aramaAnahtari(dersAdi).split(' '))
          for (var i = 1; i <= kelime.length; i++) kelime.substring(0, i),
      }.toList();
}
