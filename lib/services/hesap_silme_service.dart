import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:erzurum_kampus/core/yonetici.dart';
import 'package:erzurum_kampus/screens/PostCacheService.dart';
import 'package:erzurum_kampus/services/iletisim_bilgisi.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

// ═══════════════════════════════════════════════════════════════════════════
//  HESAP SİLME — 30 günlük kapalı arşiv
// ═══════════════════════════════════════════════════════════════════════════
//
//  Silinen hesabın verisi hemen yok edilmez:
//
//   1. Profil, ilanlar, notlar, not talepleri ve kişisel listeler
//      `silinenHesaplar/{uid}` arşivine kopyalanır. Arşivi kullanıcı dahil
//      kimse okuyamaz; yalnızca yönetici (kurallarla).
//   2. Asılları uygulamadan kaldırılır: ilanlar akıştan, profil aramadan çıkar.
//      Fotoğraf, video ve not dosyaları Storage'da kalır.
//   3. Giriş hesabı (Firebase Auth) silinir.
//   4. [saklamaSuresi] dolunca yönetici oturumundaki [SilinenHesapTemizleyici]
//      arşivi ve dosyaları kalıcı olarak siler. Şikâyet incelemesi sürüyorsa
//      yönetici arşiv belgesine `bekletme: true` yazar; o kayıt silinmez.
//
//  Neden: dolandırıcılık ya da taciz şikâyeti olan biri hesabını silerek
//  izini yok edemesin. Konuşmalar (chats) hiç silinmez; karşı tarafın da
//  verisidir.
//
//  Güvenlik ağları:
//   • Okumalar yalnızca sunucudan yapılır; çevrim dışıyken önbellekteki
//     eksik listeyle arşiv alınıp silme yapılmaz.
//   • Arşiv "beklemede" durumuna ancak asıllar silindikten sonra geçer.
//     Yarıda kalan silmede kayıt "hazirlaniyor" kalır ve temizlikte
//     dosyalara dokunulmaz (hesap hâlâ kullanımda olabilir).
//   • Her yazımda `talepTarihi` sunucu saatine çekilir; kurallar bunu zorunlu
//     tutar. Böylece saklama süresi istemciden kısaltılamaz.

/// Hesap silmenin aşamaları; ekranda kullanıcıya gösterilir.
enum HesapSilmeAdimi {
  toplaniyor('Bilgilerin hazırlanıyor…'),
  arsivleniyor('Kayıtların güvenceye alınıyor…'),
  kaldiriliyor('İlanların ve profilin kaldırılıyor…'),
  kapatiliyor('Hesabın kapatılıyor…');

  const HesapSilmeAdimi(this.metin);
  final String metin;
}

enum HesapSilmeSonucu {
  /// Veriler arşivlendi, uygulamadan kaldırıldı ve giriş hesabı silindi.
  silindi,

  /// Veriler arşivlenip kaldırıldı ama giriş hesabı silinemedi; oturum
  /// kapatıldı ve arşive `authSilinemedi` notu düşüldü.
  oturumKapatildi,
}

/// Kullanıcıya gösterilecek dille hazırlanmış hata.
class HesapSilmeHatasi implements Exception {
  const HesapSilmeHatasi(this.baslik, this.mesaj);

  final String baslik;
  final String mesaj;

  @override
  String toString() => 'HesapSilmeHatasi($baslik)';
}

class HesapSilmeService {
  /// Testler sahte Firestore/Storage/Auth verebilir; uygulama [instance] kullanır.
  HesapSilmeService({
    FirebaseFirestore? db,
    FirebaseStorage? storage,
    FirebaseAuth? auth,
  })  : _dbOzel = db,
        _storageOzel = storage,
        _authOzel = auth;

  static final HesapSilmeService instance = HesapSilmeService();

  final FirebaseFirestore? _dbOzel;
  final FirebaseStorage? _storageOzel;
  final FirebaseAuth? _authOzel;

  static const saklamaSuresi = Duration(days: 30);
  static const arsivKoleksiyonu = 'silinenHesaplar';
  static const kayitKoleksiyonu = 'kayitlar';

