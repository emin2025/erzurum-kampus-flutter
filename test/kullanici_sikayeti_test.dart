import 'package:erzurum_kampus/core/yonetici.dart';
import 'package:erzurum_kampus/widgets/kampus_bildirim.dart';
import 'package:erzurum_kampus/widgets/kullanici_sikayeti.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late FakeFirebaseFirestore db;
  late MockFirebaseAuth auth;
  late GlobalKey<NavigatorState> gezgin;

  setUp(() {
    db = FakeFirebaseFirestore();
    auth = MockFirebaseAuth(signedIn: true, mockUser: MockUser(uid: 'ben'));
    gezgin = GlobalKey<NavigatorState>();
    KampusToast.navigatorKey = gezgin;
  });

  tearDown(() => KampusToast.navigatorKey = null);

  Future<void> uygulama(WidgetTester tester, String hedef) async {
    await tester.pumpWidget(MaterialApp(
      navigatorKey: gezgin,
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: ElevatedButton(
              onPressed: () => KullaniciSikayeti.bildir(
                context,
                hedefUid: hedef,
                sohbetId: 'ben_o',
                db: db,
                auth: auth,
              ),
              child: const Text('Şikâyet'),
            ),
          ),
        ),
      ),
    ));
  }

  Future<void> sikayetEt(WidgetTester tester) async {
    await tester.tap(find.text('Şikâyet'));
    await tester.pump(const Duration(milliseconds: 400));
    // Kullanıcıya özel sebepler görünür (ilan sebepleri değil).
    expect(find.text('Taciz / Rahatsız Etme'), findsOneWidget);
    expect(find.text('Telif Hakkı İhlali'), findsNothing);
    await tester.tap(find.text('Dolandırıcılık'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Ön ödeme / kapora istedi'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Şikâyet Et'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
  }

  Future<void> bildirimiKapat(WidgetTester tester) async {
    KampusToast.kapat();
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('sohbetten şikâyet sohbet kimliğiyle kaydedilir', (tester) async {
    await uygulama(tester, 'o');
    await sikayetEt(tester);

    final kayitlar = await db.collection(KullaniciSikayeti.koleksiyon).get();
    expect(kayitlar.docs, hasLength(1));
    final k = kayitlar.docs.single.data();
    expect(k['reportedUserId'], 'o');
    expect(k['reporterUserId'], 'ben');
    expect(k['chatId'], 'ben_o');
    expect(k['kaynak'], 'sohbet');
    expect(k['targetType'], 'user');
    expect(k['mainCategory'], 'Dolandırıcılık');
    expect(k['subCategory'], 'Ön ödeme / kapora istedi');
    expect(k['status'], 'Bekliyor');
    expect(find.text('Bildirimin bize ulaştı'), findsOneWidget);
    await bildirimiKapat(tester);
  });

  testWidgets('aynı kişi ikinci kez bildirilmez', (tester) async {
    await db.collection(KullaniciSikayeti.koleksiyon).add({
      'reportedUserId': 'o',
      'reporterUserId': 'ben',
    });
    await uygulama(tester, 'o');
    await sikayetEt(tester);

    final kayitlar = await db.collection(KullaniciSikayeti.koleksiyon).get();
    expect(kayitlar.docs, hasLength(1));
    expect(find.text('Bu kişiyi zaten bildirmişsin'), findsOneWidget);
    await bildirimiKapat(tester);
  });

  testWidgets('Kampüs ekibinin hesabı şikâyet edilemez', (tester) async {
    await uygulama(tester, Yonetici.uid);
    await tester.tap(find.text('Şikâyet'));
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Dolandırıcılık'), findsNothing);
    expect(find.text('Bu hesap Kampüs ekibine ait'), findsOneWidget);
    expect((await db.collection(KullaniciSikayeti.koleksiyon).get()).docs, isEmpty);
    await bildirimiKapat(tester);
  });
}
