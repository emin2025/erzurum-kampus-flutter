import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:erzurum_kampus/core/hassas_veri.dart';
import 'package:erzurum_kampus/core/turkce.dart';
import 'package:erzurum_kampus/services/owner_name_extractor.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';

export 'package:erzurum_kampus/core/hassas_veri.dart'
    show GizlemeModu, HassasVeri, KartTuru;

// ─────────────────────────────────────────────────────────────────────────────
//  HassasGorselGizleyici — kayıp eşya fotoğraflarındaki kişisel verileri
//  yüklemeden ÖNCE, tamamen cihazda gizler (sunucu yok, ücret yok).
//
//  • GizlemeModu.tam      (kimlik, banka kartı, ehliyet): her yer bulanık,
//    yalnızca kartın üzerindeki isim okunur kalır. İsim bulunamazsa fotoğrafın
//    tamamı bulanıklaşır.
//  • GizlemeModu.guvenlik (diğer kayıp eşyalar): fotoğraf olduğu gibi kalır;
//    yalnızca T.C. kimlik no, kart no, IBAN, telefon ve MRZ satırları gizlenir.
//
//  İşleyiş:
//   1. Fotoğraf çözülür (EXIF yönü uygulanmış, en uzun kenar ≤ 1600 px) ve
//      EXIF'siz bir PNG'ye yazılır; OCR bu PNG'de çalışır. Böylece OCR
//      kutuları çizdiğimiz görüntüyle birebir örtüşür.
//   2. Çizim sırası: bulanık zemin → isim pencereleri (net) → hassas satırlar
//      (güçlü bulanık). Hassas satırlar en son çizildiği için bir isim
//      penceresi bir numaraya taşsa bile numara asla açığa çıkmaz.
//   3. Sonuç JPEG'e ayrı bir isolate'te kodlanır (arayüz takılmaz); orijinal
//      fotoğrafın konum gibi EXIF bilgileri de böylece silinmiş olur.
//
//  Orijinal dosyaya dokunulmaz: kategori değişirse önizleme geri döner.
// ─────────────────────────────────────────────────────────────────────────────

class GizlemeSonucu {
  const GizlemeSonucu({
    required this.dosya,
    required this.degisti,
    this.isimAcik = false,
    this.hassasBolge = 0,
  });

  /// Yüklenecek dosya (hiçbir şey gizlenmediyse kaynağın kendisi).
  final File dosya;

  /// Fotoğrafta bir şey gizlendi mi?
  final bool degisti;

  /// Tam gizlemede isim penceresi açıldı mı? (false → tamamı bulanık)
  final bool isimAcik;

  /// Güçlü bulanıklaştırılan hassas satır sayısı.
  final int hassasBolge;
}

class HassasGorselGizleyici {
  HassasGorselGizleyici._();
  static final HassasGorselGizleyici instance = HassasGorselGizleyici._();

  static const int _enUzunKenar = 1600;
  static const int _jpegKalite  = 82;
  static const Duration _ocrSuresi = Duration(seconds: 10);

  TextRecognizer? _okuyucu;
  TextRecognizer get _tanimlayici =>
      _okuyucu ??= TextRecognizer(script: TextRecognitionScript.latin);

  /// Yol → OCR sonucu. Mod ya da isim değişince OCR tekrarlanmaz.
  final Map<String, RecognizedText> _analizler = {};

  /// "yol|mod|isim" → sonuç. Aynı iş iki kez yapılmaz.
  final Map<String, Future<GizlemeSonucu?>> _sonuclar = {};

  /// İşler sırayla yürür: aynı anda birden çok büyük görsel bellekte durmaz.
  Future<void> _sira = Future.value();
  int _sayac = 0;