  /// `users/{uid}` altındaki kişisel kayıtlar → arşivdeki tür adı.
  static const _altKoleksiyonlar = {
    IletisimBilgisi.koleksiyon: 'iletisim',
    'favorites': 'favori',
    'blockedUsers': 'engel',
    'inbox': 'gelenKutusu',
    'notePdfs': 'notPdf',
    'erisimNotlari': 'erisimNotu',
    'notTaleplerim': 'notTalebim',
  };

  /// Arşive alınmayan profil alanları: inceleme için gereksiz, risk taşır.
  static const _atilanProfilAlanlari = {'pushToken', 'isOnline', 'lastSeen'};

  static const _topluSinir = 400; // Firestore toplu yazım sınırı 500
  static const _okumaSuresi = Duration(seconds: 20);
  static const _yazmaSuresi = Duration(seconds: 45);
  static const _sunucudan = GetOptions(source: Source.server);

  FirebaseFirestore get _db => _dbOzel ?? FirebaseFirestore.instance;
  FirebaseStorage get _storage => _storageOzel ?? FirebaseStorage.instance;
  FirebaseAuth get _auth => _authOzel ?? FirebaseAuth.instance;

  DocumentReference<Map<String, dynamic>> _arsiv(String uid) =>
      _db.collection(arsivKoleksiyonu).doc(uid);

  // ══════════════════════════════════════════════════════════════════════════
  //  KULLANICI: HESABI SİL
  // ══════════════════════════════════════════════════════════════════════════

  /// Hesabı arşivleyip siler. Kimlik yeniden doğrulanmış olmalı.
  /// Hata durumunda [HesapSilmeHatasi] fırlatır.
  Future<HesapSilmeSonucu> sil(
    User user, {
    ValueChanged<HesapSilmeAdimi>? adim,
  }) async {
    final uid = user.uid;
    final arsiv = _arsiv(uid);

    try {
      adim?.call(HesapSilmeAdimi.toplaniyor);
      final (profil, kayitlar) = await _topla(uid);

      // ── 1. Arşiv ──────────────────────────────────────────────────────────
      adim?.call(HesapSilmeAdimi.arsivleniyor);
      final sayilar = <String, int>{};
      for (final k in kayitlar) {
        sayilar.update(k.tur, (n) => n + 1, ifAbsent: () => 1);
      }
      final ad = '${profil?['ad'] ?? ''} ${profil?['soyad'] ?? ''}'.trim();

      await _bekle(arsiv.set({
        'uid': uid,
        'adSoyad': ad,
        'email': user.email ??
            [
              for (final k in kayitlar)
                if (k.tur == 'iletisim') ?k.veri['email'],
              ?profil?['email'],
            ].firstOrNull,
        'saglayicilar': [for (final p in user.providerData) p.providerId],
        'profil': ?profil,
        'medya': _urller(profil ?? const {}, const ['profilResmiUrl']),
        'sayilar': sayilar,
        'saklamaGunu': saklamaSuresi.inDays,
        'kaliciSilmeTarihi':
            Timestamp.fromDate(DateTime.now().add(saklamaSuresi)),
        'talepTarihi': FieldValue.serverTimestamp(),
        'durum': 'hazirlaniyor',
      }, SetOptions(merge: true)));

      final kayitYeri = arsiv.collection(kayitKoleksiyonu);
      await _topluYaz([
        for (final k in kayitlar)
          (b) => b.set(kayitYeri.doc(k.arsivId), {
                'yol': k.kaynak.path,
                'tur': k.tur,
                'veri': k.veri,
                'medya': k.medya,
                'arsivTarihi': FieldValue.serverTimestamp(),
              }),
      ]);

      // ── 2. Asılları kaldır ────────────────────────────────────────────────
      adim?.call(HesapSilmeAdimi.kaldiriliyor);
      final zorunlu = kayitlar.where((k) => k.zorunlu).toList();
      await _topluYaz([for (final k in zorunlu) (b) => b.delete(k.kaynak)]);
      for (final k in zorunlu) {
        if (k.tur == 'ilan') PostCacheService.instance.ilanDegisti(k.kaynak.id);
      }
      await _enIyiCabaylaSil(kayitlar.where((k) => !k.zorunlu));
      await _bekle(_db.collection('users').doc(uid).delete());

      // Asıllar gitti: artık süre dolunca dosyalar da silinebilir.
      await _bekle(arsiv.set({
        'durum': 'beklemede',
        'talepTarihi': FieldValue.serverTimestamp(),
        'kaliciSilmeTarihi':
            Timestamp.fromDate(DateTime.now().add(saklamaSuresi)),
      }, SetOptions(merge: true)));
    } catch (e) {
      debugPrint('Hesap silme durdu: $e');
      throw _dostca(e);
    }

    // ── 3. Giriş hesabı ───────────────────────────────────────────────────
    adim?.call(HesapSilmeAdimi.kapatiliyor);
    try {
      await user.delete();
      return HesapSilmeSonucu.silindi;
    } catch (e) {
      // Veriler zaten kaldırıldı; oturumu kapatıp yöneticiye not bırak.
      final kod = e is FirebaseAuthException ? e.code : 'bilinmeyen';
      debugPrint('Giriş hesabı silinemedi: $e');
      try {
        await _bekle(arsiv.set({
          'authSilinemedi': true,
          'authHatasi': kod,
          'talepTarihi': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true)));
      } catch (_) {}
      await _auth.signOut();
      return HesapSilmeSonucu.oturumKapatildi;
    }
  }

