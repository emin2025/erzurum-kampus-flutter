import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:erzurum_kampus/core/turkce.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  Ders notu modeli
//
//  Firestore: notes/{notId}. Alan adları eski sürümle aynı kalır (eski
//  uygulama da aynı belgeleri okur):
//    paylasimTuru 'bagis' | 'satis', notTuru 'pdf' | 'metin' (fotoğraf notu)
//
//  Sayaçlar (beğeni, bekleyen talep, satış, puan) ve aramaAnahtarlari
//  sunucuda hesaplanır; uygulama bunları yalnızca okur.
// ─────────────────────────────────────────────────────────────────────────────

enum NotTuru {
  pdf('pdf'),
  fotograf('metin');

  const NotTuru(this.kayit);
  final String kayit;

  static NotTuru oku(Object? v) => v == 'metin' ? fotograf : pdf;
  String get etiket => this == pdf ? 'PDF' : 'Fotoğraf';
}

enum PaylasimTuru {
  ucretsiz('bagis'),
  satilik('satis');

  const PaylasimTuru(this.kayit);
  final String kayit;

  static PaylasimTuru oku(Object? v) => v == 'satis' ? satilik : ucretsiz;
}

enum TalepDurumu {
  yok,
  bekliyor,
  onaylandi,
  reddedildi;

  static TalepDurumu oku(Object? v) => switch (v) {
    'bekliyor' => bekliyor,
    'onaylandi' => onaylandi,
    'reddedildi' => reddedildi,
    _ => yok,
  };

  String? get kayit => this == yok ? null : name;
}

/// Not kaydının durumu: satıcı alıcısı olan notu silmek yerine yayından
/// kaldırır; alıcılar erişimini korur.
abstract final class NotDurumu {
  static const yayinda = 'yayinda';
  static const kaldirildi = 'kaldirildi';
}

class DersNotu {
  const DersNotu({
    required this.id,
    required this.userId,
    this.userAd = '',
    this.userPhotoUrl = '',
    this.baslik = '',
    this.aciklama = '',
    this.ders = '',
    this.universite = '',
    this.bolum = '',
    this.donem = '',
    this.etiketler = const [],
    this.paylasim = PaylasimTuru.ucretsiz,
    this.tur = NotTuru.pdf,
    this.fiyat,
    this.icerik,
    this.resimler = const [],
    this.dosyaUrl,
    this.kapakResmiUrl,
    this.previewResimler = const [],
    this.kilitliResimSayisi = 0,
    this.sayfaSayisi = 0,
    this.indirmeSayisi = 0,
    this.begeniSayisi = 0,
    this.talepSayisi = 0,
    this.satisSayisi = 0,
    this.degerlendirmeOrt = 0,
    this.degerlendirmeSayisi = 0,
    this.aramaAnahtarlari = const [],
    this.durum = NotDurumu.yayinda,
    this.timestamp,
  });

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
  final PaylasimTuru paylasim;
  final NotTuru tur;
  final double? fiyat;

  /// Fotoğraf notunun isteğe bağlı açıklama metni.
  final String? icerik;

  /// Herkese açık fotoğraflar: ücretsiz notta hepsi, satılıkta önizlemeler.
  final List<String> resimler;

  /// Ücretsiz PDF notunun bağlantısı (satılıkta yok).
  final String? dosyaUrl;
  final String? kapakResmiUrl;

  /// Satılık PDF notunun önizleme görselleri.
  final List<String> previewResimler;

  /// Satılık fotoğraf notunda yalnızca alıcıya açılan sayfa sayısı.
  final int kilitliResimSayisi;

  final int sayfaSayisi;
  final int indirmeSayisi;
  final int begeniSayisi;

  /// Bekleyen satın alma talebi sayısı.
  final int talepSayisi;
  final int satisSayisi;
  final double degerlendirmeOrt;
  final int degerlendirmeSayisi;
  final List<String> aramaAnahtarlari;
  final String durum;
  final DateTime? timestamp;

  bool get satilik => paylasim == PaylasimTuru.satilik;
  bool get ucretsiz => paylasim == PaylasimTuru.ucretsiz;
  bool get fotografli => tur == NotTuru.fotograf;
  bool get yayinda => durum != NotDurumu.kaldirildi;

  /// Kartta ve listelerde gösterilecek görsel.
  String? get kapak {
    if (kapakResmiUrl case final k? when k.isNotEmpty) return k;
    if (previewResimler.isNotEmpty) return previewResimler.first;
    if (resimler.isNotEmpty) return resimler.first;
    return null;
  }

