import 'package:erzurum_kampus/core/sayfa_yonlendirici.dart';
import 'package:erzurum_kampus/giris/ekranlar/giris_ekrani.dart';
import 'package:erzurum_kampus/giris/giris_servisi.dart';
import 'package:erzurum_kampus/giris/giris_tasarimi.dart';
import 'package:erzurum_kampus/theme/app_theme.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Uygulama kapalıyken dokunulan bildirim/bağlantının sayfası açılış
/// animasyonunda kaybolmamalı ve akışın üstünde yalnızca bir kez açılmalı.
void main() {
  AdimliIlerleme.sinirli = false;

  Future<GlobalKey<NavigatorState>> kur(
    WidgetTester tester, {
    required bool oturum,
  }) async {
    final anahtar = GlobalKey<NavigatorState>();
    SayfaYonlendirici.navigatorKey = anahtar;
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: anahtar,
        theme: AppTheme.light,
        home: GirisEkrani(
          acilis: true,
          servis: GirisServisi(
            auth: MockFirebaseAuth(
              signedIn: oturum,
              mockUser: MockUser(uid: 'u', isEmailVerified: true),
            ),
            db: FakeFirebaseFirestore(),
            pushKimligi: () => 'p',
          ),
          akisEkrani: (_) => const Scaffold(body: Text('AKIŞ')),
        ),
      ),
    );
    return anahtar;
  }

  void sohbetiAc() => SayfaYonlendirici.ac(
    (nav) => nav.push(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('SOHBET')),
      ),
    ),
  );

  Future<void> bekle(WidgetTester tester, int ms) async {
    for (var i = 0; i < ms ~/ 20; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  for (final ms in [0, 100, 800, 1200, 1400, 1560, 2600]) {
    testWidgets('açılışın $ms. ms\'sinde gelen istek kaybolmaz', (
      tester,
    ) async {
      final nav = await kur(tester, oturum: true);
      await bekle(tester, ms);
      sohbetiAc();
      await bekle(tester, 3000);
      expect(find.text('SOHBET'), findsOneWidget);

      // Geri dönünce açılış değil, akış karşılar.
      nav.currentState!.pop();
      await bekle(tester, 1000);
      expect(find.text('SOHBET'), findsNothing);
      expect(find.text('AKIŞ'), findsOneWidget);
      expect(nav.currentState!.canPop(), isFalse);
    });
  }

  testWidgets('uygulama çizilmeden gelen istek de saklanır', (tester) async {
    SayfaYonlendirici.navigatorKey = GlobalKey<NavigatorState>();
    sohbetiAc();
    await kur(tester, oturum: true);
    await bekle(tester, 3000);
    expect(find.text('SOHBET'), findsOneWidget);
  });

  testWidgets('oturum kapalıyken sayfa giriş ekranının üstüne açılmaz', (
    tester,
  ) async {
    await kur(tester, oturum: false);
    sohbetiAc();
    await bekle(tester, 4000);
    expect(find.text('SOHBET'), findsNothing);
    expect(find.text('Tekrar hoş geldin'), findsOneWidget);
    // Bekleyen istek sonraki teste kalmasın.
    SayfaYonlendirici.ac((_) {});
  });
}
