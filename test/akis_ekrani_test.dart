import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:erzurum_kampus/screens/PostCacheService.dart';
import 'package:erzurum_kampus/screens/PostCard.dart';
import 'package:erzurum_kampus/screens/PostDetailScreenState.dart';
import 'package:erzurum_kampus/screens/feed_screen.dart';
import 'package:erzurum_kampus/screens/options_side_menu.dart';
import 'package:erzurum_kampus/services/ilan_olaylari.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'yardimci/ekran.dart';

void main() {
  late ResimSunucusu resim;
  late FakeFirebaseFirestore db;
  late MockFirebaseAuth auth;
  final simdi = DateTime.now();

  setUpAll(() async => resim = await ResimSunucusu.ac());
  tearDownAll(() => resim.kapat());

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    eklentileriSustur();
    db = FakeFirebaseFirestore();
    PostCacheService.instance
      ..clearAll()
      ..testDb = db;
    auth = MockFirebaseAuth(
      signedIn: true,
      mockUser: MockUser(
        uid: 'ali',
        email: 'ali.kaya@ornek.edu.tr',
        providerData: [],
      ),
    );
    await db.doc('users/ali').set({
      'ad': 'ali',
      'soyad': 'KAYA',
      'profilResmiUrl': resim.url('4F6BD8', 200, 200),
    });
    await db.doc('users/bora').set({
      'ad': 'BORA',
      'soyad': 'şimşek',
      'profilResmiUrl': resim.url('C2703D', 200, 200),
    });
    await db.doc('users/ece').set({
      'ad': 'Ece Nur',
      'soyad': 'Demirkan Yıldızoğlu',
      'profilResmiUrl': 'yok',
    });
  });

  tearDown(() => PostCacheService.instance.testDb = null);

  Future<void> ilan(
    String id, {
    String tur = 'İkinci El Eşya',
    String kim = 'bora',
    String fiyat = '1500',
    String aciklama = 'Az kullanılmış kulaklık, kutusu duruyor.',
    int dakikaOnce = 5,
    Map<String, Object?> ek = const {},
  }) => db.doc('Posts/$id').set({
    'documentId': id,
    'userId': kim,
    'paylasimTuru': tur,
    'kategori': 'Elektronik',
    'altKategori': 'Kulaklık / Hoparlör',
    'konum': 'ETÜ Kütüphane',
    'fiyat': fiyat,
    'aciklama': aciklama,
    'esyaDurumu': 'İyi',
    'hedefKitle': 'Herkes',
    'universite': 'Erzurum Teknik Üniversitesi',
    'etiketler': ['kulaklık'],
    'resimler': [resim.url('5B7DB1'), resim.url('B15B7D')],
    'videolar': <String>[],
    'video_resim': <String>[],
    'tarih': Timestamp.fromDate(simdi.subtract(Duration(minutes: dakikaOnce))),
    ...ek,
  });

  Future<void> dolu() async {
    await ilan('p1');
    await ilan(
      'p2',
      kim: 'ece',
      fiyat: '1250000',
      aciklama:
          'Çalışma masası ve sandalyesi birlikte. Masa 120 cm, üzerinde küçük '
          'çizikler var ama gayet sağlam. Taşıma alıcıya ait, kampüse yakınım; '
          'fiyatta küçük pazarlık olur. İster ayrı ayrı da verebilirim.',
      dakikaOnce: 180,
      ek: {
        'kategori': 'Ev / Yaşam',
        'altKategori': 'Mobilya',
        'esyaDurumu': 'Orta',
        'resimler': [resim.url('8D6E4A', 450, 700)],
      },
    );
    await ilan('p3', kim: 'ali', dakikaOnce: 60 * 30, fiyat: '80');
  }

  Future<Ekran> akis(
    WidgetTester tester, {
    bool koyu = false,
    Size boyut = const Size(390, 844),
    double yazi = 1,
  }) async {
    final e = Ekran(tester);
    await e.kur(
      FeedScreen(db: db, auth: auth),
      koyu: koyu,
      boyut: boyut,
      yazi: yazi,
    );
    await e.resimler();
    return e;
  }

  for (final koyu in [false, true]) {
    final ek = koyu ? '_koyu' : '';
    testWidgets('akış ilanları gösterir$ek', (tester) async {
      await dolu();
      final e = await akis(tester, koyu: koyu);
      expect(find.byType(PostCard), findsWidgets);
      expect(find.text('1.500 ₺'), findsWidgets);
      await e.goruntu('akis$ek');
      await tester.drag(find.byType(PostCard).first, const Offset(0, -620));
      await e.resimler();
      await e.goruntu('akis_2$ek');
      await e.kapat();
    });

    testWidgets('ilan ayrıntısı$ek', (tester) async {
      await dolu();
      final e = Ekran(tester);
      await e.kur(
        PostDetailScreen(postId: 'p2', currentUserId: 'ali', db: db),
        koyu: koyu,
      );
      await e.resimler();
      expect(find.textContaining('1.250.000 ₺'), findsWidgets);
      await e.goruntu('detay$ek');
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -700));
      await e.resimler(3);
      await e.goruntu('detay_2$ek');
      await e.kapat();
    });

    testWidgets('menü$ek', (tester) async {
      final e = Ekran(tester);
      await e.kur(
        Builder(
          builder: (c) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => showOptionsSideMenu(
                  c,
                  okunmamis: 12,
                  kullanici: auth.currentUser,
                ),
                child: const Text('aç'),
              ),
            ),
          ),
        ),
        koyu: koyu,
      );
      await tester.tap(find.text('aç'));
      await e.resimler();
      expect(find.text('Ali Kaya'), findsOneWidget);
      await e.goruntu('menu$ek');
      await e.kapat();
    });
  }

  testWidgets('akış boşken ilan vermeye çağırır', (tester) async {
    final e = await akis(tester);
    await e.goruntu('akis_bos');
    expect(find.byType(PostCard), findsNothing);
    await e.kapat();
  });

  testWidgets('kayıp eşya ve bağış sekmeleri', (tester) async {
    await ilan(
      'k1',
      tur: 'Kayıp Eşya',
      fiyat: '-',
      aciklama: 'Yemekhanede siyah bir cüzdan buldum, güvenliğe bıraktım.',
      ek: {
        'kayipTuru': 'buldum',
        'kategori': 'Kimlik / Kart',
        'kayipEsyaSahibi': 'Nihat Doğan',
      },
    );
    await ilan(
      'k2',
      tur: 'Kayıp Eşya',
      kim: 'ece',
      fiyat: '-',
      aciklama: 'Mavi anahtarlığımı kaybettim, bulan olursa yazabilir mi?',
      dakikaOnce: 40,
      ek: {'kayipTuru': 'kaybettim', 'kategori': 'Anahtar / Kilit'},
    );
    final e = await akis(tester);
    await tester.tap(find.text('Kayıp Eşya'));
    await e.resimler();
    expect(find.byType(PostCard), findsWidgets);
    await e.goruntu('akis_kayip');
    await e.kapat();
  });

  testWidgets('dar ekran ve büyük yazıda taşma olmaz', (tester) async {
    await dolu();
    final e = await akis(tester, boyut: const Size(320, 568), yazi: 1.5);
    await e.goruntu('akis_dar');
    await tester.dragFrom(const Offset(160, 400), const Offset(0, -320));
    await e.resimler(4);
    await e.goruntu('akis_dar_2');
    await e.kapat();

    final d = Ekran(tester);
    await d.kur(
      PostDetailScreen(postId: 'p2', currentUserId: 'ali', db: db),
      boyut: const Size(320, 568),
      yazi: 1.5,
    );
    await d.resimler();
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -500));
    await d.resimler(3);
    await d.goruntu('detay_dar');
    await d.kapat();
  });

  testWidgets('silinmiş ilan nazikçe anlatılır', (tester) async {
    final e = Ekran(tester);
    await e.kur(PostDetailScreen(postId: 'yok', currentUserId: 'ali', db: db));
    await e.goruntu('detay_yok');
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await e.kapat();
  });

  testWidgets('kendi ilanının ayrıntısı', (tester) async {
    await dolu();
    final e = Ekran(tester);
    await e.kur(PostDetailScreen(postId: 'p3', currentUserId: 'ali', db: db));
    await e.resimler();
    await e.goruntu('detay_kendi');
    await e.kapat();
  });

  // ── Dokunuşlar ────────────────────────────────────────────────────────────

  Finder kartta(String id, Finder aranan) => find.descendant(
    of: find.byWidgetPredicate((w) => w is PostCard && w.post.documentId == id),
    matching: aranan,
  );
  final kartlar = find.byType(PostCard);

  testWidgets('kalp akışta, ayrıntıda ve kayıtta aynı kalır', (tester) async {
    await dolu();
    final e = await akis(tester);
    Future<bool> kayitli() async =>
        (await db.doc('users/ali/favorites/p1').get()).exists;

    await tester.tap(kartta('p1', find.bySemanticsLabel('Favorilere ekle')));
    await e.bekle();
    expect(await kayitli(), isTrue);
    expect(
      kartta('p1', find.bySemanticsLabel('Favorilerden kaldır')),
      findsOneWidget,
    );
    expect(find.text('Favorilerine eklendi'), findsOneWidget);
    await tester.pump(const Duration(seconds: 8));
    await e.bekle();

    await tester.tap(kartta('p1', find.textContaining('Az kullanılmış')));
    await e.resimler();
    final ayrinti = find.byType(PostDetailScreen);
    expect(ayrinti, findsOneWidget);
    final doluKalp = find.descendant(
      of: ayrinti,
      matching: find.bySemanticsLabel('Favorilerden kaldır'),
    );
    expect(doluKalp, findsOneWidget);
    await tester.tap(doluKalp);
    await e.bekle();
    expect(await kayitli(), isFalse);
    e.gezgin.currentState!.pop();
    await e.bekle();
    expect(
      kartta('p1', find.bySemanticsLabel('Favorilere ekle')),
      findsOneWidget,
    );
    await e.kapat();
  });

  testWidgets('filtre uygulanır, etiketinden kaldırılır', (tester) async {
    await dolu();
    final e = await akis(tester);
    await tester.tap(find.text('Filtrele'));
    await e.bekle();
    await tester.enterText(find.byType(TextField), 'MASA');
    await e.bekle();
    await tester.tap(find.text('İlanları Göster'));
    await e.resimler(3);
    expect(kartlar, findsOneWidget);
    expect(kartta('p2', find.textContaining('Çalışma masası')), findsOneWidget);
    await e.goruntu('akis_filtreli');

    await tester.tap(find.bySemanticsLabel('MASA filtresini kaldır'));
    await e.resimler(3);
    expect(kartta('p1', find.byType(Text)), findsWidgets);

    // Hiç ilan bırakmayan filtre: neden boş olduğu ve çıkışı söylenir.
    await tester.tap(find.text('Filtrele'));
    await e.bekle();
    await tester.enterText(find.byType(TextField), 'uzay gemisi');
    await e.bekle();
    await tester.tap(find.text('İlanları Göster'));
    await e.resimler(3);
    expect(kartlar, findsNothing);
    await e.goruntu('akis_filtre_bos');
    await e.kapat();
  });

  testWidgets('kaydırdıkça eski ilanlar gelir', (tester) async {
    for (var i = 0; i < 34; i++) {
      await ilan('s$i', dakikaOnce: 10 + i, aciklama: 'Sıra $i ilanı');
    }
    final e = await akis(tester);
    final gorulen = <String>{};
    void topla() => gorulen.addAll([
      for (final k in tester.widgetList<PostCard>(kartlar)) k.post.documentId!,
    ]);
    for (var i = 0; i < 60 && !gorulen.contains('s33'); i++) {
      topla();
      await tester.drag(find.byType(ListView).first, const Offset(0, -700));
      await e.bekle(4);
    }
    topla();
    expect(gorulen, hasLength(34), reason: 'hiçbir ilan atlanmaz');
    await e.goruntu('akis_sonu');
    await e.kapat();
  });

  testWidgets('silinen ilan kalkar, satılan rozetiyle yerinde durur', (
    tester,
  ) async {
    await dolu();
    await ilan('p4', dakikaOnce: 50);
    final e = await akis(tester);
    IlanOlaylari.yayinla(const IlanSilindi('p1'));
    IlanOlaylari.yayinla(const IlanDegisti('p2', durum: 'tamamlandi'));
    await e.bekle();
    final kalan = [
      for (final k in tester.widgetList<PostCard>(kartlar)) k.post.documentId,
    ];
    expect(kalan, isNot(contains('p1')));
    expect(kartta('p2', find.text('Satıldı')), findsOneWidget);
    expect(kalan, contains('p4'));
    await e.kapat();
  });
}