  /// [kaynak] fotoğrafını [mod]'a göre gizler. [isim] verilirse (formdaki
  /// eşya sahibi) OCR'nin bulduğu isme ek olarak onun kelimeleri de net kalır.
  ///
  /// [gerekli] sıra gelince false dönerse iş yapılmaz ve null döner (ör.
  /// kullanıcı fotoğrafı silmiş ya da kategoriyi değiştirmiştir).
  /// Görüntü çizilemezse hata fırlatır; OCR başarısızlığı hata değildir
  /// (tam modda fotoğrafın tamamı bulanıklaşır).
  Future<GizlemeSonucu?> isle(
    File kaynak, {
    required GizlemeModu mod,
    String? isim,
    bool Function()? gerekli,
  }) {
    if (mod == GizlemeModu.yok) {
      return Future.value(GizlemeSonucu(dosya: kaynak, degisti: false));
    }
    final isimAnahtari =
        mod == GizlemeModu.tam ? Turkce.aramaAnahtari(isim ?? '') : '';
    final anahtar = '${kaynak.path}|${mod.name}|$isimAnahtari';

    final hazir = _sonuclar[anahtar];
    if (hazir != null) return hazir;

    final is_ = _siraya(() async {
      if (gerekli != null && !gerekli()) return null;
      return _isle(kaynak, mod, isim);
    });
    _sonuclar[anahtar] = is_;
    // İptal edilen ya da başarısız olan iş önbellekte kalmasın.
    is_.then(
      (sonuc) {
        if (sonuc == null) _sonuclar.remove(anahtar);
      },
      onError: (Object _) {
        _sonuclar.remove(anahtar);
      },
    );
    return is_;
  }

  /// Önbelleği boşaltır (ilan ekranı kapanınca).
  void temizle() {
    _analizler.clear();
    _sonuclar.clear();
  }

  Future<T> _siraya<T>(Future<T> Function() is_) {
    final tamamlayici = Completer<T>();
    _sira = _sira.then((_) async {
      try {
        tamamlayici.complete(await is_());
      } catch (e, st) {
        tamamlayici.completeError(e, st);
      }
    });
    return tamamlayici.future;
  }

  // ── İşleme ────────────────────────────────────────────────────────────────

  Future<GizlemeSonucu> _isle(File kaynak, GizlemeModu mod, String? isim) async {
    final gorsel = await _coz(kaynak);
    try {
      final w = gorsel.width.toDouble();
      final h = gorsel.height.toDouble();
      final metin = await _analiz(kaynak, gorsel);

      final hassas  = <_Bolge>[];
      final isimler = <_Bolge>[];
      var hizali = true;

      if (metin != null) {
        // Kutular görselin dışına taşıyorsa OCR başka bir ölçekte çalışmış
        // demektir; o zaman hiçbir pencereye güvenmeyiz.
        final sinir = Rect.fromLTWH(0, 0, w, h).inflate(math.max(w, h) * 0.04);

        final parcalar = mod == GizlemeModu.tam
            ? HassasVeri.isimParcalari([
                isim,
                OwnerNameExtractor.cikar(metin.text).firstOrNull?.isim,
              ])
            : const <String>{};

        for (final blok in metin.blocks) {
          for (final satir in blok.lines) {
            final kutu = satir.boundingBox;
            if (!sinir.contains(kutu.topLeft) || !sinir.contains(kutu.bottomRight)) {
              hizali = false;
            }
            if (HassasVeri.hassasSatir(satir.text)) {
              hassas.add(_Bolge.from(satir.cornerPoints, kutu));
              continue;
            }
            // Aynı satırdaki ardışık isim kelimeleri ("NİHAT DOĞAN") tek
            // pencerede birleşir; araya isim olmayan bir kelime girerse bölünür.
            var dizi = <TextElement>[];
            void kapat() {
              if (dizi.isEmpty) return;
              isimler.add(_Bolge.birlesik(
                [for (final e in dizi) e.cornerPoints],
                [for (final e in dizi) e.boundingBox],
              ));
              dizi = [];
            }
            for (final e in satir.elements) {
              if (HassasVeri.isimParcasi(e.text, parcalar)) {
                dizi.add(e);
              } else {
                kapat();
              }
            }
            kapat();
          }
        }
      }

      if (!hizali) {
        debugPrint('Gizleme: OCR kutuları görselle örtüşmüyor, tamamı bulanıklaştırılıyor.');
        isimler.clear();
      }

      // Güvenlik modunda gizlenecek bir şey yoksa fotoğraf olduğu gibi kalır.
      if (mod == GizlemeModu.guvenlik && hassas.isEmpty) {
        return GizlemeSonucu(dosya: kaynak, degisti: false);
      }

      final tamBulanik = mod == GizlemeModu.tam || !hizali;
      final cikti = await _ciz(
        gorsel,
        tamBulanik: tamBulanik,
        isimler: isimler,
        hassas: hizali ? hassas : const [],
      );
      final Uint8List jpeg;
      try {
        jpeg = await _jpeg(cikti);
      } finally {
        cikti.dispose();
      }

      final klasor = await getTemporaryDirectory();
      final dosya = File(
          '${klasor.path}/kampus_gizli_${DateTime.now().microsecondsSinceEpoch}_${_sayac++}.jpg');
      await dosya.writeAsBytes(jpeg, flush: true);

      return GizlemeSonucu(
        dosya: dosya,
        degisti: true,
        isimAcik: tamBulanik && isimler.isNotEmpty,
        hassasBolge: hizali ? hassas.length : 0,
      );
    } finally {
      gorsel.dispose();
    }
  }

