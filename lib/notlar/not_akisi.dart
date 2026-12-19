import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import 'ders_notu.dart';
import 'not_servisi.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  NotAkisi — not listesi: filtre + arama + sayfa sayfa yükleme
//
//  Filtre ve arama sunucuda yapılır (paylasimTuru, aramaAnahtarlari); bir
//  seferde 20 not gelir, kaydırdıkça devamı. Yayından kaldırılanlar ve
//  aramadaki diğer kelimelere uymayanlar burada süzülür.
// ─────────────────────────────────────────────────────────────────────────────

enum NotFiltresi { hepsi, ucretsiz, satilik }

class NotAkisi extends ChangeNotifier {
  NotAkisi({
    FirebaseFirestore? db,
    this.sayfaBoyu = 20,
    bool olaylariDinle = true,
  }) : _db = db ?? FirebaseFirestore.instance {
    if (olaylariDinle) NotOlaylari.surum.addListener(_olay);
  }

  final FirebaseFirestore _db;
  final int sayfaBoyu;

  /// Süzme yüzünden sayfa boş kalırsa en fazla bu kadar sayfa daha istenir.
  static const _enFazlaEkSayfa = 3;

  NotFiltresi _filtre = NotFiltresi.hepsi;
  String _arama = '';
  final List<DersNotu> _notlar = [];
  DocumentSnapshot<Map<String, dynamic>>? _son;
  bool _bitti = false;
  bool _yukleniyor = false;
  bool _yuklendi = false;
  Object? _hata;
  int _istek = 0;
  bool _kapandi = false;

  NotFiltresi get filtre => _filtre;
  String get arama => _arama;
  List<DersNotu> get notlar => List.unmodifiable(_notlar);
  bool get bitti => _bitti;
  bool get yukleniyor => _yukleniyor;

  /// İlk sayfa geldi mi (boş liste ile "henüz yüklenmedi"yi ayırır).
  bool get yuklendi => _yuklendi;
  Object? get hata => _hata;
  bool get aramaVar => _arama.trim().isNotEmpty;

  void filtrele(NotFiltresi f) {
    if (f == _filtre) return;
    _filtre = f;
    yenile();
  }

  void ara(String metin) {
    if (metin.trim() == _arama.trim()) return;
    _arama = metin;
    yenile();
  }

  Future<void> yenile() async {
    final istek = ++_istek;
    _notlar.clear();
    _son = null;
    _bitti = false;
    _hata = null;
    _yuklendi = false;
    _yukleniyor = false;
    _bildir();
    await _getir(istek);
  }

  Future<void> dahaFazla() async {
    if (_yukleniyor || _bitti || _hata != null) return;
    await _getir(_istek);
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

  Future<void> _getir(int istek) async {
    _yukleniyor = true;
    _bildir();
    try {
      var eklenen = 0;
      for (var tur = 0; tur <= _enFazlaEkSayfa && !_bitti; tur++) {
        var q = _sorgu();
        if (_son != null) q = q.startAfterDocument(_son!);
        final s = await q.limit(sayfaBoyu).get();
        if (istek != _istek) return; // filtre ya da arama değişti
        if (s.docs.isNotEmpty) _son = s.docs.last;
        if (s.docs.length < sayfaBoyu) _bitti = true;
        final mevcut = _notlar.map((n) => n.id).toSet();
        for (final b in s.docs) {
          final n = DersNotu.belgeden(b);
          if (!n.yayinda ||
              mevcut.contains(n.id) ||
              !NotArama.eslesir(n, _arama)) {
            continue;
          }
          _notlar.add(n);
          eklenen++;
        }
        if (eklenen > 0) break;
      }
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

  void _olay() => yenile();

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
