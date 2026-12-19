import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:erzurum_kampus/screens/Post.dart';
import 'package:erzurum_kampus/services/ilan_olaylari.dart';
import 'package:flutter/foundation.dart';

typedef _Belge = DocumentSnapshot<Map<String, dynamic>>;

/// Bir sekmenin (İkinci El / Kayıp Eşya / Bağış) ilan akışı.
///
///  • İlk sayfa canlı dinlenir: yeni ilan, düzenleme ve silme anında gelir.
///  • Eski sayfalar kaydırdıkça bir kez okunur (sayfa başına [sayfaBoyu] okuma).
///    Eskiden akış yalnızca en yeni 20 ilanı gösteriyordu.
///  • Kullanıcı aşağıdayken gelen yeni ilanlar listeyi zıplatmaz; bekletilir
///    ve "N yeni ilan" düğmesiyle ya da başa dönünce eklenir.
///  • Tamamlanan (satılan, teslim edilen…) ilanlar akışta görünmez. Ekrandayken
///    durumu değişen ilan ise yerinde, rozetiyle kalır: kaybolup şaşırtmaz.
///  • Sayfalanmış kısım canlı dinlenmediği için silme/düzenleme/durum
///    değişikliği [IlanOlaylari] ile alınır.
class IlanAkisi extends ChangeNotifier {
  IlanAkisi({
    required this.paylasimTuru,
    this.kullaniciUid,
    this.sayfaBoyu = 20,
    FirebaseFirestore? db,
  }) : _db = db ?? FirebaseFirestore.instance {
    _olayAboneligi = IlanOlaylari.akis.listen(_olay);
  }

  final String paylasimTuru;

  /// Oturumdaki kullanıcı: kendi yeni ilanı bekletilmeden hemen görünür.
  final String? kullaniciUid;
  final int sayfaBoyu;
  final FirebaseFirestore _db;

  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _canliAbonelik;
  StreamSubscription<IlanOlayi>? _olayAboneligi;
  Completer<void>? _yenilemeBitti;

  /// Canlı penceredeki belgeler, Firestore sırasıyla (yeniden eskiye).
  List<_Belge> _bas = const [];

  /// Pencerenin altında kalan belgeler, sırasıyla.
  Map<String, _Belge> _eskiler = {};

  final Map<String, Post> _ilanlar = {};
  final Set<String> _bekleyenYeniler = {};
  final Set<String> _yerindeKalanlar = {};
  final Set<String> _silinenler = {};

  List<Post> _liste = const [];
  bool _basladi = false;
  bool _kapandi = false;
  bool _ilkYukleme = true;
  bool _yenileniyor = false;
  bool _sayfaYukleniyor = false;
  bool _dahaVar = true;
  bool _ustte = true;
  bool _onbellektenGeldi = false;
  Object? _hata;
  Object? _sayfaHatasi;

  // ── Okunanlar ────────────────────────────────────────────────────────────

  /// Gösterilecek ilanlar (sıralı, tamamlananlar ve bekleyen yeniler hariç).
  List<Post> get ilanlar => _liste;
  bool get ilkYukleme => _ilkYukleme;
  bool get sayfaYukleniyor => _sayfaYukleniyor;
  bool get dahaVar => _dahaVar;
  int get yeniIlanSayisi => _bekleyenYeniler.length;

  /// İlk sayfa okunamadı (bağlantı, izin, dizin…).
  Object? get hata => _hata;

  /// Sonraki sayfa okunamadı; [dahaFazlaYukle] yeniden dener.
  Object? get sayfaHatasi => _sayfaHatasi;

  /// Sonraki sayfa çevrim dışı olduğu için okunamadı.
  bool get cevrimDisi => _sayfaHatasi is _CevrimDisi;

  /// Liste başta mı? Ekran kaydırdıkça bildirir. Başa dönülünce bekleyen
  /// yeni ilanlar eklenir.
  set ustte(bool deger) {
    if (deger == _ustte) return;
    _ustte = deger;
    if (deger && _bekleyenYeniler.isNotEmpty) yenileriGoster();
  }

  // ── Komutlar ─────────────────────────────────────────────────────────────

  void baslat() {
    if (_basladi || _kapandi) return;
    _basladi = true;
    _dinle();
  }

  /// Aşağı çekip yenileme. Eski içerik ilk sayfa gelene kadar ekranda kalır.
  Future<void> yenile() async {
    if (_kapandi) return;
    _yenileniyor = true;
    final bitti = _yenilemeBitti = Completer<void>();
    _dinle();
    await bitti.future.timeout(const Duration(seconds: 12), onTimeout: () {});
  }

