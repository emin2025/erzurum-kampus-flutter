import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import 'ders_notu.dart';
import 'not_servisi.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  NotAkisi — not listesi: filtre + arama + sayfa sayfa yükleme
//
//  Filtre ve arama sunucuda yapılır (paylasimTuru, aramaAnahtarlari); bir
//  seferde 20 not gelir, kaydırdıkça devamı. Yayından kaldırılanlar,
//  engellenen kişilerin notları ve aramadaki diğer kelimelere uymayanlar
//  burada süzülür.
// ─────────────────────────────────────────────────────────────────────────────

enum NotFiltresi { hepsi, ucretsiz, satilik }

class NotAkisi extends ChangeNotifier {
  NotAkisi({
    FirebaseFirestore? db,
    this.sayfaBoyu = 20,
    bool olaylariDinle = true,
  }) : _db = db ?? NotServisi.instance.db {
    if (olaylariDinle) NotOlaylari.surum.addListener(_olay);
  }

  final FirebaseFirestore _db;
  final int sayfaBoyu;

  /// Süzme yüzünden sayfa boş kalırsa en fazla bu kadar sayfa daha istenir.
  static const _enFazlaEkSayfa = 3;

  NotFiltresi _filtre = NotFiltresi.hepsi;
  String _arama = '';
  final List<DersNotu> _notlar = [];
  Set<String> _gizliSahipler = const {};
  DocumentSnapshot<Map<String, dynamic>>? _son;
  bool _bitti = false;
  bool _yukleniyor = false;
  bool _yuklendi = false;
  Object? _hata;
  int _istek = 0;
  bool _kapandi = false;

  NotFiltresi get filtre => _filtre;
  String get arama => _arama;
  List<DersNotu> get notlar => List.unmodifiable(
    _notlar.where((n) => !_gizliSahipler.contains(n.userId)),
  );
  bool get bitti => _bitti;
  bool get yukleniyor => _yukleniyor;

  /// İlk sayfa geldi mi (boş liste ile "henüz yüklenmedi"yi ayırır).
  bool get yuklendi => _yuklendi;
  Object? get hata => _hata;
  bool get aramaVar => _arama.trim().isNotEmpty;

  /// Engellenen kişiler: notları listede görünmez.
  set gizliSahipler(Set<String> yeni) {
    if (setEquals(yeni, _gizliSahipler)) return;
    _gizliSahipler = {...yeni};
    _bildir();
  }

  void filtrele(NotFiltresi f) {
    if (f == _filtre) return;
    _filtre = f;
    yenile();
  }

  void ara(String metin, {bool sessiz = false}) {
    if (metin.trim() == _arama.trim()) return;
    _arama = metin;
    yenile(sessiz: sessiz);
  }

  /// Listeyi baştan okur. [sessiz] iken eldeki notlar, yenileri gelene kadar
  /// ekranda kalır (aşağı çekip yenileme, not ekleme ya da düzenleme sonrası).
  Future<void> yenile({bool sessiz = false}) async {
    final istek = ++_istek;
    _hata = null;
    _yukleniyor = false;
    if (!sessiz || _notlar.isEmpty) {
      _notlar.clear();
      _son = null;
      _bitti = false;
      _yuklendi = false;
    }
    await _getir(istek, bastan: true);
  }

  Future<void> dahaFazla() async {
    if (_yukleniyor || _bitti || _hata != null || !_yuklendi) return;
    await _getir(_istek);
  }

  /// Hata sonrası kaldığı yerden sürdürür.
  Future<void> tekrarDene() async {
    if (_yukleniyor) return;
    _hata = null;
    await _getir(_istek, bastan: _notlar.isEmpty);
  }

  Query<Map<String, dynamic>> _sorgu() {
    Query<Map<String, dynamic>> q = _db.collection('notes');
    switch (_filtre) {
      case NotFiltresi.ucretsiz:
        q = q.where('paylasimTuru', isEqualTo: PaylasimTuru.ucretsiz.kayit);
      case NotFiltresi.satilik:
        q = q.where('paylasimTuru', isEqualTo: PaylasimTuru.satilik.kayit);
      case NotFiltresi.hepsi:
        break;
    }
    final kelime = NotArama.sorguKelimesi(_arama);
    if (kelime != null) q = q.where('aramaAnahtarlari', arrayContains: kelime);
    return q.orderBy('timestamp', descending: true);
  }

  Future<void> _getir(int istek, {bool bastan = false}) async {
    _yukleniyor = true;
    _bildir();
    try {
      var son = bastan ? null : _son;
      var bitti = false;
      final gelen = <DersNotu>[];
      final eldekiler = bastan ? <String>{} : {for (final n in _notlar) n.id};
      for (var tur = 0; tur <= _enFazlaEkSayfa && !bitti; tur++) {
        var q = _sorgu();
        if (son != null) q = q.startAfterDocument(son);
        final s = await q.limit(sayfaBoyu).get();
        if (istek != _istek) return; // filtre ya da arama değişti
        // Çevrimdışıyken yarım önbellek "hepsi bu kadar" sanılmasın.
        if (s.metadata.isFromCache && s.docs.length < sayfaBoyu) {
          throw TimeoutException('Notlar: çevrim dışı');
        }
        if (s.docs.isNotEmpty) son = s.docs.last;
        bitti = s.docs.length < sayfaBoyu;
        for (final b in s.docs) {
          final n = DersNotu.belgeden(b);
          if (!n.yayinda || !NotArama.eslesir(n, _arama)) continue;
          if (eldekiler.add(n.id)) gelen.add(n);
        }
        if (gelen.isNotEmpty) break;
      }
      if (bastan) _notlar.clear();
      _notlar.addAll(gelen);
      _son = son;
      _bitti = bitti;
    } catch (e) {
      if (istek != _istek) return;
      debugPrint('Notlar yüklenemedi: $e');
      _hata = e;
    } finally {
      if (istek == _istek) {
        _yukleniyor = false;
        _yuklendi = true;
        _bildir();
      }
    }
  }

  void _olay() => yenile(sessiz: true);

  void _bildir() {
    if (!_kapandi) notifyListeners();
  }

  @override
  void dispose() {
    _kapandi = true;
    NotOlaylari.surum.removeListener(_olay);
    super.dispose();
  }
}