  /// Fotoğrafı çözer (Flutter EXIF yönünü uygular) ve gerekirse küçültür.
  Future<ui.Image> _coz(File kaynak) async {
    final bayt  = await kaynak.readAsBytes();
    final codec = await ui.instantiateImageCodec(bayt);
    final ui.Image gorsel;
    try {
      gorsel = (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
    }

    final uzun = math.max(gorsel.width, gorsel.height);
    if (uzun <= _enUzunKenar) return gorsel;

    final oran = _enUzunKenar / uzun;
    final w = math.max(1, (gorsel.width * oran).round());
    final h = math.max(1, (gorsel.height * oran).round());
    final kayit = ui.PictureRecorder();
    Canvas(kayit).drawImageRect(
      gorsel,
      Rect.fromLTWH(0, 0, gorsel.width.toDouble(), gorsel.height.toDouble()),
      Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
      Paint()..filterQuality = FilterQuality.medium,
    );
    final resim = kayit.endRecording();
    try {
      return await resim.toImage(w, h);
    } finally {
      resim.dispose();
      gorsel.dispose();
    }
  }

  /// Çözülmüş görseli EXIF'siz PNG olarak yazar ve OCR'den geçirir.
  /// Okunamazsa null döner (hata fırlatmaz).
  Future<RecognizedText?> _analiz(File kaynak, ui.Image gorsel) async {
    final hazir = _analizler[kaynak.path];
    if (hazir != null) return hazir;

    File? png;
    try {
      final veri = await gorsel.toByteData(format: ui.ImageByteFormat.png);
      if (veri == null) return null;
      final klasor = await getTemporaryDirectory();
      png = File('${klasor.path}/kampus_ocr_${DateTime.now().microsecondsSinceEpoch}_${_sayac++}.png');
      await png.writeAsBytes(
        veri.buffer.asUint8List(veri.offsetInBytes, veri.lengthInBytes),
        flush: true,
      );
      final sonuc = await _tanimlayici
          .processImage(InputImage.fromFilePath(png.path))
          .timeout(_ocrSuresi);
      _analizler[kaynak.path] = sonuc;
      return sonuc;
    } on TimeoutException {
      debugPrint('Gizleme OCR zaman aşımı: ${kaynak.path}');
      _okuyucuyuYenile();
      return null;
    } catch (e) {
      debugPrint('Gizleme OCR hatası: $e');
      return null;
    } finally {
      final silinecek = png;
      if (silinecek != null) {
        unawaited(silinecek.delete().then((_) {}, onError: (Object _) {}));
      }
    }
  }

  void _okuyucuyuYenile() {
    final eski = _okuyucu;
    _okuyucu = null;
    unawaited(eski?.close().then((_) {}, onError: (Object _) {}));
  }

  /// Yalnızca testler için: OCR olmadan, köşeleri verilen bölgelerle çizer
  /// ve yüklenecek JPEG baytlarını döndürür.
  @visibleForTesting
  static Future<Uint8List> cizimDene(
    ui.Image gorsel, {
    required bool tamBulanik,
    List<List<math.Point<int>>> isimKoseleri = const [],
    List<List<math.Point<int>>> hassasKoseler = const [],
  }) async {
    _Bolge bolge(List<math.Point<int>> k) => _Bolge.from(k, Rect.zero);
    final cikti = await _ciz(
      gorsel,
      tamBulanik: tamBulanik,
      isimler: isimKoseleri.map(bolge).toList(),
      hassas: hassasKoseler.map(bolge).toList(),
    );
    try {
      return await _jpeg(cikti);
    } finally {
      cikti.dispose();
    }
  }

  // ── Çizim ─────────────────────────────────────────────────────────────────

  static Future<ui.Image> _ciz(
    ui.Image g, {
    required bool tamBulanik,
    required List<_Bolge> isimler,
    required List<_Bolge> hassas,
  }) async {
    final w     = g.width.toDouble();
    final h     = g.height.toDouble();
    final tum   = Rect.fromLTWH(0, 0, w, h);
    final kisa  = math.min(w, h);
    // Kart rengi ve tasarımı tanınır kalır; yazılar okunmaz.
    final temel = (kisa * 0.022).clamp(6.0, 34.0);
    final boya  = Paint()..filterQuality = FilterQuality.medium;

    final kayit = ui.PictureRecorder();
    final c = Canvas(kayit, tum);

    if (tamBulanik) {
      // Bulanıklığın kenarı saydamlaşırsa altta orijinal değil nötr bir renk olsun.
      c.drawRect(tum, Paint()..color = const Color(0xFF8B93A1));
      c.saveLayer(tum, Paint()..imageFilter = ui.ImageFilter.blur(
          sigmaX: temel, sigmaY: temel, tileMode: TileMode.clamp));
      c.drawImage(g, Offset.zero, boya);
      c.restore();
      c.drawRect(tum, Paint()..color = const Color(0x14FFFFFF)); // buzlu cam

      final cizgi = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.5, kisa / 480)
        ..color = const Color(0xE6FFFFFF);
      for (final b in isimler) {
        final kutu = b.yerel(padX: b.yukseklik * 0.4, padY: b.yukseklik * 0.28);
        b.icinde(c, () {
          c.clipRRect(kutu);
          b.geriDon(c);
          c.drawImage(g, Offset.zero, boya);
        });
        b.icinde(c, () => c.drawRRect(kutu, cizgi));
      }
    } else {
      c.drawImage(g, Offset.zero, boya);
    }

    // En son: hassas satırlar, her ihtimale karşı çok güçlü bulanıklıkla.
    final perde = Paint()..color = const Color(0x1FFFFFFF);
    for (final b in hassas) {
      final guclu = math.max(temel * 1.4, b.yukseklik * 0.9);
      final kutu  = b.yerel(padX: b.yukseklik * 0.5, padY: b.yukseklik * 0.35);
      b.icinde(c, () {
        c.clipRRect(kutu);
        b.geriDon(c);
        c.saveLayer(tum, Paint()..imageFilter = ui.ImageFilter.blur(
            sigmaX: guclu, sigmaY: guclu, tileMode: TileMode.clamp));
        c.drawImage(g, Offset.zero, boya);
        c.restore();
      });
      b.icinde(c, () => c.drawRRect(kutu, perde));
    }

    final resim = kayit.endRecording();
    try {
      return await resim.toImage(g.width, g.height);
    } finally {
      resim.dispose();
    }
  }