  /// Arşivlenecek her şeyi sunucudan okur.
  Future<(Map<String, dynamic>?, List<_Kayit>)> _topla(String uid) async {
    final kullanici = _db.collection('users').doc(uid);
    final ana = await Future.wait<Object>([
      kullanici.get(_sunucudan),
      _db.collection('Posts').where('userId', isEqualTo: uid).get(_sunucudan),
      _db.collection('notes').where('userId', isEqualTo: uid).get(_sunucudan),
      _db
          .collection('noteRequests')
          .where('userId', isEqualTo: uid)
          .get(_sunucudan),
    ]).timeout(_okumaSuresi);

    final profilBelgesi = ana[0] as DocumentSnapshot<Map<String, dynamic>>;
    final ilanlar = (ana[1] as QuerySnapshot<Map<String, dynamic>>).docs;
    final notlar = (ana[2] as QuerySnapshot<Map<String, dynamic>>).docs;
    final talepler = (ana[3] as QuerySnapshot<Map<String, dynamic>>).docs;

    // Kişisel listeler ve satış notlarının gizli PDF bağlantıları; kurallar
    // okumaya izin vermezse atlanır, silmenin önünü kesmez.
    final ek = await Future.wait([
      for (final ad in _altKoleksiyonlar.keys)
        _belkiOku(kullanici.collection(ad).get(_sunucudan)),
      for (final not in notlar)
        if (not.data()['paylasimTuru'] == 'satis')
          _belkiOku(
              not.reference.collection('private').doc('dosya').get(_sunucudan)),
    ]);

    final kayitlar = <_Kayit>[
      for (final d in ilanlar)
        _Kayit(d.reference, 'ilan', d.data(),
            // kucukResimler: sunucunun akış için ürettiği hafif sürümler.
            medya: _urller(d.data(),
                const ['resimler', 'videolar', 'video_resim', 'kucukResimler']),
            zorunlu: true),
      for (final d in notlar)
        _Kayit(d.reference, 'not', d.data(),
            medya: _urller(
                d.data(), const [
              'dosyaUrl',
              'kapakResmiUrl',
              'previewResimler',
              'resimler',
            ]),
            zorunlu: true),
      for (final d in talepler)
        _Kayit(d.reference, 'notTalebi', d.data(), zorunlu: true),
      for (final belgeler in ek)
        for (final (ref, veri) in belgeler)
          // Satılık notun PDF'i ve kilitli fotoğrafları (private/dosya).
          _Kayit(ref, _turu(ref), veri,
              medya: _urller(veri, const ['url', 'pdfUrl', 'resimler']),
              // E-posta ve telefon silinmiş hesabın altında kalmasın.
              zorunlu: ref.parent.id == IletisimBilgisi.koleksiyon),
    ];

    Map<String, dynamic>? profil;
    if (profilBelgesi.data() case final veri?) {
      profil = {
        for (final alan in veri.entries)
          if (!_atilanProfilAlanlari.contains(alan.key)) alan.key: alan.value,
      };
    }
    return (profil, kayitlar);
  }

