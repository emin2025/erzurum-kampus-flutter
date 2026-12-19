import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

typedef MesajBelgesi = DocumentSnapshot<Map<String, dynamic>>;

/// Bir sohbetin mesajları, yeniden eskiye.
///
/// Eskiden sohbet her açılışta TÜM mesajları okuyordu; uzun sohbetlerde hem
/// yavaş hem pahalıydı. Şimdi:
///  • son [pencere] mesaj canlı dinlenir (yeni mesaj, tepki, okundu, geri alma),
///  • daha eskileri yukarı kaydırdıkça [sayfa] mesajlık parçalarla bir kez okunur,
///  • eski bir mesajda tepki / geri alma / silme yapılınca o mesaj [tazele] ile
///    yeniden okunur.
class SohbetMesajlari extends ChangeNotifier {
  SohbetMesajlari(this._mesajlar, {this.pencere = 40, this.sayfa = 40});

  final CollectionReference<Map<String, dynamic>> _mesajlar;
  final int pencere;
  final int sayfa;

  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _abonelik;

  List<MesajBelgesi> _canli = const [];
  Map<String, MesajBelgesi> _eskiler = {};
  List<MesajBelgesi> _liste = const [];

  bool _kapandi = false;
  bool _ilkYukleme = true;
  bool _eskilerYukleniyor = false;
  bool _dahaVar = true;
  Object? _hata;

  /// Mesajlar, en yenisi başta (ters çevrilmiş liste için hazır).
  List<MesajBelgesi> get mesajlar => _liste;
  bool get ilkYukleme => _ilkYukleme;
  bool get eskilerYukleniyor => _eskilerYukleniyor;
  bool get dahaVar => _dahaVar;
  Object? get hata => _hata;

  Query<Map<String, dynamic>> get _sorgu =>
      _mesajlar.orderBy('timestamp', descending: true);

  void baslat() {
    if (_abonelik != null || _kapandi) return;
    _abonelik = _sorgu.limit(pencere).snapshots().listen(
      _geldi,
      onError: (Object e) {
        debugPrint('Mesajlar dinlenemedi: $e');
        _hata = e;
        _ilkYukleme = false;
        if (!_kapandi) notifyListeners();
      },
    );
  }

  void _geldi(QuerySnapshot<Map<String, dynamic>> snap) {
    if (_kapandi) return;
    final yeni = snap.docs;
    if (_ilkYukleme) {
      _dahaVar = yeni.length >= pencere;
    } else {
      // Yeni mesaj gelince pencereden düşen eski mesajlar kaybolmasın.
      final dolu = yeni.length >= pencere;
      final enEski = yeni.isEmpty ? null : _zaman(yeni.last);
      final kayanlar = [
        for (final c in snap.docChanges)
          if (c.type == DocumentChangeType.removed &&
              dolu &&
              enEski != null &&
              (_zaman(c.doc) ?? 0) <= enEski)
            c,
      ]..sort((a, b) => a.oldIndex.compareTo(b.oldIndex));
      if (kayanlar.isNotEmpty) {
        _eskiler = {
          for (final c in kayanlar) c.doc.id: c.doc,
          for (final e in _eskiler.entries)
            if (!kayanlar.any((c) => c.doc.id == e.key)) e.key: e.value,
        };
        _dahaVar = true;
      }
    }
    _canli = yeni;
    _hata = null;
    _ilkYukleme = false;
    _guncelle();
  }

  /// Daha eski mesajları okur (yukarı kaydırınca).
  Future<void> eskileriYukle() async {
    if (_kapandi || _ilkYukleme || _eskilerYukleniyor || !_dahaVar) return;
    final imlec = _eskiler.isNotEmpty
        ? _eskiler.values.last
        : (_canli.isEmpty ? null : _canli.last);
    if (imlec == null) {
      _dahaVar = false;
      return;
    }
    _eskilerYukleniyor = true;
    notifyListeners();
    try {
      final snap = await _sorgu.startAfterDocument(imlec).limit(sayfa).get();
      if (_kapandi) return;
      final canlidakiler = {for (final d in _canli) d.id};
      for (final d in snap.docs) {
        if (!canlidakiler.contains(d.id)) _eskiler[d.id] = d;
      }
      _dahaVar = snap.docs.length == sayfa;
    } catch (e) {
      debugPrint('Eski mesajlar okunamadı: $e');
    } finally {
      _eskilerYukleniyor = false;
      if (!_kapandi) _guncelle();
    }
  }

  /// Canlı pencerenin dışındaki bir mesaj değiştiyse (tepki, geri alma,
  /// benim için sil) onu yeniden okur. Penceredekiler zaten canlı.
  Future<void> tazele(DocumentReference<Object?> ref) async {
    if (!_eskiler.containsKey(ref.id)) return;
    try {
      final d = await _mesajlar.doc(ref.id).get();
      if (_kapandi || !d.exists) return;
      _eskiler[ref.id] = d;
      _guncelle();
    } catch (e) {
      debugPrint('Mesaj yenilenemedi: $e');
    }
  }

  @override
  void dispose() {
    _kapandi = true;
    _abonelik?.cancel();
    super.dispose();
  }

  static int? _zaman(MesajBelgesi d) => (d.data()?['timestamp'] as num?)?.toInt();

  void _guncelle() {
    final canlidakiler = {for (final d in _canli) d.id};
    _liste = [
      ..._canli,
      for (final d in _eskiler.values)
        if (!canlidakiler.contains(d.id)) d,
    ];
    notifyListeners();
  }
}
