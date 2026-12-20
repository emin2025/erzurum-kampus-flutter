import 'package:erzurum_kampus/giris/bilesenler/giris_bilesenleri.dart';
import 'package:erzurum_kampus/giris/ekranlar/giris_ekrani.dart';
import 'package:erzurum_kampus/giris/giris_servisi.dart';
import 'package:erzurum_kampus/giris/giris_tasarimi.dart';
import 'package:erzurum_kampus/theme/app_theme.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _akis = 'AKIŞ EKRANI';

Future<void> _ac(
  WidgetTester tester, {
  required GirisServisi servis,
  GirisModu mod = GirisModu.giris,
  bool acilis = false,
}) async {
  tester.view.physicalSize = const Size(390, 844) * 3;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: GirisEkrani(
        servis: servis,
        mod: mod,
        acilis: acilis,
        akisEkrani: (_) => const Scaffold(body: Text(_akis)),
      ),
    ),
  );
  await tester.pump(const Duration(seconds: 3));
}

GirisServisi _servis(MockFirebaseAuth auth, [FakeFirebaseFirestore? db]) =>
    GirisServisi(
      auth: auth,
      db: db ?? FakeFirebaseFirestore(),
      // Boş kimlik 5 sn bekletip yeniden dener; testte bekleyen sayaç kalmasın.
      pushKimligi: () => 'test-push',
    );

Finder _alan(String ad) => find.byKey(ValueKey('alan-$ad'));