  // ── JPEG ──────────────────────────────────────────────────────────────────

  static Future<Uint8List> _jpeg(ui.Image g) async {
    final veri = await g.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (veri == null) throw StateError('Gizlenen görsel okunamadı');
    final is_ = _JpegIsi(
      TransferableTypedData.fromList(
          [veri.buffer.asUint8List(veri.offsetInBytes, veri.lengthInBytes)]),
      g.width,
      g.height,
    );
    return Isolate.run(() => _jpegKodla(is_));
  }

  static Uint8List _jpegKodla(_JpegIsi is_) {
    final resim = img.Image.fromBytes(
      width: is_.genislik,
      height: is_.yukseklik,
      bytes: is_.veri.materialize(),
      numChannels: 4,
      order: img.ChannelOrder.rgba,
    );
    return img.encodeJpg(resim, quality: _jpegKalite, chroma: img.JpegChroma.yuv420);
  }
}

class _JpegIsi {
  const _JpegIsi(this.veri, this.genislik, this.yukseklik);
  final TransferableTypedData veri;
  final int genislik;
  final int yukseklik;
}

/// OCR'nin bulduğu bir yazı bölgesi; eğik çekilmiş kartlar için açısıyla.
class _Bolge {
  const _Bolge(this.merkez, this.genislik, this.yukseklik, this.aci);

