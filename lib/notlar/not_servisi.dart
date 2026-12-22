import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:erzurum_kampus/core/dostca_hata.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ders_notu.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  NotServisi — ders notlarının bütün okuma/yazma işleri
//
//  Uygulama yalnızca niyetini yazar (beğendim, talep ettim, onayladım,
//  değerlendirdim). Sayaçları, puanları, alıcıya erişimi ve arama
//  anahtarlarını sunucu hesaplar (functions/index.js); kurallar istemcinin
//  bu alanlara dokunmasına izin vermez.
//
//  Yazma işlemleri `bool` döner: true sunucuya ulaştı, false bağlantı yok ve
//  sıraya alındı (bağlantı gelince kendiliğinden gider).
// ─────────────────────────────────────────────────────────────────────────────

/// Not eklendi / düzenlendi / kaldırıldı: açık listeler kendini yeniler.
abstract final class NotOlaylari {
  static final ValueNotifier<int> surum = ValueNotifier(0);
  static void bildir() => surum.value++;
}

/// Not sayfasındaki satıcı kartı.
class SaticiOzeti {
  const SaticiOzeti({
    required this.uid,
    this.ad = '',
    this.foto = '',
    this.puan = 0,
    this.puanSayisi = 0,
    this.uyariVar = false,
    this.silinmis = false,
  });

  final String uid;
  final String ad;
  final String foto;
  final double puan;
  final int puanSayisi;
  final bool uyariVar;
  final bool silinmis;
}

/// Not paylaşırken ve talep ederken kullanılan kendi bilgilerimiz.
class Profilim {
  const Profilim({
    this.ad = '',
    this.foto = '',
    this.bolum = '',
    this.universite = '',
  });
  final String ad;
  final String foto;
  final String bolum;
  final String universite;
}

class NotServisi {
  NotServisi({FirebaseFirestore? db, FirebaseAuth? auth})
    : _db = db ?? FirebaseFirestore.instance,
      _auth = auth ?? FirebaseAuth.instance;

  static NotServisi? _tek;
  static NotServisi get instance => _tek ??= NotServisi();

  /// Testler sahte veriyle çalışan servisi verir; `null` eskisine döner.
  @visibleForTesting
  static set testServisi(NotServisi? servis) => _tek = servis;

  final FirebaseFirestore _db;
  final FirebaseAuth _auth;

  static const _indirilenlerAnahtari = 'notlar.indirilenler';
  static const _sonBolumAnahtari = 'notlar.son_bolum';
  static const _mesajSiniri = 300;
  static const _yorumSiniri = 500;

  String? get uid => _auth.currentUser?.uid;
  FirebaseFirestore get db => _db;

  String _girisGerekli() {
    final u = uid;
    if (u == null) {
      throw FirebaseException(
        plugin: 'notlar',
        code: 'unauthenticated',
        message: 'Bu işlem için giriş yapmalısın.',
      );
    }
    return u;
  }

  CollectionReference<Map<String, dynamic>> get notlar =>
      _db.collection('notes');
  DocumentReference<Map<String, dynamic>> notRef(String id) => notlar.doc(id);

  // ── Not ────────────────────────────────────────────────────────────────────

  /// Not silinmişse null gelir. Bağlantı yokken önbellekte bulunamayan not
  /// "silinmiş" değildir: hata olarak bildirilir.
  Stream<DersNotu?> notuDinle(String id) => notRef(id).snapshots().map((b) {
    if (b.exists) return DersNotu.belgeden(b);
    if (b.metadata.isFromCache) throw TimeoutException('Not: çevrim dışı');
    return null;
  });

  Future<DersNotu?> notuGetir(String id) async {
    final b = await notRef(id).get();
    return b.exists ? DersNotu.belgeden(b) : null;
  }

  /// Kullanıcının notları. Kendi listesinde yayından kaldırdıkları da görünür.
  Stream<List<DersNotu>> kullanicininNotlari(
    String kullanici, {
    bool kaldirilanlarDahil = false,
    int limit = 60,
  }) {
    return notlar
        .where('userId', isEqualTo: kullanici)
        .orderBy('timestamp', descending: true)
        .limit(limit)
        .snapshots()
        .map(
          (s) => s.docs
              .map(DersNotu.belgeden)
              .where((n) => kaldirilanlarDahil || n.yayinda)
              .toList(),
        );
  }

  // ── Beğeni ─────────────────────────────────────────────────────────────────

  Stream<bool> begendimMi(String notId) {
    final u = uid;
    if (u == null) return Stream.value(false);
    return notRef(
      notId,
    ).collection('likes').doc(u).snapshots().map((b) => b.exists);
  }

