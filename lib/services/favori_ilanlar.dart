import 'dart:async';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../screens/Post.dart';
import 'engelleme_servisi.dart';
import 'favori_servisi.dart';
import 'ilan_olaylari.dart';

/// Profildeki "Favorilerim" listesi.
///
/// Favori kimlikleri bir kez okunur, ilanların kendisi [sayfa]lar hâlinde
/// getirilir: iki yüz favorisi olan biri sekmeyi açınca iki yüz ilan birden
/// okunmaz. (Eskiden yalnızca ilk otuz favori görünüyor, gerisine hiç
/// ulaşılamıyordu; kalbe her dokunuşta da liste baştan yükleniyordu.)
///
/// Favoriden çıkarılan ilan, liste yenilenene kadar yerinde kalır: yanlışlıkla
/// dokunan kişi aynı kalbe basıp geri alabilir.
class FavoriIlanlar extends ChangeNotifier {
  FavoriIlanlar({required this.uid, FirebaseFirestore? db})
      : _db = db ?? FirebaseFirestore.instance {
    _favoriAboneligi = FavoriServisi.akis.listen((olay) {
      if (olay.favori) unawaited(_basaEkle(olay.postId));
    });
    _ilanAboneligi = IlanOlaylari.akis.listen(_ilanOlayi);
  }

  final String uid;
  final FirebaseFirestore _db;
  StreamSubscription<FavoriOlayi>? _favoriAboneligi;
  StreamSubscription<IlanOlayi>? _ilanAboneligi;

  /// Firestore tek sorguda en fazla 30 kimlik kabul eder.
  static const sayfa = 20;

  List<String> _kimlikler = const [];
  Set<String> _engelliler = const {};
  int _sira = 0;
  int _tur = 0;
  bool _kapandi = false;

  List<Post> _ilanlar = const [];
  bool _hazir = false;
  bool _dahaOkunuyor = false;
  Object? _hata;

  /// Ekranda gösterilecek ilanlar, son eklenen favori en üstte.
  List<Post> get ilanlar => _ilanlar;

  /// İlk okuma bitti mi?
  bool get hazir => _hazir;
  bool get dahaOkunuyor => _dahaOkunuyor;
  bool get dahaVar => _sira < _kimlikler.length;
  Object? get hata => _hata;

  Future<void> yenile() async {
    final tur = ++_tur;
    if (_hata != null) {
      _hata = null;
      _duyur();
    }
    try {
      final (favoriler, engelliler) = await (
        _db.collection('users').doc(uid).collection('favorites').get(),
        _engellenenler(),
      ).wait;
      // Bağlantı yokken önbellek boşsa "favorin yok" demek yanıltıcı olur.
      if (favoriler.docs.isEmpty && favoriler.metadata.isFromCache) {
        throw TimeoutException('Favoriler okunamadı: çevrim dışı');
      }
      final kimlikler = sirala(favoriler.docs);
      final (ilk, sira) = await _oku(kimlikler, 0, engelliler);
      if (tur != _tur || _kapandi) return;
      _kimlikler = kimlikler;
      _engelliler = engelliler;
      _sira = sira;
      _ilanlar = ilk;
    } on ParallelWaitError<Object?, Object?> catch (e) {
      if (tur == _tur) _hata = _ilkHata(e.errors) ?? e;
    } catch (e) {
      if (tur == _tur) _hata = e;
    }
    if (tur != _tur || _kapandi) return;
    _hazir = true;
    _duyur();
  }

  /// Sonraki sayfa. Okunamazsa liste olduğu gibi kalır, hata fırlatılır.
  Future<void> dahaFazla() async {
    if (_dahaOkunuyor || !dahaVar || _kapandi) return;
    final tur = _tur;
    _dahaOkunuyor = true;
    _duyur();
    try {
      final (yeni, sira) = await _oku(_kimlikler, _sira, _engelliler);
      if (tur != _tur || _kapandi) return;
      final eldekiler = {for (final p in _ilanlar) p.documentId};
      _ilanlar = [
        ..._ilanlar,
        for (final p in yeni)
          if (!eldekiler.contains(p.documentId)) p,
      ];
      _sira = sira;
    } finally {
      _dahaOkunuyor = false;
      _duyur();
    }
  }