  /// ML Kit köşeleri (sol üstten saat yönünde) varsa eğik dikdörtgen,
  /// yoksa düz kutu.
  factory _Bolge.from(List<math.Point<int>> koseler, Rect kutu) {
    if (koseler.length == 4) {
      final sol = koseler[0], sag = koseler[1], alt = koseler[3];
      final ux = (sag.x - sol.x).toDouble(), uy = (sag.y - sol.y).toDouble();
      final sx = (alt.x - sol.x).toDouble(), sy = (alt.y - sol.y).toDouble();
      final g = math.sqrt(ux * ux + uy * uy);
      final y = math.sqrt(sx * sx + sy * sy);
      if (g >= 1 && y >= 1) {
        var mx = 0.0, my = 0.0;
        for (final k in koseler) {
          mx += k.x;
          my += k.y;
        }
        return _Bolge(Offset(mx / 4, my / 4), g, y, math.atan2(uy, ux));
      }
    }
    return _Bolge(kutu.center, kutu.width, kutu.height, 0);
  }

  /// Aynı satırdaki ardışık kelimeleri tek bölgede birleştirir: ilk kelimenin
  /// sol kenarından son kelimenin sağ kenarına, satırın açısıyla.
  factory _Bolge.birlesik(List<List<math.Point<int>>> koseler, List<Rect> kutular) {
    final kapsayan = kutular.reduce((a, b) => a.expandToInclude(b));
    if (koseler.length == 1) return _Bolge.from(koseler.first, kapsayan);
    final ilk = koseler.first, son = koseler.last;
    if (ilk.length == 4 && son.length == 4) {
      return _Bolge.from([ilk[0], son[1], son[2], ilk[3]], kapsayan);
    }
    return _Bolge.from(const [], kapsayan);
  }

  final Offset merkez;
  final double genislik;
  final double yukseklik;
  final double aci;

  /// Bölgenin kendi (döndürülmüş) koordinatlarında, payla büyütülmüş kutu.
  RRect yerel({required double padX, required double padY}) {
    final r = Rect.fromCenter(
      center: Offset.zero,
      width: genislik + padX * 2,
      height: yukseklik + padY * 2,
    );
    return RRect.fromRectAndRadius(r, Radius.circular(r.height * 0.3));
  }

  /// [ciz]'i bölgenin döndürülmüş koordinat sisteminde çalıştırır.
  void icinde(Canvas c, VoidCallback ciz) {
    c.save();
    c.translate(merkez.dx, merkez.dy);
    c.rotate(aci);
    ciz();
    c.restore();
  }

  /// [icinde] içinde kırpma yaptıktan sonra görsel koordinatlarına döner.
  void geriDon(Canvas c) {
    c.rotate(-aci);
    c.translate(-merkez.dx, -merkez.dy);
  }
}