  static String _turu(DocumentReference ref) {
    final ust = ref.parent.id;
    return ust == 'private' ? 'notDosyasi' : _altKoleksiyonlar[ust] ?? ust;
  }

  Future<List<(DocumentReference<Map<String, dynamic>>, Map<String, dynamic>)>>
      _belkiOku(Future<Object> okuma) async {
    try {
      return switch (await okuma.timeout(_okumaSuresi)) {
        final QuerySnapshot<Map<String, dynamic>> s => [
            for (final d in s.docs) (d.reference, d.data()),
          ],
        final DocumentSnapshot<Map<String, dynamic>> d => [
            if (d.data() case final veri?) (d.reference, veri),
          ],
        _ => const [],
      };
    } on FirebaseException catch (e) {
      if (e.code != 'permission-denied') rethrow;
      debugPrint('Arşiv: okunamayan liste atlandı (${e.message})');
      return const [];
    }
  }

  /// Kurallar izin vermezse kalan küçük kayıtlar silmeyi durdurmaz.
  Future<void> _enIyiCabaylaSil(Iterable<_Kayit> kayitlar) async {
    final liste = kayitlar.toList();
    for (var i = 0; i < liste.length; i += 20) {
      await Future.wait([
        for (final k in liste.skip(i).take(20))
          () async {
            try {
              await k.kaynak.delete().timeout(_yazmaSuresi);
            } catch (e) {
              debugPrint('Silinemedi (${k.kaynak.path}): $e');
            }
          }(),
      ]);
    }
  }

  static HesapSilmeHatasi _dostca(Object e) => switch (e) {
        HesapSilmeHatasi h => h,
        TimeoutException _ => const HesapSilmeHatasi(
            'Bağlantın yavaş',
            'Hesabını silerken bağlantı koptu. İnternetin iyi çektiği bir yerde tekrar dener misin?',
          ),
        FirebaseException(code: 'unavailable') => const HesapSilmeHatasi(
            'İnternet bağlantısı yok',
            'Hesabını silebilmemiz için çevrim içi olman gerekiyor.',
          ),
        FirebaseException(code: 'permission-denied') => const HesapSilmeHatasi(
            'Hesabın şu an silinemiyor',
            'Bir izin sorunu çıktı. Destek ekibimize yazarsan hemen yardımcı oluruz.',
          ),
        _ => const HesapSilmeHatasi(
            'Hesabın silinemedi',
            'Bağlantını kontrol edip tekrar dener misin? Sorun sürerse destek ekibimize yazabilirsin.',
          ),
      };

  // ══════════════════════════════════════════════════════════════════════════
  //  YÖNETİCİ: SÜRESİ DOLAN ARŞİVLERİ TEMİZLE
  // ══════════════════════════════════════════════════════════════════════════

  /// Saklama süresi dolan arşivleri dosyalarıyla birlikte kalıcı olarak siler.
  /// Yalnızca yönetici oturumunda çalışır. Döner: temizlenen hesap sayısı.
  Future<int> suresiDolanlariTemizle({int enFazla = 15}) async {
    final sinir = Timestamp.fromDate(DateTime.now().subtract(saklamaSuresi));
    const sayfaBoyu = 25;
    var temizlenen = 0;
    DocumentSnapshot<Map<String, dynamic>>? son;

    for (var sayfa = 0; sayfa < 6 && temizlenen < enFazla; sayfa++) {
      var sorgu = _db
          .collection(arsivKoleksiyonu)
          .where('talepTarihi', isLessThanOrEqualTo: sinir)
          .orderBy('talepTarihi')
          .limit(sayfaBoyu);
      if (son != null) sorgu = sorgu.startAfterDocument(son);

      final snap = await sorgu.get(_sunucudan).timeout(_okumaSuresi);
      if (snap.docs.isEmpty) break;
      son = snap.docs.last;

      for (final d in snap.docs) {
        if (temizlenen >= enFazla) break;
        final veri = d.data();
        if (veri['bekletme'] == true) continue; // inceleme sürüyor
        // Yarıda kalmış silme: hesap hâlâ kullanımda olabilir, dosyalara
        // dokunulmaz; yalnızca eskimiş arşiv kopyası kaldırılır.
        final dosyalarDahil = veri['durum'] == 'beklemede';
        if (await _arsiviYokEt(d.reference, veri, dosyalarDahil: dosyalarDahil)) {
          temizlenen++;
        }
      }
      if (snap.docs.length < sayfaBoyu) break;
    }
    return temizlenen;
  }