  /// Herkesin görebildiği sayfalar.
  List<String> get onizlemeler => fotografli ? resimler : previewResimler;

  /// Fotoğraf notunun toplam sayfası (açık + kilitli).
  int get fotografSayisi => resimler.length + kilitliResimSayisi;

  bool sahibi(String? uid) => uid != null && uid == userId;

  factory DersNotu.fromMap(Map<String, dynamic> d, String id) {
    List<String> liste(Object? v) => v is List
        ? v.whereType<String>().where((s) => s.isNotEmpty).toList()
        : const [];
    int sayi(Object? v) => v is num ? v.toInt() : 0;
    String metin(Object? v) => v is String ? v : '';
    final zaman = d['timestamp'];
    return DersNotu(
      id: id,
      userId: metin(d['userId']),
      userAd: metin(d['userAd']),
      userPhotoUrl: metin(d['userPhotoUrl']),
      baslik: metin(d['baslik']),
      aciklama: metin(d['aciklama']),
      ders: metin(d['ders']),
      universite: metin(d['universite']),
      bolum: metin(d['bolum']),
      donem: metin(d['donem']),
      etiketler: liste(d['etiketler']),
      paylasim: PaylasimTuru.oku(d['paylasimTuru']),
      tur: NotTuru.oku(d['notTuru']),
      fiyat: (d['fiyat'] as num?)?.toDouble(),
      icerik: d['icerik'] as String?,
      resimler: liste(d['resimler']),
      dosyaUrl: d['dosyaUrl'] as String?,
      kapakResmiUrl: d['kapakResmiUrl'] as String?,
      previewResimler: liste(d['previewResimler']),
      kilitliResimSayisi: sayi(d['kilitliResimSayisi']),
      sayfaSayisi: sayi(d['sayfaSayisi']),
      indirmeSayisi: sayi(d['indirmeSayisi']),
      begeniSayisi: sayi(d['begeniSayisi']),
      talepSayisi: sayi(d['talepSayisi']),
      satisSayisi: sayi(d['satisSayisi']),
      degerlendirmeOrt: (d['degerlendirmeOrt'] as num?)?.toDouble() ?? 0,
      degerlendirmeSayisi: sayi(d['degerlendirmeSayisi']),
      aramaAnahtarlari: liste(d['aramaAnahtarlari']),
      durum: d['durum'] == NotDurumu.kaldirildi
          ? NotDurumu.kaldirildi
          : NotDurumu.yayinda,
      timestamp: zaman is Timestamp ? zaman.toDate() : null,
    );
  }

  factory DersNotu.belgeden(DocumentSnapshot<Map<String, dynamic>> b) =>
      DersNotu.fromMap(b.data() ?? const {}, b.id);
}

/// Satıcının gördüğü satın alma talebi: notes/{notId}/talepler/{aliciUid}.
class NotTalebi {
  const NotTalebi({
    required this.aliciUid,
    required this.durum,
    this.userAd = '',
    this.userPhotoUrl = '',
    this.mesaj = '',
    this.zaman,
  });

  final String aliciUid;
  final TalepDurumu durum;
  final String userAd;
  final String userPhotoUrl;
  final String mesaj;
  final DateTime? zaman;

  factory NotTalebi.belgeden(DocumentSnapshot<Map<String, dynamic>> b) {
    final d = b.data() ?? const <String, dynamic>{};
    final z = d['timestamp'];
    return NotTalebi(
      aliciUid: b.id,
      durum: TalepDurumu.oku(d['durum']),
      userAd: (d['userAd'] as String?) ?? '',
      userPhotoUrl: (d['userPhotoUrl'] as String?) ?? '',
      mesaj: (d['mesaj'] as String?) ?? '',
      zaman: z is Timestamp ? z.toDate() : null,
    );
  }
}

/// Alıcının "Taleplerim" satırı: users/{uid}/notTaleplerim/{notId}
/// (sunucu yazar).
class TalepOzeti {
  const TalepOzeti({
    required this.notId,
    required this.durum,
    this.baslik = '',
    this.ders = '',
    this.kapak,
    this.tur = NotTuru.pdf,
    this.fiyat,
    this.saticiUid = '',
    this.saticiAd = '',
    this.guncelleme,
  });

  final String notId;
  final TalepDurumu durum;
  final String baslik;
  final String ders;
  final String? kapak;
  final NotTuru tur;
  final double? fiyat;
  final String saticiUid;
  final String saticiAd;
  final DateTime? guncelleme;