  /// Sayaç sunucuda beğeni belgelerinden sayılır.
  Future<bool> begen(String notId, {required bool begeni}) {
    final ref = notRef(notId).collection('likes').doc(_girisGerekli());
    return DostcaHata.yaz(
      begeni ? ref.set({'ts': FieldValue.serverTimestamp()}) : ref.delete(),
    );
  }

  // ── Satın alma talebi (alıcı) ──────────────────────────────────────────────

  Stream<NotTalebi?> talebimiDinle(String notId) {
    final u = uid;
    if (u == null) return Stream.value(null);
    return notRef(notId)
        .collection('talepler')
        .doc(u)
        .snapshots()
        .map((b) => b.exists ? NotTalebi.belgeden(b) : null);
  }

  /// Talep satıcıya düşer; bildirimi ve sayacı sunucu halleder. Reddedilen
  /// talep yeniden açılabilir.
  Future<bool> talepEt(DersNotu not, {String mesaj = ''}) async {
    final u = _girisGerekli();
    if (not.sahibi(u)) {
      throw FirebaseException(
        plugin: 'notlar',
        code: 'failed-precondition',
        message: 'Kendi notuna talep açamazsın.',
      );
    }
    final ben = await profilim();
    return DostcaHata.yaz(
      notRef(not.id).collection('talepler').doc(u).set({
        'durum': TalepDurumu.bekliyor.kayit,
        'userAd': ben.ad.isEmpty ? 'Kampüs öğrencisi' : ben.ad,
        'userPhotoUrl': ben.foto,
        'mesaj': _kirp(mesaj, _mesajSiniri),
        'timestamp': FieldValue.serverTimestamp(),
      }),
    );
  }

  Future<bool> talebiGeriCek(String notId) => DostcaHata.yaz(
    notRef(notId).collection('talepler').doc(_girisGerekli()).delete(),
  );

  /// Alıcının bütün talepleri (bekleyen, onaylanan, reddedilen).
  Stream<List<TalepOzeti>> taleplerim({int limit = 100}) {
    final u = uid;
    if (u == null) return Stream.value(const []);
    return _db
        .collection('users')
        .doc(u)
        .collection('notTaleplerim')
        .orderBy('guncelleme', descending: true)
        .limit(limit)
        .snapshots()
        .map((s) => s.docs.map(TalepOzeti.belgeden).toList());
  }

  // ── Satın alma talebi (satıcı) ─────────────────────────────────────────────

  Stream<List<NotTalebi>> talepleriDinle(String notId) => notRef(notId)
      .collection('talepler')
      .orderBy('timestamp', descending: true)
      .limit(200)
      .snapshots()
      .map((s) => s.docs.map(NotTalebi.belgeden).toList());

  /// Onaylanınca erişimi sunucu verir (PDF / kilitli sayfalar alıcıya açılır).
  Future<bool> talebiYanitla(
    String notId,
    String aliciUid, {
    required bool onay,
  }) => DostcaHata.yaz(
    notRef(notId).collection('talepler').doc(aliciUid).update({
      'durum': (onay ? TalepDurumu.onaylandi : TalepDurumu.reddedildi).kayit,
      'yanitZamani': FieldValue.serverTimestamp(),
    }),
  );

  // ── İçerik ─────────────────────────────────────────────────────────────────

  /// Notun tam içeriği; erişim yoksa null.
  ///   • ücretsiz not → herkese,
  ///   • sahibine → gizli kopyadan,
  ///   • satılık → yalnızca onaylanan alıcıya (bağlantıları sunucu yazar).
  Future<NotIcerigi?> icerigiGetir(DersNotu not) async {
    if (not.ucretsiz) {
      return NotIcerigi(pdfUrl: not.dosyaUrl, resimler: not.resimler);
    }
    final u = uid;
    if (u == null) return null;

    Map<String, dynamic>? kaynak;
    String? pdf;
    if (not.sahibi(u)) {
      kaynak = (await notRef(
        not.id,
      ).collection('private').doc('dosya').get()).data();
      pdf = kaynak?['url'] as String?;
      if (pdf == null && !not.fotografli) {
        // Eski sürümün notları: bağlantı satıcının kendi listesinde.
        pdf =
            (await _db
                        .collection('users')
                        .doc(u)
                        .collection('notePdfs')
                        .doc(not.id)
                        .get())
                    .data()?['url']
                as String?;
      }
    } else {
      final b = await notRef(not.id).collection('onaylananlar').doc(u).get();
      if (!b.exists) return null;
      kaynak = b.data();
      pdf = kaynak?['pdfUrl'] as String?;
    }
    final kilitli =
        (kaynak?['resimler'] as List?)?.whereType<String>().toList() ??
        const [];
    return NotIcerigi(
      pdfUrl: pdf,
      resimler: not.fotografli ? [...not.resimler, ...kilitli] : const [],
    );
  }