  void yenileriGoster() {
    if (_bekleyenYeniler.isEmpty) return;
    _bekleyenYeniler.clear();
    _guncelle();
  }

  /// Bir sonraki sayfayı okur. Zaten okunuyorsa ya da sona gelindiyse bir
  /// şey yapmaz.
  Future<void> dahaFazlaYukle() async {
    if (_kapandi || _ilkYukleme || _sayfaYukleniyor || !_dahaVar) return;
    final imlec = _sonBelge;
    if (imlec == null) {
      _dahaVar = false;
      _guncelle();
      return;
    }
    _sayfaYukleniyor = true;
    _sayfaHatasi = null;
    _guncelle();
    try {
      final snap = await _sorgu.startAfterDocument(imlec).limit(sayfaBoyu).get();
      if (_kapandi) return;
      final bastakiler = {for (final d in _bas) d.id};
      for (final d in snap.docs) {
        if (!bastakiler.contains(d.id)) _eskiler[d.id] = d;
        _ilanEkle(d);
      }
      _dahaVar = snap.docs.length == sayfaBoyu;
      // Çevrim dışıyken önbellek eksik döner: bitti sanma, bağlantı gelince
      // yeniden denensin.
      if (!_dahaVar && snap.metadata.isFromCache) {
        _dahaVar = true;
        _sayfaHatasi = const _CevrimDisi();
      }
    } catch (e) {
      debugPrint('Akış sayfası okunamadı: $e');
      _sayfaHatasi = e;
    } finally {
      _sayfaYukleniyor = false;
      if (!_kapandi) _guncelle();
    }
  }

  @override
  void dispose() {
    _kapandi = true;
    _canliAbonelik?.cancel();
    _olayAboneligi?.cancel();
    super.dispose();
  }

  // ── Canlı ilk sayfa ──────────────────────────────────────────────────────

  Query<Map<String, dynamic>> get _sorgu => _db
      .collection('Posts')
      .where('paylasimTuru', isEqualTo: paylasimTuru)
      .orderBy('tarih', descending: true);

  void _dinle() {
    _canliAbonelik?.cancel();
    _canliAbonelik = _sorgu.limit(sayfaBoyu).snapshots().listen(
      _basGeldi,
      onError: (Object e) {
        debugPrint('Akış dinlenemedi: $e');
        _hata = e;
        _ilkYukleme = false;
        _yenileniyor = false;
        _yenilemeTamam();
        if (!_kapandi) _guncelle();
      },
    );
  }

  void _basGeldi(QuerySnapshot<Map<String, dynamic>> snap) {
    if (_kapandi) return;

    // Önbellekten açılıp sunucu cevabı gelince pencere baştan kurulur: eski
    // önbellekte kalmış silinmiş ilanlar "aşağı kaydı" sanılmasın.
    final sunucuyaGecti = _onbellektenGeldi &&
        !snap.metadata.isFromCache &&
        _eskiler.isEmpty;
    _onbellektenGeldi = snap.metadata.isFromCache;
    final sifirdan = _ilkYukleme || _yenileniyor || sunucuyaGecti;
    if (sifirdan) {
      _eskiler = {};
      _ilanlar.clear();
      _bekleyenYeniler.clear();
      _yerindeKalanlar.clear();
      _silinenler.clear();
      _dahaVar = true;
      _sayfaHatasi = null;
    }

    final oncekiBas = sifirdan ? const <String>{} : {for (final d in _bas) d.id};
    final bilinen = {...oncekiBas, ..._eskiler.keys};
    final enYeni = sifirdan ? null : _enYeniTarih();
    final yeniBas = snap.docs;
    final pencereDolu = yeniBas.length >= sayfaBoyu;
    final pencereninEnEskisi = yeniBas.isEmpty ? null : _tarih(yeniBas.last);

    // Pencereden düşenler: yeni ilan gelince aşağı kayan mı, silinen mi?
    if (!sifirdan) {
      final kayanlar = <DocumentChange<Map<String, dynamic>>>[];
      for (final c in snap.docChanges) {
        if (c.type != DocumentChangeType.removed) continue;
        final t = _tarih(c.doc);
        final kaydi = pencereDolu &&
            t != null &&
            pencereninEnEskisi != null &&
            t.compareTo(pencereninEnEskisi) <= 0;
        if (kaydi) {
          kayanlar.add(c);
        } else {
          _ilanlar.remove(c.doc.id); // silindi ya da başka sekmeye taşındı
          _eskiler.remove(c.doc.id);
        }
      }
      if (kayanlar.isNotEmpty) {
        kayanlar.sort((a, b) => a.oldIndex.compareTo(b.oldIndex));
        _eskiler = {
          for (final c in kayanlar) c.doc.id: c.doc,
          for (final e in _eskiler.entries)
            if (!kayanlar.any((c) => c.doc.id == e.key)) e.key: e.value,
        };
      }
    }

    for (final d in yeniBas) {
      final onceki = _ilanlar[d.id];
      final post = _ilanEkle(d);
      if (post == null) continue;
      // Ekrandayken durumu değişen ilan yerinde kalsın.
      if (onceki != null && onceki.durum != post.durum) _yerindeKalanlar.add(d.id);
      if (sifirdan || bilinen.contains(d.id)) continue;
      final t = _tarih(d);
      final yeni = t == null || enYeni == null || t.compareTo(enYeni) > 0;
      final kendi = kullaniciUid != null && post.userId == kullaniciUid;
      if (yeni && !_ustte && !kendi) _bekleyenYeniler.add(d.id);
    }

    _bas = yeniBas;
    _hata = null;
    _ilkYukleme = false;
    _yenileniyor = false;
    _yenilemeTamam();
    _guncelle();
  }