  /// Bir arşivi siler. Dosya silinemezse (izin, bağlantı) kayıt bir sonraki
  /// temizliğe bırakılır ve `false` döner; bağlantılar kaybolmasın.
  Future<bool> _arsiviYokEt(
    DocumentReference<Map<String, dynamic>> arsiv,
    Map<String, dynamic> veri, {
    required bool dosyalarDahil,
  }) async {
    const parca = 150;
    final uid = arsiv.id;
    final kayitlar = arsiv.collection(kayitKoleksiyonu);
    while (true) {
      final snap = await kayitlar.limit(parca).get(_sunucudan).timeout(_okumaSuresi);
      if (snap.docs.isEmpty) break;
      if (dosyalarDahil) {
        final yollar = {
          for (final d in snap.docs)
            for (final url in _liste(d.data()['medya'])) ?_hesabinYolu(uid, url),
        };
        if (!await _dosyalariSil(yollar)) return false;
      }
      await _topluYaz([for (final d in snap.docs) (b) => b.delete(d.reference)]);
      if (snap.docs.length < parca) break;
    }

    // Giriş hesabı silinemediyse kişi yeniden girip aynı adrese yeni profil
    // fotoğrafı yüklemiş olabilir; profil fotoğrafına dokunulmaz.
    if (dosyalarDahil && veri['authSilinemedi'] != true) {
      final profilDosyalari = {
        for (final url in _liste(veri['medya'])) ?_hesabinYolu(uid, url),
        'profil_images/${uid}_.jpg',
      };
      if (!await _dosyalariSil(profilDosyalari)) return false;
    }

    await _bekle(arsiv.delete());
    return true;
  }

  /// Bağlantı bu hesabın kendi klasörlerinden birini gösteriyorsa yolu.
  /// Arşive başkasının dosya bağlantısını yazan biri onu sildiremez.
  static String? _hesabinYolu(String uid, String url) {
    final yol = depolamaYolu(url);
    if (yol != null && hesabinDosyasi(uid, yol)) return yol;
    debugPrint('Arşiv: hesaba ait olmayan bağlantı atlandı ($uid)');
    return null;
  }

  /// Firebase Storage indirme bağlantısındaki dosya yolu
  /// (`…/o/post_images%2Fabc%2F1.jpg?…` → `post_images/abc/1.jpg`).
  @visibleForTesting
  static String? depolamaYolu(String url) {
    final parcalar = Uri.tryParse(url)?.pathSegments ?? const <String>[];
    final o = parcalar.indexOf('o');
    if (o < 0 || o == parcalar.length - 1) return null;
    final yol = parcalar.sublist(o + 1).join('/');
    return yol.isEmpty || yol.contains('..') ? null : yol;
  }

  /// Hesabın yükleme klasörleri: ilan medyası `{uid}_{uuid}/`, notlar
  /// `notes/{uid}/`, profil fotoğrafı `profil_images/{uid}_.jpg`.
  @visibleForTesting
  static bool hesabinDosyasi(String uid, String yol) {
    if (uid.isEmpty) return false;
    return yol.startsWith('post_images/${uid}_') ||
        yol.startsWith('post_videos/${uid}_') ||
        yol.startsWith('post_thumbnails/${uid}_') ||
        yol.startsWith('notes/$uid/') ||
        yol == 'profil_images/${uid}_.jpg';
  }

