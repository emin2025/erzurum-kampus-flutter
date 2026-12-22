import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';

import '../core/dostca_hata.dart';
import '../widgets/kampus_bildirim.dart';
import 'sohbet_servisi.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  SohbetFotograflari — sohbette gönderilen fotoğrafların yükleme sırası
//
//  Fotoğraf seçilir seçilmez sohbette görünür, yüklenirken ilerlemesi
//  balonunda döner. Yüklenemezse balonda "Tekrar dene" çıkar; fotoğrafı
//  yeniden seçmek gerekmez.
//
//  Sıra ekrana değil sohbete aittir: eskiden yükleme sürerken sohbetten
//  çıkılırsa fotoğraf yarıda kalıyordu, artık arka planda gönderilir.
// ─────────────────────────────────────────────────────────────────────────────

/// Dosyayı yükler, adresini döner. [ilerleme] 0–1 arası bildirir.
typedef FotografYukleyici =
    Future<String> Function(
      String yol,
      File dosya,
      void Function(double oran) ilerleme,
    );

class FotografGonderimi {
  FotografGonderimi._(this.dosya);

  final File dosya;

  /// Yükleme oranı. Yalnızca balondaki gösterge yenilensin diye ayrı durur.
  final ValueNotifier<double> ilerleme = ValueNotifier(0);

  /// En / boy oranı; dosya okununca belli olur.
  double? oran;

  bool _yuklendi = false;

  /// Yüklenemedi; [SohbetFotograflari.tekrarDene] ile yeniden denenir.
  Object? hata;

  /// Mesaj yazıldıysa kimliği. Sohbette görünene kadar bu balon durur.
  String? mesajId;
}

class SohbetFotograflari extends ChangeNotifier {
  SohbetFotograflari._(this._servis, this._yukle);

  final SohbetServisi _servis;
  final FotografYukleyici _yukle;

  static final Map<String, SohbetFotograflari> _siralar = {};

  /// Bu oturumda gönderilen fotoğrafların telefondaki kopyası: kendi
  /// fotoğrafımız internetten geri indirilmesin, balon yanıp sönmesin.
  static final Map<String, File> _yereller = {};

  static File? yerel(String url) => _yereller[url];

  /// Sohbetin sırası; ekran kapanıp açılsa da aynısı döner.
  static SohbetFotograflari sohbet(
    SohbetServisi servis, {
    FotografYukleyici? yukleyici,
  }) => _siralar['${servis.benim}/${servis.sohbetId}'] ??= SohbetFotograflari._(
    servis,
    yukleyici ?? _depoyaYukle,
  );

  /// Oturum kapandı: bekleyenler başka hesapla gönderilmesin.
  static void unut() {
    for (final s in _siralar.values) {
      s._kapandi = true;
    }
    _siralar.clear();
    _yereller.clear();
  }

  final List<FotografGonderimi> _bekleyenler = [];
  bool _calisiyor = false;
  bool _kapandi = false;

  /// Sırayla, ilk seçilen başta.
  List<FotografGonderimi> get bekleyenler => List.unmodifiable(_bekleyenler);

  void ekle(Iterable<File> dosyalar) {
    for (final d in dosyalar) {
      final g = FotografGonderimi._(d);
      _bekleyenler.add(g);
      unawaited(_oraniOku(g));
    }
    notifyListeners();
    unawaited(_isle());
  }

  void tekrarDene(FotografGonderimi g) {
    if (g.hata == null) return;
    g
      ..hata = null
      ..ilerleme.value = 0;
    notifyListeners();
    unawaited(_isle());
  }

  void vazgec(FotografGonderimi g) {
    if (_bekleyenler.remove(g)) notifyListeners();
  }

  /// Mesajı sohbette görünen gönderimler listeden çıkar.
  void gorunenleriAyikla(Set<String> mesajlar) =>
      _bekleyenler.removeWhere((g) => mesajlar.contains(g.mesajId));

  Future<void> _oraniOku(FotografGonderimi g) async {
    try {
      final veri = await ui.ImmutableBuffer.fromFilePath(g.dosya.path);
      final bilgi = await ui.ImageDescriptor.encoded(veri);
      if (bilgi.height > 0) g.oran = bilgi.width / bilgi.height;
      bilgi.dispose();
      veri.dispose();
      if (!_kapandi) notifyListeners();
    } catch (e) {
      debugPrint('Fotoğraf boyutu okunamadı: $e');
    }
  }

  /// Fotoğraflar seçildikleri sırayla, birer birer gönderilir.
  Future<void> _isle() async {
    if (_calisiyor) return;
    _calisiyor = true;
    try {
      while (!_kapandi) {
        final g = _bekleyenler
            .where((g) => !g._yuklendi && g.hata == null)
            .firstOrNull;
        if (g == null) break;
        await _gonder(g);
      }
    } finally {
      _calisiyor = false;
    }
  }

  Future<void> _gonder(FotografGonderimi g) async {
    try {
      final yol =
          'chat_images/${_servis.benim}/'
          '${DateTime.now().microsecondsSinceEpoch}.jpg';
      final url = await _yukle(yol, g.dosya, (o) => g.ilerleme.value = o);
      if (_kapandi || !_bekleyenler.contains(g)) return; // vazgeçildi
      _yereller[url] = g.dosya;
      final mesaj = _servis.fotografGonder(url, oran: g.oran);
      g
        .._yuklendi = true
        ..mesajId = mesaj.id;
      unawaited(
        mesaj.onay.then(
          (_) => _bitti(g),
          onError: (Object e) => _reddedildi(g, e),
        ),
      );
    } catch (e) {
      debugPrint('Sohbet fotoğrafı yüklenemedi: $e');
      if (_kapandi || !_bekleyenler.contains(g)) return;
      g.hata = e;
      notifyListeners();
    }
  }

  void _bitti(FotografGonderimi g) {
    if (_kapandi) return;
    vazgec(g);
  }

  void _reddedildi(FotografGonderimi g, Object e) {
    debugPrint('Fotoğraf mesajı gönderilemedi: $e');
    if (_kapandi) return;
    vazgec(g);
    KampusToast.hata('Fotoğrafın gönderilemedi', mesaj: DostcaHata.metin(e));
  }

  static Future<String> _depoyaYukle(
    String yol,
    File dosya,
    void Function(double oran) ilerleme,
  ) async {
    final ref = FirebaseStorage.instance.ref(yol);
    final gorev = ref.putFile(
      dosya,
      SettableMetadata(contentType: 'image/jpeg'),
    );
    final dinleme = gorev.snapshotEvents.listen((s) {
      if (s.totalBytes > 0) ilerleme(s.bytesTransferred / s.totalBytes);
    }, onError: (_) {});
    try {
      await gorev;
      return await ref.getDownloadURL();
    } finally {
      unawaited(dinleme.cancel());
    }
  }

  /// Geri alınan fotoğrafın dosyasını da siler; adresini bilen açamasın.
  /// Yalnızca kendi sohbet klasörümdeki dosyaya dokunur.
  static Future<void> dosyayiSil(String url, {required String benim}) async {
    try {
      final ref = FirebaseStorage.instance.refFromURL(url);
      if (!ref.fullPath.startsWith('chat_images/$benim/')) return;
      await ref.delete();
    } catch (e) {
      debugPrint('Geri alınan fotoğraf silinemedi: $e');
    }
  }
}
