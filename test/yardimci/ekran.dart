import 'dart:io';
import 'dart:ui' as ui;

import 'package:erzurum_kampus/theme/app_theme.dart';
import 'package:erzurum_kampus/widgets/kampus_bildirim.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

// Ekran testlerinin ortak kurulumu.
//
// Ekranlar telefondaki yazı tipiyle kurulur: testin kendi yazı tipi her harfi
// kare çizer, olmayan taşmaları gösterir.
//
// KAMPUS_GORSEL_CIKTI=<klasör> verilirse [Ekran.goruntu] ekranın PNG'sini
// oraya yazar; verilmezse hiçbir şey yapmaz.

final _cikti = Platform.environment['KAMPUS_GORSEL_CIKTI'];
bool _fontlarYuklendi = false;

Future<void> _fontYukle(String aile, List<String> yollar) async {
  final yukleyici = FontLoader(aile);
  for (final yol in yollar) {
    final dosya = File(yol);
    if (dosya.existsSync()) {
      yukleyici.addFont(
        Future.value(ByteData.sublistView(dosya.readAsBytesSync())),
      );
    }
  }
  await yukleyici.load();
}

/// Eklentilerin yerel tarafı testte yoktur: reklam ve bildirim çağrıları
/// sessizce boş döner, dosya yolu geçici bir klasörü gösterir.
void eklentileriSustur() {
  final haberci =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final bos = const StandardMethodCodec().encodeSuccessEnvelope(null);
  haberci
    ..setMockMessageHandler(
      'plugins.flutter.io/google_mobile_ads',
      (_) async => bos,
    )
    ..setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => _gecici.path,
    );
}

final Directory _gecici = Directory.systemTemp.createTempSync('kampus_test');

/// Testlerin fotoğraflarını veren yerel sunucu. `/RRGGBB/en/boy.jpg` yolu o
/// renkte, ortasında bir şekil olan bir görsel döner.
class ResimSunucusu {
  ResimSunucusu._(this._sunucu);
  final HttpServer _sunucu;

  static Future<ResimSunucusu> ac() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    HttpOverrides.global = null; // yalnızca bu bilgisayara bağlanılır
    final s = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    s.listen((istek) async {
      final p = istek.uri.pathSegments;
      final renk = p.length == 3 ? int.tryParse(p[0], radix: 16) : null;
      if (renk == null) {
        istek.response.statusCode = 404;
        return istek.response.close();
      }
      final en = int.parse(p[1]), boy = int.parse(p[2].split('.').first);
      final r = img.Image(width: en, height: boy);
      img.ColorRgb8 ton(int fark) => img.ColorRgb8(
        ((renk >> 16 & 255) + fark).clamp(0, 255),
        ((renk >> 8 & 255) + fark).clamp(0, 255),
        ((renk & 255) + fark).clamp(0, 255),
      );
      img.fill(r, color: ton(0));
      img.fillRect(
        r,
        x1: 0,
        y1: boy * 2 ~/ 3,
        x2: en,
        y2: boy,
        color: ton(-28),
      );
      img.fillRect(
        r,
        x1: en ~/ 4,
        y1: boy ~/ 4,
        x2: en * 3 ~/ 4,
        y2: boy * 4 ~/ 5,
        radius: en ~/ 24,
        color: ton(60),
      );
      istek.response.headers
        ..contentType = ContentType('image', 'jpeg')
        ..set('cache-control', 'max-age=3600');
      istek.response.add(img.encodeJpg(r));
      await istek.response.close();
    });
    return ResimSunucusu._(s);
  }

  String url(String renk, [int en = 600, int boy = 450]) =>
      'http://${_sunucu.address.address}:${_sunucu.port}/$renk/$en/$boy.jpg';

  Future<void> kapat() => _sunucu.close(force: true);
}

class Ekran {
  Ekran(this.tester);

  final WidgetTester tester;
  final _cerceve = GlobalKey();
  final gezgin = GlobalKey<NavigatorState>();

