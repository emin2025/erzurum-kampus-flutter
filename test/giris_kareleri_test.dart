// Giriş ekranının animasyonunu kare kare PNG olarak kaydeder; referans
// videoyla yan yana karşılaştırmak için kullanılır. Normal test koşusunda
// hiçbir şey yapmaz, yalnızca klasör verilince çalışır:
//
//   flutter test test/giris_kareleri_test.dart --dart-define=KARE_KLASORU=C:/yol
import 'dart:io';
import 'dart:ui' as ui;

import 'package:erzurum_kampus/giris/bilesenler/giris_bilesenleri.dart';
import 'package:erzurum_kampus/giris/ekranlar/giris_ekrani.dart';
import 'package:erzurum_kampus/giris/giris_servisi.dart';
import 'package:erzurum_kampus/giris/giris_tasarimi.dart';
import 'package:erzurum_kampus/theme/app_theme.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _klasor = String.fromEnvironment('KARE_KLASORU');

Future<void> _yaziTipleriniYukle() async {
  final outfit = FontLoader('Outfit')
    ..addFont(rootBundle.load('assets/fonts/Outfit.ttf'));
  await outfit.load();
  final ikonlar = FontLoader('MaterialIcons')
    ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
  await ikonlar.load();
}

GirisServisi _servis() => GirisServisi(
  auth: MockFirebaseAuth(),
  db: FakeFirebaseFirestore(),
  pushKimligi: () => null,
);

class _Kaydedici {
  _Kaydedici(this.tester, this.anahtar, this.onEk);
  final WidgetTester tester;
  final GlobalKey anahtar;
  final String onEk;
  int _t = 0;

  Future<void> kaydet(String ad) async {
    await tester.runAsync(() async {
      final sinir =
          anahtar.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final resim = await sinir.toImage(pixelRatio: 1);
      final veri = await resim.toByteData(format: ui.ImageByteFormat.png);
      File(
        '$_klasor/$onEk$ad.png',
      ).writeAsBytesSync(veri!.buffer.asUint8List());
    });
  }

  /// Zaman çizelgesinde [hedef] milisaniyeye ilerleyip kareyi kaydeder.
  Future<void> an(int hedef, [String? ad]) async {
    await tester.pump(Duration(milliseconds: hedef - _t));
    _t = hedef;
    await kaydet(ad ?? hedef.toString().padLeft(4, '0'));
  }

  void sifirla() => _t = 0;
}

Future<_Kaydedici> _kur(
  WidgetTester tester, {
  required Widget ekran,
  String onEk = '',
  Size boyut = const Size(390, 844),
  double ust = 47,
  double alt = 34,
  ThemeMode tema = ThemeMode.light,
  double yaziOlcegi = 1,
}) async {
  await tester.runAsync(_yaziTipleriniYukle);
  tester.view.physicalSize = boyut * 3;
  tester.view.devicePixelRatio = 3;
  tester.view.padding = FakeViewPadding(top: ust * 3, bottom: alt * 3);
  tester.platformDispatcher.textScaleFactorTestValue = yaziOlcegi;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final anahtar = GlobalKey();
  await tester.pumpWidget(
    RepaintBoundary(
      key: anahtar,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: tema,
        home: ekran,
      ),
    ),
  );
  return _Kaydedici(tester, anahtar, onEk);
}

void main() {
  // Testler büyük zaman adımlarıyla ilerler: kare adımı sınırı kapalı.
  AdimliIlerleme.sinirli = false;

  final atla = _klasor.isEmpty;

  testWidgets('açılış kareleri', (tester) async {
    final k = await _kur(
      tester,
      ekran: GirisEkrani(acilis: true, servis: _servis()),
      onEk: 'acilis_',
    );
    // 1650 sonrası kareler videodaki 3.50, 3.57 … 4.50 sn'ye denk gelir
    // (ms = 1650 + (video − 3.43) × 1100).
    for (final t in [
      0,
      260,
      380,
      480,
      600,
      720,
      900,
      1060,
      1200,
      1350,
      1500,
      1650,
      1727,
      1804,
      1870,
      1947,
      2024,
      2090,
      2167,
      2244,
      2310,
      2387,
      2464,
      2530,
      2607,
      2684,
      2750,
      2827,
      3000,
      3400,
    ]) {
      await k.an(t);
    }
  }, skip: atla);

  testWidgets('giriş ↔ kayıt kareleri', (tester) async {
    final k = await _kur(
      tester,
      ekran: GirisEkrani(servis: _servis()),
      onEk: 'mod_',
    );
    await tester.pump(const Duration(milliseconds: 2000));
    await k.kaydet('giris');
    await tester.tap(
      find.byWidgetPredicate(
        (w) => w is GirisBaglantisi && w.metin == 'Kayıt ol',
      ),
    );
    k.sifirla();
    for (var t = 0; t <= 990; t += 45) {
      await k.an(t, 'ileri_${t.toString().padLeft(4, '0')}');
    }
    await tester.pump(const Duration(milliseconds: 500));
    await k.kaydet('kayit');
    await tester.tap(find.text('Geri'));
    k.sifirla();
    for (var t = 0; t <= 990; t += 45) {
      await k.an(t, 'geri_${t.toString().padLeft(4, '0')}');
    }
  }, skip: atla);

  testWidgets('klavye, karanlık mod, küçük ekran, büyük yazı', (tester) async {
    var k = await _kur(
      tester,
      ekran: GirisEkrani(servis: _servis()),
      onEk: 'durum_',
    );
    await tester.pump(const Duration(seconds: 2));
    tester.view.viewInsets = const FakeViewPadding(bottom: 320 * 3);
    // Klavye animasyonu bir sonraki karede başlar; ilk tik süreyi sıfırlar.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 400));
    await k.kaydet('klavye');
    tester.view.resetViewInsets();
    await tester.pump(const Duration(milliseconds: 400));

    k = await _kur(
      tester,
      ekran: GirisEkrani(servis: _servis(), mod: GirisModu.kayit),
      onEk: 'durum_',
      tema: ThemeMode.dark,
    );
    await tester.pump(const Duration(seconds: 2));
    await k.kaydet('karanlik_kayit');

    k = await _kur(
      tester,
      ekran: GirisEkrani(servis: _servis()),
      onEk: 'durum_',
      boyut: const Size(360, 640),
      ust: 24,
      alt: 0,
    );
    await tester.pump(const Duration(seconds: 2));
    await k.kaydet('kucuk_ekran');

    k = await _kur(
      tester,
      ekran: GirisEkrani(servis: _servis(), mod: GirisModu.kayit),
      onEk: 'durum_',
      yaziOlcegi: 1.3,
    );
    await tester.pump(const Duration(seconds: 2));
    await k.kaydet('buyuk_yazi_kayit');
  }, skip: atla);
}