Future<void> _gonder(WidgetTester tester) async {
  await tester.ensureVisible(find.byType(GirisButonu));
  await tester.pump();
  await tester.tap(find.byType(GirisButonu));
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  // Testler büyük zaman adımlarıyla ilerler: kare adımı sınırı kapalı.
  AdimliIlerleme.sinirli = false;

  testWidgets('giriş modu açılır, boş gönderimde alanlar uyarır', (
    tester,
  ) async {
    await _ac(tester, servis: _servis(MockFirebaseAuth()));

    expect(find.text('Tekrar hoş geldin'), findsOneWidget);
    expect(_alan('eposta'), findsOneWidget);
    expect(_alan('sifre'), findsOneWidget);

    await _gonder(tester);

    expect(find.text('E-posta adresini yaz.'), findsOneWidget);
    expect(find.text('Şifreni yaz.'), findsOneWidget);
    // Giriş modunda kayıt alanlarının denetimi çalışmaz.
    expect(find.text('Adını ve soyadını yaz.'), findsNothing);
  });

  testWidgets('kayıt ol bağlantısı kayıt formuna, geri dönüş girişe götürür', (
    tester,
  ) async {
    await _ac(tester, servis: _servis(MockFirebaseAuth()));

    await tester.tap(
      find.byWidgetPredicate(
        (w) => w is GirisBaglantisi && w.metin == 'Kayıt ol',
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('başlangıç'), findsOneWidget);
    await _gonder(tester);
    expect(find.text('Adını ve soyadını yaz.'), findsOneWidget);
    expect(find.text('Bir şifre belirle.'), findsOneWidget);
    expect(find.text('Şifreni bir kez daha yaz.'), findsOneWidget);

    await tester.ensureVisible(find.text('Geri'));
    await tester.tap(find.text('Geri'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    // Mod değişince önceki modun hata yazıları kalmaz.
    expect(find.text('Adını ve soyadını yaz.'), findsNothing);
    expect(find.text('Tekrar hoş geldin'), findsOneWidget);
  });

  testWidgets('açılış ve giriş ↔ kayıt geçişi formu baştan kurmaz', (
    tester,
  ) async {
    // Yığındaki katmanlar eklenip çıkarken beyaz sayfa (form) yeniden
    // kurulursa cihazda tek kare ~40 ms tutar; sayfanın kaydırma alanı
    // baştan sona aynı nesne kalmalı.
    tester.view.physicalSize = const Size(390, 844) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: GirisEkrani(
          servis: _servis(MockFirebaseAuth()),
          acilis: true,
          akisEkrani: (_) => const Scaffold(body: Text(_akis)),
        ),
      ),
    );
    ScrollableState kaydirma() => tester.state<ScrollableState>(
      find
          .descendant(
            of: find.byType(SingleChildScrollView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    final ilk = kaydirma();
    var t = 0;
    for (final ms in [20, 40, 80, 160, 900, 1700, 2100, 2500, 2900, 3000, 3600]) {
      await tester.pump(Duration(milliseconds: ms - t));
      t = ms;
      expect(identical(kaydirma(), ilk), isTrue, reason: 'açılış $ms ms');
    }

    await tester.tap(
      find.byWidgetPredicate(
        (w) => w is GirisBaglantisi && w.metin == 'Kayıt ol',
      ),
    );
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 80));
      expect(identical(kaydirma(), ilk), isTrue, reason: 'kayda geçiş $i');
    }
    await tester.ensureVisible(find.text('Geri'));
    await tester.tap(find.text('Geri'));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 80));
      expect(identical(kaydirma(), ilk), isTrue, reason: 'girişe dönüş $i');
    }
    expect(find.text('Tekrar hoş geldin'), findsOneWidget);
  });

  testWidgets('doğrulanmış hesapla giriş akışa geçer', (tester) async {
    final auth = MockFirebaseAuth(
      mockUser: MockUser(uid: 'u1', email: 'a@b.com', isEmailVerified: true),
    );
    await _ac(tester, servis: _servis(auth));

    await tester.enterText(_alan('eposta'), 'a@b.com');
    await tester.enterText(_alan('sifre'), 'gizli123');
    await _gonder(tester);

    expect(find.text(_akis), findsOneWidget);
    expect(auth.currentUser?.uid, 'u1');
  });

  testWidgets('doğrulanmamış hesap içeri alınmaz, uyarı çıkar', (tester) async {
    final auth = MockFirebaseAuth(
      mockUser: MockUser(uid: 'u1', email: 'a@b.com', isEmailVerified: false),
    );
    await _ac(tester, servis: _servis(auth));
    expect(find.text('E-postanı doğrula'), findsNothing);

    await tester.enterText(_alan('eposta'), 'a@b.com');
    await tester.enterText(_alan('sifre'), 'gizli123');
    await _gonder(tester);

    expect(find.text(_akis), findsNothing);
    expect(find.text('E-postanı doğrula'), findsOneWidget);
    expect(auth.currentUser, isNull);
  });

  testWidgets('kayıt: sözleşme onaysız gönderilmez, onaylıysa hesap açılır', (
    tester,
  ) async {
    final auth = MockFirebaseAuth(verifyEmailAutomatically: false);
    final db = FakeFirebaseFirestore();
    await _ac(tester, servis: _servis(auth, db), mod: GirisModu.kayit);

    await tester.enterText(_alan('adsoyad'), 'ayşe yılmaz');
    await tester.enterText(_alan('eposta'), 'ayse@atauni.edu.tr');
    await tester.enterText(_alan('sifre'), 'gizli123');
    await tester.enterText(_alan('sifre2'), 'gizli123');

    await _gonder(tester);
    expect((await db.collection('users').get()).docs, isEmpty);

    final kutu = find.descendant(
      of: find.byType(SozlesmeOnayi),
      matching: find.byType(InkResponse),
    );
    await tester.ensureVisible(kutu);
    await tester.tap(kutu);
    await tester.pump();
    await _gonder(tester);

    final belgeler = (await db.collection('users').get()).docs;
    expect(belgeler, hasLength(1));
    expect(belgeler.single.data()['tamAd'], 'Ayşe Yılmaz');
    expect(auth.currentUser, isNull);
    // Kayıttan sonra giriş moduna dönülür ve doğrulama uyarısı görünür.
    expect(find.text('Tekrar hoş geldin'), findsOneWidget);
    expect(find.text('E-postanı doğrula'), findsOneWidget);
  });

  testWidgets('açılışta geçerli oturum varsa doğrudan akışa geçilir', (
    tester,
  ) async {
    final auth = MockFirebaseAuth(
      signedIn: true,
      mockUser: MockUser(uid: 'u1', email: 'a@b.com', isEmailVerified: true),
    );
    await _ac(tester, servis: _servis(auth), acilis: true);
    // Logo toplanınca (1.6 sn) akış sayfası itilir; geçişi bitir.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text(_akis), findsOneWidget);
    expect(find.text('Tekrar hoş geldin'), findsNothing);
  });
}