  /// [sayfa]yı uygulamanın temasıyla kurar. [boyut] mantıksal pikseldir.
  Future<void> kur(
    Widget sayfa, {
    bool koyu = false,
    Size boyut = const Size(390, 844),
    double yazi = 1,
  }) async {
    if (!_fontlarYuklendi) {
      _fontlarYuklendi = true;
      final sdk =
          Platform.environment['FLUTTER_ROOT'] ??
          File(
            Platform.resolvedExecutable,
          ).parent.parent.parent.parent.parent.parent.path;
      final f = '$sdk/bin/cache/artifacts/material_fonts';
      await tester.runAsync(() async {
        await _fontYukle('Roboto', [
          '$f/roboto-regular.ttf',
          '$f/roboto-medium.ttf',
          '$f/roboto-bold.ttf',
          '$f/roboto-black.ttf',
        ]);
        await _fontYukle('MaterialIcons', ['$f/materialicons-regular.otf']);
        await _fontYukle('Outfit', ['assets/fonts/Outfit.ttf']);
        await _fontYukle('Emoji', ['C:/Windows/Fonts/seguiemj.ttf']);
      });
    }
    tester.view.physicalSize = boyut * 2;
    tester.view.devicePixelRatio = 2;
    tester.platformDispatcher.textScaleFactorTestValue = yazi;
    addTearDown(() {
      tester.view.reset();
      tester.platformDispatcher.clearTextScaleFactorTestValue();
    });
    KampusToast.navigatorKey = gezgin;

    // Düğme temalarının yazı biçiminde aile adı yoktur; verilmezse test
    // yazıyı kutu kutu çizer ve düğmeyi olduğundan geniş gösterir.
    ButtonStyle? dugme(ButtonStyle? s) => s?.copyWith(
      textStyle: WidgetStatePropertyAll(
        s.textStyle?.resolve({})?.copyWith(fontFamily: 'Roboto'),
      ),
    );

    ThemeData tema(ThemeData t) => t.copyWith(
      textButtonTheme: TextButtonThemeData(
        style: dugme(t.textButtonTheme.style),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: dugme(t.outlinedButtonTheme.style),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: dugme(t.elevatedButtonTheme.style),
      ),
      textTheme: t.textTheme.apply(
        fontFamily: 'Roboto',
        fontFamilyFallback: const ['Emoji'],
      ),
      appBarTheme: t.appBarTheme.copyWith(
        titleTextStyle: t.appBarTheme.titleTextStyle?.copyWith(
          fontFamily: 'Roboto',
        ),
      ),
    );
    await tester.pumpWidget(
      RepaintBoundary(
        key: _cerceve,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          navigatorKey: gezgin,
          theme: tema(AppTheme.light),
          darkTheme: tema(AppTheme.dark),
          themeMode: koyu ? ThemeMode.dark : ThemeMode.light,
          home: sayfa,
        ),
      ),
    );
    await bekle();
  }

  /// Akışların ve kısa animasyonların yerleşmesini bekler. (Dönen göstergeler
  /// yüzünden pumpAndSettle bitmeyebilir.)
  Future<void> bekle([int kare = 12]) async {
    for (var i = 0; i < kare; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  /// Fotoğrafların (dosya ya da [ResimSunucusu]) okunup çözülmesini bekler.
  Future<void> resimler([int tur = 8]) async {
    for (var i = 0; i < tur; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await bekle(2);
    }
  }

  Future<void> goruntu(String ad) async {
    if (_cikti == null) return;
    await tester.runAsync(() async {
      final sinir =
          _cerceve.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final resim = await sinir.toImage(pixelRatio: 2);
      final veri = await resim.toByteData(format: ui.ImageByteFormat.png);
      File('$_cikti/$ad.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync(veri!.buffer.asUint8List());
      resim.dispose();
    });
  }

  /// Ekranı kaldırır; bekleyen zamanlayıcılar kapanır.
  Future<void> kapat() async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 16));
  }
}