  void _yenilemeTamam() {
    final c = _yenilemeBitti;
    if (c != null && !c.isCompleted) c.complete();
    _yenilemeBitti = null;
  }

  // ── Olaylar (silme, düzenleme, durum) ────────────────────────────────────

  void _olay(IlanOlayi olay) {
    final id = olay.postId;
    switch (olay) {
      case IlanSilindi():
        if (!_ilanlar.containsKey(id)) return;
        _silinenler.add(id);
        _guncelle();
      case IlanDegisti(:final durum?):
        final post = _ilanlar[id];
        if (post == null) return;
        post.durum = durum;
        _yerindeKalanlar.add(id);
        _guncelle();
      case IlanDegisti():
        if (_ilanlar.containsKey(id)) unawaited(_tazele(id));
    }
  }

  /// Düzenlenen ilanı yeniden okur (canlı pencerede değilse).
  Future<void> _tazele(String id) async {
    try {
      final d = await _db.collection('Posts').doc(id).get();
      if (_kapandi) return;
      if (!d.exists) {
        _silinenler.add(id);
      } else {
        if (_eskiler.containsKey(id)) _eskiler[id] = d;
        _ilanEkle(d);
      }
      _guncelle();
    } catch (e) {
      debugPrint('Düzenlenen ilan okunamadı: $e');
    }
  }

  // ── Yardımcılar ──────────────────────────────────────────────────────────

  Post? _ilanEkle(_Belge d) {
    final veri = d.data();
    final post = veri == null ? null : Post.fromMap(veri, d.id);
    if (post != null) _ilanlar[d.id] = post;
    return post;
  }

  _Belge? get _sonBelge {
    if (_eskiler.isNotEmpty) return _eskiler.values.last;
    return _bas.isEmpty ? null : _bas.last;
  }

  static Timestamp? _tarih(_Belge d) => switch (d.data()?['tarih']) {
        final Timestamp t => t,
        _ => null,
      };

  Timestamp? _enYeniTarih() {
    Timestamp? enYeni;
    for (final d in [..._bas, ..._eskiler.values]) {
      final t = _tarih(d);
      if (t != null && (enYeni == null || t.compareTo(enYeni) > 0)) enYeni = t;
    }
    return enYeni;
  }

  void _guncelle() {
    final bastakiler = {for (final d in _bas) d.id};
    final sira = [
      for (final d in _bas) d.id,
      for (final id in _eskiler.keys)
        if (!bastakiler.contains(id)) id,
    ];
    _liste = [
      for (final id in sira)
        if (!_bekleyenYeniler.contains(id) && !_silinenler.contains(id))
          if (_ilanlar[id] case final post?)
            if (!post.tamamlandi || _yerindeKalanlar.contains(id)) post,
    ];
    notifyListeners();
  }
}

/// Sonraki sayfa çevrim dışı olduğu için okunamadı.
class _CevrimDisi {
  const _CevrimDisi();
  @override
  String toString() => 'çevrim dışı';
}
