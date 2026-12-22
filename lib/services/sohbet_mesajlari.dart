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
  bool _onbellekten = true;
  bool _eskilerYukleniyor = false;
  bool _basaUlasildi = false;
  Object? _eskilerHatasi;
  Object? _hata;

  /// Mesajlar, en yenisi başta (ters çevrilmiş liste için hazır).
  List<MesajBelgesi> get mesajlar => _liste;
  bool get ilkYukleme => _ilkYukleme;

  /// Eldeki liste telefondaki kopya: sunucuya henüz bağlanılamadı ya da
  /// bağlantı koptu.
  bool get onbellekten => _onbellekten;
  bool get eskilerYukleniyor => _eskilerYukleniyor;

  /// Sohbetin başına kadar gelinmediyse `true`.
  bool get dahaVar => !_basaUlasildi;

  /// Daha eski mesajlar okunamadı; [eskileriYukle] yeniden denenene kadar
  /// kaydırınca kendiliğinden istek yapılmaz.
  Object? get eskilerHatasi => _eskilerHatasi;
  Object? get hata => _hata;

  Query<Map<String, dynamic>> get _sorgu =>
      _mesajlar.orderBy('timestamp', descending: true);

  void baslat() {
    if (_abonelik != null || _kapandi) return;
    // Üst veri değişimleri de dinlenir (ek okuma sayılmaz): gönderilen mesaj
    // sunucuya ulaştı mı, bağlantı var mı bilinir.
    _abonelik = _sorgu
        .limit(pencere)
        .snapshots(includeMetadataChanges: true)
        .listen(
          _geldi,
          onError: (Object e) {
            debugPrint('Mesajlar dinlenemedi: $e');
            _hata = e;
            _ilkYukleme = false;
            if (!_kapandi) notifyListeners();
          },
        );
  }

  /// Dinleme hata verip durduysa baştan başlatır.
  void tekrarDene() {
    if (_kapandi) return;
    _abonelik?.cancel();
    _abonelik = null;
    _hata = null;
    _ilkYukleme = _liste.isEmpty;
    notifyListeners();
    baslat();
  }

  void _geldi(QuerySnapshot<Map<String, dynamic>> snap) {
    if (_kapandi) return;
    final yeni = snap.docs;
    final dolu = yeni.length >= pencere;
    final yeniIdler = {for (final d in yeni) d.id};

    if (_canli.isNotEmpty &&
        dolu &&
        !_canli.any((d) => yeniIdler.contains(d.id))) {
      // Yeni pencere eldekilere hiç değmiyor (telefondaki eski kopyadan sonra
      // onlarca yeni mesaj geldi): arada okunmamış mesajlar var. Eldekiler
      // bırakılır, yukarı kaydırınca sırayla yeniden okunur.
      _eskiler = {};
      _basaUlasildi = false;
      _eskilerHatasi = null;
    } else if (dolu) {
      // Yeni mesaj gelince pencereden düşen eski mesajlar kaybolmasın.
      final enEski = _zaman(yeni.last);
      final kayanlar = [
        for (final d in _canli)
          if (!yeniIdler.contains(d.id) &&
              enEski != null &&
              (_zaman(d) ?? 0) <= enEski)
            d,
      ];
      if (kayanlar.isNotEmpty) {
        _eskiler = {
          for (final d in kayanlar) d.id: d,
          for (final e in _eskiler.entries)
            if (!kayanlar.any((d) => d.id == e.key)) e.key: e.value,
        };
      }
      // En eski mesaj değişmediyse "başa ulaşıldı" bilgisi hâlâ doğrudur.
      if (_eskiler.isEmpty && _canli.lastOrNull?.id != yeni.last.id) {
        _basaUlasildi = false;
      }
    } else if (!snap.metadata.isFromCache) {
      _basaUlasildi = true; // sohbetin tamamı pencereye sığıyor
    }

    _canli = yeni;
    _onbellekten = snap.metadata.isFromCache;
    _hata = null;
    _ilkYukleme = false;
    _guncelle();
  }

  /// Daha eski mesajları okur (yukarı kaydırınca).
  Future<void> eskileriYukle() async {
    if (_kapandi || _ilkYukleme || _eskilerYukleniyor || _basaUlasildi) return;
    final imlec = _eskiler.isNotEmpty
        ? _eskiler.values.last
        : (_canli.isEmpty ? null : _canli.last);
    if (imlec == null) return;
    _eskilerYukleniyor = true;
    _eskilerHatasi = null;
    notifyListeners();
    try {
      final snap = await _sorgu.startAfterDocument(imlec).limit(sayfa).get();
      if (_kapandi) return;
      final canlidakiler = {for (final d in _canli) d.id};
      for (final d in snap.docs) {
        if (!canlidakiler.contains(d.id)) _eskiler[d.id] = d;
      }
      if (snap.docs.length < sayfa) {
        // Bağlantı yokken telefondaki kopya biter; sohbetin başı sanılmasın.
        if (snap.metadata.isFromCache) {
          _eskilerHatasi = TimeoutException('Eski mesajlar okunamadı');
        } else {
          _basaUlasildi = true;
        }
      }
    } catch (e) {
      debugPrint('Eski mesajlar okunamadı: $e');
      _eskilerHatasi = e;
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
      final belge = _mesajlar.doc(ref.id);
      MesajBelgesi d;
      try {
        // Az önceki yazma telefondaki kopyaya hemen işlenir; cevabı beklemeden
        // görünsün.
        d = await belge.get(const GetOptions(source: Source.cache));
      } catch (_) {
        d = await belge.get();
      }
      if (_kapandi || !d.exists || !_eskiler.containsKey(ref.id)) return;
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

  static int? _zaman(MesajBelgesi d) =>
      (d.data()?['timestamp'] as num?)?.toInt();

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