  Future<bool> _dosyalariSil(Set<String> yollar) async {
    final liste = yollar.toList();
    var tamam = true;
    for (var i = 0; i < liste.length && tamam; i += 8) {
      await Future.wait([
        for (final yol in liste.skip(i).take(8))
          () async {
            try {
              await _storage.ref(yol).delete().timeout(_okumaSuresi);
            } on FirebaseException catch (e) {
              if (e.code == 'object-not-found') return;
              debugPrint('Arşiv dosyası silinemedi ($yol): ${e.code}');
              tamam = false;
            } catch (e) {
              debugPrint('Arşiv dosyası silinemedi ($yol): $e');
              tamam = false;
            }
          }(),
      ]);
    }
    return tamam;
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  YARDIMCILAR
  // ══════════════════════════════════════════════════════════════════════════

  Future<void> _bekle(Future<void> yazim) => yazim.timeout(_yazmaSuresi);

  /// İşlemleri 500 sınırına takılmadan sırayla toplu yazar.
  Future<void> _topluYaz(List<void Function(WriteBatch)> islemler) async {
    for (var i = 0; i < islemler.length; i += _topluSinir) {
      final batch = _db.batch();
      for (final islem in islemler.skip(i).take(_topluSinir)) {
        islem(batch);
      }
      await _bekle(batch.commit());
    }
  }

  static List<String> _liste(Object? deger) => [
        if (deger is List)
          for (final x in deger)
            if (x is String && x.startsWith('http')) x,
      ];

  /// Belgenin verilen alanlarındaki dosya bağlantıları (tekil ya da liste).
  static List<String> _urller(Map<String, dynamic> veri, List<String> alanlar) => {
        for (final alan in alanlar)
          ...switch (veri[alan]) {
            final String url when url.startsWith('http') => [url],
            final List<dynamic> liste => _liste(liste),
            final Map<dynamic, dynamic> harita => _liste(harita.values.toList()),
            _ => const <String>[],
          },
      }.toList();
}

/// Arşive alınacak tek bir belge.
class _Kayit {
  _Kayit(
    this.kaynak,
    this.tur,
    this.veri, {
    this.medya = const [],
    this.zorunlu = false,
  });

  final DocumentReference<Map<String, dynamic>> kaynak;
  final String tur;
  final Map<String, dynamic> veri;

  /// Süre dolunca Storage'dan silinecek dosya bağlantıları.
  final List<String> medya;

  /// Silinemezse hesap silme durur (ilan, not, not talebi): silinmiş bir
  /// hesabın ilanı akışta kalmasın.
  final bool zorunlu;

  /// Kaynak yolundan türetilir: aynı belge yeniden denemede üzerine yazılır.
  String get arsivId => kaynak.path.replaceAll('/', '|');
}

// ═══════════════════════════════════════════════════════════════════════════
//  YÖNETİCİ OTURUMUNDA OTOMATİK TEMİZLİK
// ═══════════════════════════════════════════════════════════════════════════

/// Yönetici giriş yaptığında arka planda, günde en fazla bir kez çalışır.
/// Ücretsiz plandan çıkmadan (Cloud Functions gerekmeden) 30 gün kuralını
/// uygular. Yönetici uzun süre girmezse kayıtlar ilk girişte temizlenir.
abstract final class SilinenHesapTemizleyici {
  static const _anahtar = 'silinenHesaplar.sonTemizlik';
  static const _aralik = Duration(hours: 20);
  static bool _calisiyor = false;

  /// Döner: kalıcı olarak temizlenen hesap sayısı (çalışmadıysa 0).
  static Future<int> gerekirseCalistir(String? uid) async {
    if (!Yonetici.mi(uid) || _calisiyor) return 0;
    _calisiyor = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final son = DateTime.fromMillisecondsSinceEpoch(prefs.getInt(_anahtar) ?? 0);
      if (DateTime.now().difference(son) < _aralik) return 0;

      final adet = await HesapSilmeService.instance.suresiDolanlariTemizle();
      await prefs.setInt(_anahtar, DateTime.now().millisecondsSinceEpoch);
      if (adet > 0) debugPrint('Süresi dolan $adet hesap arşivi temizlendi.');
      return adet;
    } catch (e) {
      debugPrint('Arşiv temizliği yapılamadı: $e');
      return 0;
    } finally {
      _calisiyor = false;
    }
  }
}
