import 'package:erzurum_kampus/giris/bilesenler/giris_bilesenleri.dart';
import 'package:erzurum_kampus/giris/ekranlar/giris_ekrani.dart';
import 'package:erzurum_kampus/giris/giris_servisi.dart';
import 'package:erzurum_kampus/giris/giris_tasarimi.dart';
import 'package:erzurum_kampus/giris/kod/kod_ekrani.dart';
import 'package:erzurum_kampus/giris/kod/kod_servisi.dart';
import 'package:erzurum_kampus/theme/app_theme.dart';
import 'package:erzurum_kampus/widgets/kampus_toast.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Sunucuya gitmeyen kod servisi.
class SahteKodServisi extends KodServisi {
  SahteKodServisi({this.dogruKod = '123456', this.gonderHatasi});

  final String dogruKod;
  KodHatasi? gonderHatasi;
  final gonderilenler = <(String, KodAmaci)>[];
  final denenenler = <String>[];
  String? kaydedilenSifre;

  @override
  Future<int> gonder(String eposta, KodAmaci amac) async {
    if (gonderHatasi case final h?) throw h;
    gonderilenler.add((eposta, amac));
    return 30;
  }

  @override
  Future<KodKontrolu> kontrolEt(
    String eposta,
    KodAmaci amac,
    String kod,
  ) async {
    denenenler.add(kod);
    final dogru = kod == dogruKod;
    return KodKontrolu(dogru: dogru, kalan: dogru ? null : 4);
  }

  @override
  Future<void> sifreyiYenile(
    String eposta,
    String kod,
    String yeniSifre,
  ) async {
    if (kod != dogruKod) {
      throw const KodHatasi(KodHatasiTuru.yanlis);
    }
    kaydedilenSifre = yeniSifre;
  }
}

const _akis = 'AKIŞ EKRANI';
final _kodAlani = find.byKey(const ValueKey('kod-alani'));

void _ekran(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 844) * 3;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