  /// İndirme sayacı: aynı cihazda aynı not bir kez sayılır, sahibi sayılmaz.
  Future<void> indirildi(DersNotu not) async {
    if (not.sahibi(uid) || uid == null) return;
    try {
      final tercih = await SharedPreferences.getInstance();
      final liste = tercih.getStringList(_indirilenlerAnahtari) ?? <String>[];
      if (liste.contains(not.id)) return;
      await notRef(not.id).update({'indirmeSayisi': FieldValue.increment(1)});
      liste.add(not.id);
      if (liste.length > 400) liste.removeRange(0, liste.length - 400);
      await tercih.setStringList(_indirilenlerAnahtari, liste);
    } catch (e) {
      debugPrint('İndirme sayılamadı: $e');
    }
  }

  // ── Değerlendirme ──────────────────────────────────────────────────────────

  Stream<NotDegerlendirmesi?> degerlendirmemiDinle(String notId) {
    final u = uid;
    if (u == null) return Stream.value(null);
    return notRef(notId)
        .collection('degerlendirmeler')
        .doc(u)
        .snapshots()
        .map((b) => b.exists ? NotDegerlendirmesi.belgeden(b) : null);
  }

  Stream<List<NotDegerlendirmesi>> degerlendirmeleriDinle(
    String notId, {
    int limit = 20,
  }) => notRef(notId)
      .collection('degerlendirmeler')
      .orderBy('timestamp', descending: true)
      .limit(limit)
      .snapshots()
      .map((s) => s.docs.map(NotDegerlendirmesi.belgeden).toList());

  /// Yalnızca erişimi onaylanmış alıcı, bir kez. Ortalamaları sunucu hesaplar.
  Future<bool> degerlendir(
    DersNotu not, {
    required int yildiz,
    String yorum = '',
  }) async {
    final u = _girisGerekli();
    final ben = await profilim();
    return DostcaHata.yaz(
      notRef(not.id).collection('degerlendirmeler').doc(u).set({
        'yildiz': yildiz.clamp(1, 5),
        'yorum': _kirp(yorum, _yorumSiniri),
        'buyerAd': ben.ad.isEmpty ? 'Kampüs öğrencisi' : ben.ad,
        'buyerPhotoUrl': ben.foto,
        'saticiUid': not.userId,
        'timestamp': FieldValue.serverTimestamp(),
      }),
    );
  }

  // ── Sorun ve şikâyet ───────────────────────────────────────────────────────

  /// Satın alınan notla ilgili sorun (ödeme yapıldı ama erişim yok, içerik
  /// farklı çıktı…). Her alıcı her not için bir kez. false: zaten bildirilmiş.
  Future<bool> sorunBildir(
    DersNotu not, {
    required String sebep,
    String aciklama = '',
  }) {
    final u = _girisGerekli();
    return _birKezYaz(_db.collection('uyusmazliklar').doc('${not.id}_$u'), {
      'buyerUid': u,
      'sellerUid': not.userId,
      'noteId': not.id,
      'notBaslik': not.baslik,
      'sebep': sebep,
      'aciklama': _kirp(aciklama, _yorumSiniri),
      'durum': 'acik',
      'timestamp': FieldValue.serverTimestamp(),
    });
  }

  /// Uygunsuz içerik şikâyeti; yöneticinin listesine (Reports) düşer.
  /// false: bu kişi bu notu zaten şikâyet etmiş.
  Future<bool> sikayetEt(
    DersNotu not, {
    required String sebep,
    String aciklama = '',
  }) {
    final u = _girisGerekli();
    return _birKezYaz(_db.collection('Reports').doc('not_${not.id}_$u'), {
      'reporterUserId': u,
      'reportedUserId': not.userId,
      'reportedNoteId': not.id,
      'notBaslik': not.baslik,
      'targetType': 'Not',
      'reason': sebep,
      'detail': _kirp(aciklama, _yorumSiniri),
      'status': 'Bekliyor',
      'timestamp': FieldValue.serverTimestamp(),
    });
  }

  /// Belgeyi yalnızca ilk kez yazar. Kurallar güncellemeye izin vermediği
  /// için ikinci deneme reddedilir; o zaman belgenin bizde olup olmadığına
  /// bakarak "zaten var" ile gerçek reddi ayırırız.
  Future<bool> _birKezYaz(
    DocumentReference<Map<String, dynamic>> ref,
    Map<String, dynamic> veri,
  ) async {
    try {
      final once = await ref.get();
      if (once.exists) return false;
    } on FirebaseException catch (e) {
      // Belge yoksa kural "resource" okuyamaz ve reddeder: yazmaya geç.
      if (e.code != 'permission-denied') rethrow;
    }
    await DostcaHata.yaz(ref.set(veri));
    return true;
  }