  factory TalepOzeti.belgeden(DocumentSnapshot<Map<String, dynamic>> b) {
    final d = b.data() ?? const <String, dynamic>{};
    final g = d['guncelleme'];
    return TalepOzeti(
      notId: b.id,
      durum: TalepDurumu.oku(d['durum']),
      baslik: (d['baslik'] as String?) ?? '',
      ders: (d['ders'] as String?) ?? '',
      kapak: d['kapak'] as String?,
      tur: NotTuru.oku(d['notTuru']),
      fiyat: (d['fiyat'] as num?)?.toDouble(),
      saticiUid: (d['saticiUid'] as String?) ?? '',
      saticiAd: (d['saticiAd'] as String?) ?? '',
      guncelleme: g is Timestamp ? g.toDate() : null,
    );
  }
}

/// notes/{notId}/degerlendirmeler/{aliciUid}
class NotDegerlendirmesi {
  const NotDegerlendirmesi({
    required this.aliciUid,
    required this.yildiz,
    this.yorum = '',
    this.ad = '',
    this.foto = '',
    this.zaman,
  });

  final String aliciUid;
  final int yildiz;
  final String yorum;
  final String ad;
  final String foto;
  final DateTime? zaman;

  factory NotDegerlendirmesi.belgeden(
    DocumentSnapshot<Map<String, dynamic>> b,
  ) {
    final d = b.data() ?? const <String, dynamic>{};
    final z = d['timestamp'];
    return NotDegerlendirmesi(
      aliciUid: b.id,
      yildiz: ((d['yildiz'] as num?)?.toInt() ?? 0).clamp(1, 5),
      yorum: (d['yorum'] as String?) ?? '',
      ad: (d['buyerAd'] as String?) ?? '',
      foto: (d['buyerPhotoUrl'] as String?) ?? '',
      zaman: z is Timestamp ? z.toDate() : null,
    );
  }
}

/// Notun tam içeriği: sahibine, ücretsiz notta herkese, satılıkta onaylanan
/// alıcıya açılır.
class NotIcerigi {
  const NotIcerigi({this.pdfUrl, this.resimler = const []});

  final String? pdfUrl;

  /// Fotoğraf notunun bütün sayfaları, sırasıyla.
  final List<String> resimler;

  bool get bos => (pdfUrl == null || pdfUrl!.isEmpty) && resimler.isEmpty;
}

// ─────────────────────────────────────────────────────────────────────────────
//  Arama: sunucudaki aramaAnahtarlari ile aynı kurallar (functions/notlar.js)
// ─────────────────────────────────────────────────────────────────────────────

abstract final class NotArama {
  /// Sunucu kelimelerin en fazla bu kadar harflik ön ekini saklar.
  static const enUzunOnEk = 15;
  static const enKisaOnEk = 2;

  /// Aranan metnin sade kelimeleri: "Fizik-1 FİNAL" → ["fizik", "1", "final"].
  static List<String> kelimeler(String metin) {
    final sade = Turkce.aramaAnahtari(metin);
    if (sade.isEmpty) return const [];
    return sade.split(' ').toSet().toList();
  }

  /// Sunucuya sorulacak tek kelime: en ayırt edici (en uzun) olanı.
  /// Arama yapılamayacak kadar kısaysa null.
  static String? sorguKelimesi(String metin) {
    final k = kelimeler(metin);
    if (k.isEmpty) return null;
    final enUzun = k.reduce((a, b) => b.length > a.length ? b : a);
    if (enUzun.length < enKisaOnEk && !RegExp(r'^\d$').hasMatch(enUzun)) {
      return null;
    }
    return _anahtar(enUzun);
  }

  /// Sunucudan gelen not, aranan bütün kelimeleri içeriyor mu?
  static bool eslesir(DersNotu not, String metin) {
    // Tek harf (rakam hariç) ön ek olarak saklanmaz; süzmede yok sayılır.
    final k = kelimeler(
      metin,
    ).where((w) => w.length >= enKisaOnEk || RegExp(r'^\d$').hasMatch(w));
    final anahtarlar = not.aramaAnahtarlari.toSet();
    return k.every((w) => anahtarlar.contains(_anahtar(w)));
  }

  static String _anahtar(String kelime) =>
      kelime.length > enUzunOnEk ? kelime.substring(0, enUzunOnEk) : kelime;
}