Future<void> _bekle(WidgetTester tester, int ms) async {
  // Saat olay zamanlarıyla çalışır: küçük adımlarla ilerlet.
  for (var t = 0; t < ms; t += 50) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _kodYaz(WidgetTester tester, String kod) async {
  await tester.showKeyboard(_kodAlani);
  await tester.enterText(_kodAlani, kod);
  await tester.pump();
}

void main() {
  AdimliIlerleme.sinirli = false;

  testWidgets('yanlış kod silinir, doğru kodla doğrulanır', (tester) async {
    _ekran(tester);
    final servis = SahteKodServisi();
    String? bitenSifre = 'bitmedi';
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: KodEkrani(
          eposta: 'ayse@atauni.edu.tr',
          amac: KodAmaci.dogrulama,
          servis: servis,
          bitince: (s) async => bitenSifre = s,
        ),
      ),
    );
    await _bekle(tester, 1600);
    expect(find.text('E-postanı kontrol et'), findsOneWidget);
    expect(find.text('ayse@atauni.edu.tr'), findsOneWidget);
    expect(find.text('Kodu tekrar gönder (29 sn)'), findsOneWidget);

    await _kodYaz(tester, '111111');
    await _bekle(tester, 600);
    expect(find.text('Kodun kontrol ediliyor'), findsOneWidget);
    expect(servis.denenenler, ['111111']);

    // Halka en az bir tur döner, sonra kutular açılır ve rakamlar silinir.
    await _bekle(tester, 2000);
    expect(find.text('Tekrar deneyelim'), findsOneWidget);
    expect(find.text('Bu kod doğru değil.'), findsOneWidget);
    await _bekle(tester, 1400);
    final alan = tester.widget<TextField>(_kodAlani);
    expect(alan.controller!.text, isEmpty);

    // İlk yeni rakamla başlık geri döner.
    await _kodYaz(tester, '1');
    await _bekle(tester, 400);
    expect(find.text('E-postanı kontrol et'), findsOneWidget);

    await _kodYaz(tester, '123456');
    await _bekle(tester, 2600);
    expect(servis.denenenler, ['111111', '123456']);
    expect(find.text('Doğrulandın'), findsOneWidget);
    expect(find.text('E-posta adresin onaylandı.'), findsOneWidget);

    await _bekle(tester, 1200);
    await tester.tap(find.text('Devam et'));
    await tester.pump();
    expect(bitenSifre, isNull);
  });

  testWidgets('şifre yenileme: doğru koddan sonra yeni şifre kaydedilir', (
    tester,
  ) async {
    _ekran(tester);
    final servis = SahteKodServisi(dogruKod: '654321');
    String? bitenSifre;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: KodEkrani(
          eposta: 'ayse@atauni.edu.tr',
          amac: KodAmaci.sifre,
          servis: servis,
          bitince: (s) async => bitenSifre = s,
        ),
      ),
    );
    await _bekle(tester, 1600);
    await _kodYaz(tester, '654321');
    await _bekle(tester, 2600);
    expect(find.text('Kod doğru'), findsOneWidget);

    await _bekle(tester, 1800);
    expect(find.text('Yeni şifreni belirle'), findsOneWidget);
    final yeni = find.byKey(const ValueKey('alan-yeni-sifre'));
    final yeni2 = find.byKey(const ValueKey('alan-yeni-sifre2'));
    expect(yeni, findsOneWidget);

    // Kısa ve uyuşmayan şifre kaydedilmez.
    await tester.enterText(yeni, '123');
    await tester.enterText(yeni2, '456');
    await tester.tap(find.byType(GirisButonu));
    await tester.pump();
    expect(find.text('En az 6 karakter olmalı.'), findsOneWidget);
    expect(find.text('Şifreler aynı değil.'), findsOneWidget);
    expect(servis.kaydedilenSifre, isNull);

    await tester.enterText(yeni, 'yeniSifre1');
    await tester.enterText(yeni2, 'yeniSifre1');
    await tester.tap(find.byType(GirisButonu));
    await tester.pump();
    await tester.pump();
    expect(servis.kaydedilenSifre, 'yeniSifre1');
    expect(bitenSifre, 'yeniSifre1');
  });

  testWidgets('şifremi unuttum: kod ekranı açılır, geri dönülebilir', (
    tester,
  ) async {
    _ekran(tester);
    final kod = SahteKodServisi();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: GirisEkrani(
          servis: GirisServisi(
            auth: MockFirebaseAuth(),
            db: FakeFirebaseFirestore(),
            pushKimligi: () => 'test-push',
          ),
          kodServisi: kod,
          akisEkrani: (_) => const Scaffold(body: Text(_akis)),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 3));

    // E-posta yazılmadan kod istenmez.
    await tester.tap(find.text('Şifremi unuttum?'));
    await tester.pump();
    expect(kod.gonderilenler, isEmpty);
    await tester.pump(const Duration(seconds: 5));

    await tester.enterText(
      find.byKey(const ValueKey('alan-eposta')),
      'ayse@atauni.edu.tr',
    );
    await tester.tap(find.text('Şifremi unuttum?'));
    await _bekle(tester, 2000);
    expect(kod.gonderilenler, [('ayse@atauni.edu.tr', KodAmaci.sifre)]);
    expect(find.byType(KodEkrani), findsOneWidget);
    expect(find.text('E-postanı kontrol et'), findsOneWidget);

    await tester.tap(find.text('Geri'));
    await _bekle(tester, 600);
    expect(find.byType(KodEkrani), findsNothing);
    expect(find.text('Tekrar hoş geldin'), findsOneWidget);
  });

  testWidgets('şifremi unuttum: kayıtlı olmayan adreste kod ekranı açılmaz', (
    tester,
  ) async {
    _ekran(tester);
    final kod = SahteKodServisi(
      gonderHatasi: const KodHatasi(KodHatasiTuru.hesapYok),
    );
    final anahtar = GlobalKey<NavigatorState>();
    KampusToast.navigatorKey = anahtar;
    addTearDown(() => KampusToast.navigatorKey = null);
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: anahtar,
        theme: AppTheme.light,
        home: GirisEkrani(
          servis: GirisServisi(
            auth: MockFirebaseAuth(),
            db: FakeFirebaseFirestore(),
            pushKimligi: () => 'test-push',
          ),
          kodServisi: kod,
          akisEkrani: (_) => const Scaffold(body: Text(_akis)),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 3));

    await tester.enterText(
      find.byKey(const ValueKey('alan-eposta')),
      'kimse@atauni.edu.tr',
    );
    await tester.tap(find.text('Şifremi unuttum?'));
    await _bekle(tester, 1000);
    expect(find.byType(KodEkrani), findsNothing);
    expect(find.text('Hesap bulunamadı'), findsOneWidget);
    expect(find.text('Tekrar hoş geldin'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
  });

  test('sunucunun "hesap yok" cevabı doğru çevrilir', () {
    expect(
      KodServisi.cevir('failed-precondition', {'neden': 'hesapYok'}).tur,
      KodHatasiTuru.hesapYok,
    );
    // Süre dolması sunucunun notuyla, bağlantı zaman aşımı notsuz gelir.
    expect(
      KodServisi.cevir('deadline-exceeded', {'neden': 'sure'}).tur,
      KodHatasiTuru.sureDoldu,
    );
    expect(
      KodServisi.cevir('deadline-exceeded', null).tur,
      KodHatasiTuru.ulasilamiyor,
    );
    // Başka bir ön koşul hatası eski yönteme düşürür.
    expect(
      KodServisi.cevir('failed-precondition', null).tur,
      KodHatasiTuru.ulasilamiyor,
    );
  });

  testWidgets('kayıt: kod doğrulanınca oturum açılır ve akışa geçilir', (
    tester,
  ) async {
    _ekran(tester);
    final kod = SahteKodServisi();
    final auth = MockFirebaseAuth();
    final db = FakeFirebaseFirestore();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: GirisEkrani(
          servis: GirisServisi(
            auth: auth,
            db: db,
            pushKimligi: () => 'test-push',
          ),
          kodServisi: kod,
          mod: GirisModu.kayit,
          akisEkrani: (_) => const Scaffold(body: Text(_akis)),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 3));

    Finder alan(String ad) => find.byKey(ValueKey('alan-$ad'));
    await tester.enterText(alan('adsoyad'), 'ayşe yılmaz');
    await tester.enterText(alan('eposta'), 'ayse@atauni.edu.tr');
    await tester.enterText(alan('sifre'), 'gizli123');
    await tester.enterText(alan('sifre2'), 'gizli123');
    final kutu = find.descendant(
      of: find.byType(SozlesmeOnayi),
      matching: find.byType(InkResponse),
    );
    await tester.ensureVisible(kutu);
    await tester.tap(kutu);
    await tester.pump();
    await tester.ensureVisible(find.byType(GirisButonu));
    await tester.pump();
    await tester.tap(find.byType(GirisButonu));
    await _bekle(tester, 2000);

    expect((await db.collection('users').get()).docs, hasLength(1));
    expect(kod.gonderilenler, [('ayse@atauni.edu.tr', KodAmaci.dogrulama)]);
    expect(find.byType(KodEkrani), findsOneWidget);

    await _kodYaz(tester, '123456');
    await _bekle(tester, 3800);
    expect(find.text('Doğrulandın'), findsOneWidget);
    await tester.tap(find.text('Devam et'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text(_akis), findsOneWidget);
    expect(auth.currentUser?.email, 'ayse@atauni.edu.tr');
  });

  testWidgets('kod akışına ulaşılamazsa kayıt eski bağlantıyla sürer', (
    tester,
  ) async {
    _ekran(tester);
    final kod = SahteKodServisi(
      gonderHatasi: const KodHatasi(KodHatasiTuru.ulasilamiyor),
    );
    final auth = MockFirebaseAuth(verifyEmailAutomatically: false);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: GirisEkrani(
          servis: GirisServisi(
            auth: auth,
            db: FakeFirebaseFirestore(),
            pushKimligi: () => 'test-push',
          ),
          kodServisi: kod,
          mod: GirisModu.kayit,
          akisEkrani: (_) => const Scaffold(body: Text(_akis)),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 3));
    Finder alan(String ad) => find.byKey(ValueKey('alan-$ad'));
    await tester.enterText(alan('adsoyad'), 'ayşe yılmaz');
    await tester.enterText(alan('eposta'), 'ayse@atauni.edu.tr');
    await tester.enterText(alan('sifre'), 'gizli123');
    await tester.enterText(alan('sifre2'), 'gizli123');
    final kutu = find.descendant(
      of: find.byType(SozlesmeOnayi),
      matching: find.byType(InkResponse),
    );
    await tester.ensureVisible(kutu);
    await tester.tap(kutu);
    await tester.pump();
    await tester.ensureVisible(find.byType(GirisButonu));
    await tester.pump();
    await tester.tap(find.byType(GirisButonu));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(find.byType(KodEkrani), findsNothing);
    expect(find.text('Tekrar hoş geldin'), findsOneWidget);
    expect(find.text('E-postanı doğrula'), findsOneWidget);
    expect(auth.currentUser, isNull);
    await tester.pump(const Duration(seconds: 6));
  });
}
