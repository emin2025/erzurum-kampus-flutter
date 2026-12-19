import 'dart:async';
import 'dart:io';

import 'package:erzurum_kampus/core/hassas_veri.dart';
import 'package:erzurum_kampus/services/owner_name_extractor.dart';
import 'package:flutter/foundation.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

export 'package:erzurum_kampus/services/owner_name_extractor.dart'
    show IsimAdayi, IsimGuveni, IsimKaynagi;

// ─────────────────────────────────────────────────────────────────────────────
//  OcrService — kayıp eşya görsellerinde sahibin adını arar
//
//  Eski sürümdeki sorunlar ve çözümleri:
//   • processImage hata fırlatınca ekran "Görsel analiz ediliyor..." durumunda
//     sonsuza kadar kalıyordu  → her çağrı try/catch + zaman aşımı ile korunur,
//     sonuç HER ZAMAN döner.
//   • Ekran kapanınca singleton okuyucu kapatılıyordu  → okuyucu tembel
//     oluşturulur, ekran kapanışında kapatılmaz.
//   • Aynı anda birden çok tarama yarışıyordu  → her taramanın bir "nesil"
//     numarası var; yeni tarama başlarsa eskisi sessizce iptal sayılır.
//   • Yazı bulunamayınca kullanıcıya hiçbir şey söylenmiyordu → sonuç türü
//     (isim bulundu / öneri var / yazı yok / isim yok / okunamadı) ekrana döner.
// ─────────────────────────────────────────────────────────────────────────────

enum OcrDurumu {
  /// Yapısal kanıtla (etiket, kimlik kartı, MRZ, ehliyet) tek bir isim bulundu.
  isimBulundu,

  /// Olası isimler var ama kullanıcının onayı gerekiyor.
  oneriVar,

  /// Görsellerde okunabilir yazı yok.
  yaziYok,

  /// Yazı okundu ama içinde isim yok.
  isimYok,

  /// Görsel okunamadı (hata ya da zaman aşımı).
  okunamadi,

  /// Daha yeni bir tarama başladığı için bu sonuç geçersiz.
  iptal,
}

class OcrSonucu {
  const OcrSonucu(this.durum, {this.adaylar = const [], this.kart});

  final OcrDurumu durum;

  /// En güvenilir aday ilk sırada.
  final List<IsimAdayi> adaylar;

  /// Fotoğraf bir karta benziyorsa türü (kategori önerisi için).
  final KartTuru? kart;

  /// Alanı otomatik doldurmaya yetecek kesinlikte isim (yoksa null).
  IsimAdayi? get kesinIsim =>
      durum == OcrDurumu.isimBulundu && adaylar.isNotEmpty ? adaylar.first : null;
}

class OcrService {
  OcrService._();
  static final OcrService instance = OcrService._();

  TextRecognizer? _okuyucu;
  int _nesil = 0;

  TextRecognizer get _tanimlayici =>
      _okuyucu ??= TextRecognizer(script: TextRecognitionScript.latin);

  /// [gorseller] içinde eşya sahibinin adını arar (en fazla [enFazlaGorsel]
  /// görsel, toplam [toplamSure] içinde). Hiçbir koşulda takılı kalmaz.
  Future<OcrSonucu> isimAra(
    List<File> gorseller, {
    int enFazlaGorsel = 3,
    Duration toplamSure = const Duration(seconds: 9),
    Duration gorselBasinaSure = const Duration(seconds: 6),
  }) async {
    final nesil = ++_nesil;
    if (gorseller.isEmpty) return const OcrSonucu(OcrDurumu.yaziYok);

    final kronometre = Stopwatch()..start();
    final adaylar = <IsimAdayi>[];
    KartTuru? kart;
    var yaziVar = false;
    var okunamayanVar = false;

    for (final gorsel in gorseller.take(enFazlaGorsel)) {
      if (nesil != _nesil) return const OcrSonucu(OcrDurumu.iptal);

      final kalan = toplamSure - kronometre.elapsed;
      if (kalan <= Duration.zero) {
        okunamayanVar = true;
        break;
      }
      final sure = kalan < gorselBasinaSure ? kalan : gorselBasinaSure;

      try {
        final sonuc = await _tanimlayici
            .processImage(InputImage.fromFile(gorsel))
            .timeout(sure);
        if (nesil != _nesil) return const OcrSonucu(OcrDurumu.iptal);

        final metin = sonuc.text.trim();
        if (metin.isEmpty) continue;
        yaziVar = true;
        kart ??= HassasVeri.kartTuru(metin);
        adaylar.addAll(OwnerNameExtractor.cikar(metin));

        // Kesin bir isim bulunduysa diğer görselleri taramaya gerek yok.
        if (adaylar.any((a) => a.kesin)) break;
      } on TimeoutException {
        debugPrint('OCR zaman aşımı: ${gorsel.path}');
        okunamayanVar = true;
        _okuyucuyuYenile(); // takılmış olabilir; bir sonraki tarama temiz başlasın
        break;
      } catch (e) {
        debugPrint('OCR hatası: $e');
        okunamayanVar = true;
      }
    }

    if (nesil != _nesil) return const OcrSonucu(OcrDurumu.iptal);

    final birlesik = OwnerNameExtractor.birlestir(adaylar);
    final kesinler = birlesik.where((a) => a.kesin).length;

    if (kesinler == 1) {
      return OcrSonucu(OcrDurumu.isimBulundu, adaylar: birlesik, kart: kart);
    }
    if (birlesik.isNotEmpty) {
      return OcrSonucu(OcrDurumu.oneriVar, adaylar: birlesik, kart: kart);
    }
    if (yaziVar) return OcrSonucu(OcrDurumu.isimYok, kart: kart);
    if (okunamayanVar) return const OcrSonucu(OcrDurumu.okunamadi);
    return const OcrSonucu(OcrDurumu.yaziYok);
  }

  /// Süren taramayı geçersiz kılar (sonucu [OcrDurumu.iptal] olur).
  void iptalEt() => _nesil++;

  void _okuyucuyuYenile() {
    final eski = _okuyucu;
    _okuyucu = null;
    eski?.close().catchError((_) {});
  }

  /// Uygulama tamamen kapanırken çağrılabilir. Ekran kapanışında ÇAĞRILMAZ.
  Future<void> kapat() async {
    _nesil++;
    final eski = _okuyucu;
    _okuyucu = null;
    await eski?.close();
  }
}