  /// [bas]tan itibaren ekranı dolduracak kadar ilan bulana ya da favoriler
  /// bitene kadar okur (silinen ilanlar atlanır).
  Future<(List<Post>, int)> _oku(
    List<String> kimlikler,
    int bas,
    Set<String> engelliler,
  ) async {
    final bulunan = <Post>[];
    var i = bas;
    while (i < kimlikler.length && bulunan.length < 8) {
      final dilim = kimlikler.sublist(i, math.min(i + sayfa, kimlikler.length));
      final sorgu = await _db
          .collection('Posts')
          .where(FieldPath.documentId, whereIn: dilim)
          .get();
      final ilanlar = {
        for (final d in sorgu.docs) d.id: Post.fromMap(d.data(), d.id),
      };
      for (final id in dilim) {
        final ilan = ilanlar[id];
        if (ilan != null && !engelliler.contains(ilan.userId)) bulunan.add(ilan);
      }
      i += dilim.length;
    }
    return (bulunan, i);
  }

  Future<Set<String>> _engellenenler() async {
    try {
      final kayitlar = await EngellemeServisi.kayitlar(uid, db: _db).first;
      return {for (final k in kayitlar) k.uid};
    } catch (_) {
      return const {};
    }
  }

  // ── Başka ekranlardaki değişiklikler ─────────────────────────────────────

  Future<void> _basaEkle(String postId) async {
    if (!_hazir || _ilanlar.any((p) => p.documentId == postId)) return;
    final ilan = await _tekOku(postId);
    if (ilan == null || _kapandi) return;
    if (_ilanlar.any((p) => p.documentId == postId)) return;
    _ilanlar = [ilan, ..._ilanlar];
    _duyur();
  }

  Future<void> _ilanOlayi(IlanOlayi olay) async {
    final yer = _ilanlar.indexWhere((p) => p.documentId == olay.postId);
    if (yer < 0) return;
    switch (olay) {
      case IlanSilindi():
        _ilanlar = [..._ilanlar]..removeAt(yer);
        _duyur();
      case IlanDegisti(durum: null):
        final yeni = await _tekOku(olay.postId);
        if (yeni == null || _kapandi) return;
        _ilanlar = [
          for (final p in _ilanlar) p.documentId == olay.postId ? yeni : p,
        ];
        _duyur();
      case IlanDegisti():
        break; // Kart kendi durumunu günceller.
    }
  }

  Future<Post?> _tekOku(String postId) async {
    try {
      final belge = await _db.collection('Posts').doc(postId).get();
      final veri = belge.data();
      return veri == null ? null : Post.fromMap(veri, belge.id);
    } catch (e) {
      debugPrint('Favori ilan okunamadı: $e');
      return null;
    }
  }

  // ── Yardımcılar ──────────────────────────────────────────────────────────

  /// Favori kayıtlarını ilan kimliklerine çevirir: en son eklenen en üstte,
  /// tarihi henüz sunucudan gelmeyen onun da üstünde.
  @visibleForTesting
  static List<String> sirala(
      List<QueryDocumentSnapshot<Map<String, dynamic>>> belgeler) {
    final kayitlar = [
      for (final d in belgeler)
        (
          id: switch (d.data()['postId']) {
            final String s when s.isNotEmpty => s,
            _ => d.id,
          },
          tarih: switch (d.data()['timestamp']) {
            final Timestamp t => t.millisecondsSinceEpoch,
            _ => null,
          },
        ),
    ]..sort((a, b) {
        if (a.tarih == b.tarih) return a.id.compareTo(b.id);
        if (a.tarih == null) return -1;
        if (b.tarih == null) return 1;
        return b.tarih!.compareTo(a.tarih!);
      });
    return {for (final k in kayitlar) k.id}.toList();
  }

  static Object? _ilkHata(Object? hatalar) => switch (hatalar) {
        (final Object? a, final Object? b) => switch (a ?? b) {
            final AsyncError e => e.error,
            final e => e,
          },
        _ => null,
      };

  void _duyur() {
    if (!_kapandi) notifyListeners();
  }

  @override
  void dispose() {
    _kapandi = true;
    _favoriAboneligi?.cancel();
    _ilanAboneligi?.cancel();
    super.dispose();
  }
}
