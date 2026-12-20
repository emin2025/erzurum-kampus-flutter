// Kod ekranının animasyonunu kare kare PNG olarak kaydeder; referans videoyla
// yan yana karşılaştırmak için. Normal test koşusunda hiçbir şey yapmaz,
// yalnızca klasör verilince çalışır:
//
//   flutter test test/kod_kareleri_test.dart --dart-define=KARE_KLASORU=C:/yol
import 'dart:io';
import 'dart:ui' as ui;

import 'package:erzurum_kampus/giris/ekranlar/giris_ekrani.dart';
import 'package:erzurum_kampus/giris/giris_servisi.dart';
import 'package:erzurum_kampus/giris/giris_tasarimi.dart';
import 'package:erzurum_kampus/giris/kod/kod_ekrani.dart';
import 'package:erzurum_kampus/theme/app_theme.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'kod_ekrani_test.dart' show SahteKodServisi;

const _klasor = String.fromEnvironment('KARE_KLASORU');

Future<void> _yaziTipleriniYukle() async {
  final outfit = FontLoader('Outfit')
    ..addFont(rootBundle.load('assets/fonts/Outfit.ttf'));
  await outfit.load();
  final ikonlar = FontLoader('MaterialIcons')
    ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
  await ikonlar.load();
}

class _Kaydedici {
  _Kaydedici(this.tester, this.anahtar, this.onEk);
  final WidgetTester tester;
  final GlobalKey anahtar;
  final String onEk;
  var _sayac = 0;

  Future<void> kaydet(String ad) async {
    await tester.runAsync(() async {
      final sinir =
          anahtar.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final resim = await sinir.toImage(pixelRatio: 1);
      final veri = await resim.toByteData(format: ui.ImageByteFormat.png);
      File(
        '$_klasor/$onEk${(_sayac++).toString().padLeft(3, '0')}_$ad.png',
      ).writeAsBytesSync(veri!.buffer.asUint8List());
    });
  }

  /// [ms] milisaniye boyunca 50 ms adımlarla ilerler, her [aralik] ms'de bir
  /// kare kaydeder.
  Future<void> oynat(String ad, int ms, {int aralik = 50}) async {
    for (var t = 0; t < ms; t += 50) {
      await tester.pump(const Duration(milliseconds: 50));
      if ((t + 50) % aralik == 0) await kaydet('${ad}_${t + 50}');
    }
  }
}

void main() {
  AdimliIlerleme.sinirli = false;

  Future<void> kareler(
    WidgetTester tester, {
    ThemeMode tema = ThemeMode.light,
    String onEk = '',
    bool kisa = false,
  }) async {
    await tester.runAsync(_yaziTipleriniYukle);
    tester.view.physicalSize = const Size(393, 852) * 3;
    tester.view.devicePixelRatio = 3;
    tester.view.padding = const FakeViewPadding(top: 47 * 3, bottom: 34 * 3);
    addTearDown(tester.view.reset);

    final anahtar = GlobalKey();
    final kod = SahteKodServisi();
    await tester.pumpWidget(
      RepaintBoundary(
        key: anahtar,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: tema,
          home: GirisEkrani(
            servis: GirisServisi(
              auth: MockFirebaseAuth(),
              db: FakeFirebaseFirestore(),
              pushKimligi: () => null,
            ),
            kodServisi: kod,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 3));
    final k = _Kaydedici(tester, anahtar, onEk);

    await tester.enterText(
      find.byKey(const ValueKey('alan-eposta')),
      'ayse@atauni.edu.tr',
    );
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump(const Duration(milliseconds: 400));
    await k.kaydet('giris');
    await tester.tap(find.text('Şifremi unuttum?'));
    await tester.pump();
    // Solma (190 ms) + katlanma, küçülme, kutular.
    await k.oynat('acilis', 1900, aralik: kisa ? 300 : 50);

    final alan = find.byKey(const ValueKey('kod-alani'));
    Future<void> yaz(String metin) async {
      await tester.showKeyboard(alan);
      await tester.enterText(alan, metin);
    }

    for (final m in ['1', '18', '187', '1875', '18759']) {
      await yaz(m);
      await k.oynat('yaz${m.length}', 300, aralik: kisa ? 300 : 50);
    }
    await yaz('187594');
    await k.oynat('kontrol', 2700, aralik: kisa ? 900 : 50);
    await k.oynat('hata', 2400, aralik: kisa ? 600 : 100);

    await yaz('123456');
    await k.oynat('dogru', 2600, aralik: kisa ? 1300 : 100);
    await k.oynat('basari', 1400, aralik: kisa ? 700 : 100);
    await k.oynat('sifre', 800, aralik: kisa ? 800 : 100);
    expect(find.byType(KodEkrani), findsOneWidget);
    expect(kod.denenenler, ['187594', '123456']);
  }

  testWidgets(
    'kod ekranı kareleri',
    (tester) => kareler(tester),
    skip: _klasor.isEmpty,
  );

  testWidgets(
    'kod ekranı kareleri (karanlık)',
    (tester) =>
        kareler(tester, tema: ThemeMode.dark, onEk: 'koyu_', kisa: true),
    skip: _klasor.isEmpty,
  );
}