  // ── Sahibin işlemleri ──────────────────────────────────────────────────────

  Future<bool> guncelle(String notId, Map<String, dynamic> alanlar) async {
    final ulasti = await DostcaHata.yaz(notRef(notId).update(alanlar));
    NotOlaylari.bildir();
    return ulasti;
  }

  /// Yayından kaldırılan not listelerde ve aramada görünmez, yeni talep
  /// alamaz; önceden alanlar erişimini korur.
  Future<bool> yayinDurumu(String notId, {required bool yayinda}) => guncelle(
    notId,
    {'durum': yayinda ? NotDurumu.yayinda : NotDurumu.kaldirildi},
  );

  /// Kalıcı silme: dosyaları ve alt kayıtları sunucu temizler. Alıcısı olan
  /// not silinemez (kurallar da izin vermez); yayından kaldırılır.
  Future<bool> sil(DersNotu not) async {
    if (not.satisSayisi > 0) {
      throw FirebaseException(
        plugin: 'notlar',
        code: 'failed-precondition',
        message:
            'Bu notu alan öğrenciler var; silmek yerine yayından kaldırabilirsin.',
      );
    }
    final ulasti = await DostcaHata.yaz(notRef(not.id).delete());
    NotOlaylari.bildir();
    return ulasti;
  }

  // ── Kişiler ────────────────────────────────────────────────────────────────

  Stream<SaticiOzeti> saticiyiDinle(String saticiUid) =>
      _db.collection('users').doc(saticiUid).snapshots().map((b) {
        final d = b.data();
        if (d == null) {
          return SaticiOzeti(uid: saticiUid, silinmis: !b.metadata.isFromCache);
        }
        return SaticiOzeti(
          uid: saticiUid,
          ad: _adSoyad(d),
          foto: _dolu(d['profilResmiUrl']) ?? _dolu(d['photoUrl']) ?? '',
          puan: (d['degerlendirmeOrt'] as num?)?.toDouble() ?? 0,
          puanSayisi: (d['degerlendirmeSayisi'] as num?)?.toInt() ?? 0,
          uyariVar: d['uyariVar'] == true,
        );
      });

  Profilim? _profilim;
  String? _profilimUid;

  Future<Profilim> profilim({bool tazele = false}) async {
    final u = _girisGerekli();
    if (!tazele && _profilim != null && _profilimUid == u) return _profilim!;
    final d =
        (await _db.collection('users').doc(u).get()).data() ??
        const <String, dynamic>{};
    final bolum = _dolu(d['bolum']) ?? await _sonBolum(u);
    _profilimUid = u;
    return _profilim = Profilim(
      ad: _adSoyad(d),
      foto: _dolu(d['profilResmiUrl']) ?? _dolu(d['photoUrl']) ?? '',
      bolum: bolum,
      universite: _dolu(d['universite']) ?? '',
    );
  }

  /// Profilde bölüm yazmıyorsa, not paylaşırken ya da isterken son yazılan
  /// bölüm bir sonraki formda hazır gelir.
  Future<void> bolumuHatirla(String bolum) async {
    final b = bolum.trim();
    final u = uid;
    if (b.isEmpty || u == null) return;
    try {
      final tercih = await SharedPreferences.getInstance();
      if (tercih.getString('$_sonBolumAnahtari.$u') == b) return;
      await tercih.setString('$_sonBolumAnahtari.$u', b);
      _profilim = null;
    } catch (e) {
      debugPrint('Bölüm hatırlanamadı: $e');
    }
  }

  Future<String> _sonBolum(String u) async {
    try {
      final tercih = await SharedPreferences.getInstance();
      return tercih.getString('$_sonBolumAnahtari.$u') ?? '';
    } catch (_) {
      return '';
    }
  }

  /// Kullanıcı adını ya da fotoğrafını değiştirdi: sonraki not ve talep yeni
  /// bilgilerle gitsin.
  void kisiDegisti(String uid) {
    if (_profilimUid == uid) _profilim = null;
  }

  static String _adSoyad(Map<String, dynamic> d) {
    final ad = '${_dolu(d['ad']) ?? ''} ${_dolu(d['soyad']) ?? ''}'.trim();
    return ad.isNotEmpty ? ad : (_dolu(d['tamAd']) ?? '');
  }

  static String? _dolu(Object? v) =>
      v is String && v.trim().isNotEmpty ? v.trim() : null;

  static String _kirp(String s, int sinir) {
    final t = s.trim();
    final harfler = t.characters;
    return harfler.length <= sinir ? t : harfler.take(sinir).toString();
  }
}
