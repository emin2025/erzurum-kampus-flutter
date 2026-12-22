import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:erzurum_kampus/giris/sozlesme.dart';
import 'package:erzurum_kampus/notlar/bilesenler/not_ortak.dart';
import 'package:erzurum_kampus/notlar/ekranlar/not_detay_ekrani.dart';
import 'package:erzurum_kampus/notlar/not_servisi.dart';
import 'package:erzurum_kampus/screens/FilterOptions.dart';
import 'package:erzurum_kampus/screens/ImageDetailScreen.dart';
import 'package:erzurum_kampus/screens/PostOptionsBottomSheet.dart';
import 'package:erzurum_kampus/widgets/fotograf_secici.dart';
import 'package:erzurum_kampus/widgets/kampus_onay.dart';
import 'package:erzurum_kampus/widgets/sikayet_penceresi.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'yardimci/ekran.dart';

/// Alttan açılan sayfalar ve onay pencereleri: açılır, sığar, işini yapar.
void main() {
  late FakeFirebaseFirestore db;
  late ResimSunucusu resim;

  setUpAll(() async => resim = await ResimSunucusu.ac());
  tearDownAll(() => resim.kapat());

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    eklentileriSustur();
    db = FakeFirebaseFirestore();
    NotServisi.testServisi = NotServisi(
      db: db,
      auth: MockFirebaseAuth(
        signedIn: true,
        mockUser: MockUser(uid: 'ali', email: 'ali@ornek.edu.tr'),
      ),
    );
    await db.doc('users/ali').set({'ad': 'Ali', 'soyad': 'Kaya'});
    await db.doc('users/bora').set({'ad': 'Bora', 'soyad': 'Şimşek'});
    for (final (id, sahip) in [('n1', 'bora'), ('n2', 'ali')]) {
      await db.doc('notes/$id').set({
        'userId': sahip,
        'userAd': sahip == 'ali' ? 'Ali Kaya' : 'Bora Şimşek',
        'baslik': 'Veri Yapıları Final Özeti',
        'ders': 'Veri Yapıları',
        'notTuru': 'pdf',
        'paylasimTuru': 'satis',
        'fiyat': 120,
        'sayfaSayisi': 34,
        'timestamp': Timestamp.now(),
      });
    }
  });
  tearDown(() => NotServisi.testServisi = null);

  Future<void> onayla() => db.doc('notes/n1/talepler/ali').set({
    'durum': 'onaylandi',
    'userAd': 'Ali Kaya',
    'timestamp': Timestamp.now(),
  });

  for (final (ek, koyu, boyut, yazi) in [
    ('', false, const Size(390, 844), 1.0),
    ('_koyu', true, const Size(390, 844), 1.0),
    ('_dar', false, const Size(320, 568), 1.5),
  ]) {
    Future<Ekran> kur(WidgetTester t, Widget sayfa) async {
      final e = Ekran(t);
      await e.kur(sayfa, koyu: koyu, boyut: boyut, yazi: yazi);
      return e;
    }

    testWidgets('not satın alma$ek', (tester) async {
      final e = await kur(tester, const NotDetayEkrani(notId: 'n1'));
      await tester.tap(find.byType(NotButonu).last);
      await e.bekle();
      expect(find.text('Notu satın al'), findsOneWidget);
      await e.goruntu('p_satinal$ek');
      await tester.enterText(find.byType(TextField).last, 'Bugün öderim');
      await e.bekle(4);
      await tester.ensureVisible(find.byType(NotButonu).last);
      await e.bekle(4);
      await tester.tap(find.byType(NotButonu).last);
      await e.bekle(20);
      final talep = (await db.doc('notes/n1/talepler/ali').get()).data();
      expect(talep?['durum'], 'bekliyor');
      expect(talep?['mesaj'], 'Bugün öderim');
      expect(find.text('Satıcıya yaz'), findsWidgets);
      await e.goruntu('p_satinal_sonra$ek');
      await e.kapat();
    });

    testWidgets('değerlendirme$ek', (tester) async {
      await onayla();
      final e = await kur(tester, const NotDetayEkrani(notId: 'n1'));
      await tester.tap(find.text('Değerlendir'));
      await e.bekle();
      await e.goruntu('p_degerlendir$ek');
      await tester.tap(find.byIcon(Icons.star_outline_rounded).at(3));
      await e.bekle();
      await e.goruntu('p_degerlendir_2$ek');
      await e.kapat();
    });

    testWidgets('sorun bildirme$ek', (tester) async {
      await onayla();
      final e = await kur(tester, const NotDetayEkrani(notId: 'n1'));
      await tester.tap(find.byIcon(Icons.more_horiz_rounded));
      await e.bekle();
      await e.goruntu('p_not_menu$ek');
      await tester.tap(find.text('Sorun bildir'));
      await e.bekle();
      await e.goruntu('p_sorun$ek');
      await tester.tap(find.text('Not başka birine ait'));
      await e.bekle();
      await tester.ensureVisible(find.text('Bildir'));
      await e.bekle(4);
      await tester.tap(find.text('Bildir'));
      await e.bekle(20);
      final kayit = await db.collection('uyusmazliklar').get();
      expect(kayit.docs.single['sebep'], 'Not başka birine ait');
      await e.kapat();
    });

    testWidgets('ilan seçenekleri$ek', (tester) async {
      final e = await kur(tester, const Scaffold());
      for (final (ad, benim, durum) in [
        ('kendi', true, null),
        ('baska', false, null),
        ('satildi', true, IlanDurumu.tamamlandi),
      ]) {
        PostOptionsBottomSheet.show(
          context: e.gezgin.currentContext!,
          postId: 'p1',
          isOwner: benim,
          ownerId: benim ? 'ali' : 'bora',
          kategori: 'Elektronik',
          postTitle: 'Kulaklık',
          paylasimTuru: 'İkinci El Eşya',
          durum: durum,
        ).ignore();
        await e.bekle();
        await e.goruntu('p_ilan_$ad$ek');
        e.gezgin.currentState!.pop();
        await e.bekle();
      }
      await e.kapat();
    });

    testWidgets('şikâyet$ek', (tester) async {
      final e = await kur(tester, const Scaffold());
      final gelecek = SikayetPenceresi.ac(
        e.gezgin.currentContext!,
        kullanici: true,
      );
      await e.bekle();
      await e.goruntu('p_sikayet_1$ek');
      await tester.tap(find.text('Dolandırıcılık'));
      await e.bekle();
      await e.goruntu('p_sikayet_2$ek');
      await tester.tap(find.text('Para alıp iletişimi kesti'));
      await e.bekle();
      await e.goruntu('p_sikayet_3$ek');
      e.gezgin.currentState!.pop();
      await gelecek;
      await e.kapat();
    });

    testWidgets('onay, sözleşme, fotoğraf$ek', (tester) async {
      final e = await kur(tester, const Scaffold());
      final c = e.gezgin.currentContext!;
      kampusOnay(
        c,
        baslik: 'İlanı sil?',
        mesaj: 'İlan ve fotoğrafları kalıcı olarak silinir.',
        onay: 'Sil',
        tehlikeli: true,
      ).ignore();
      await e.bekle();
      await e.goruntu('p_onay$ek');
      e.gezgin.currentState!.pop();
      await e.bekle();
      showDialog<bool>(
        context: c,
        builder: (_) => const ContractDialog(),
      ).ignore();
      await e.bekle();
      await e.goruntu('p_sozlesme$ek');
      e.gezgin.currentState!.pop();
      await e.bekle();
      FotografSecici.sec(c).ignore();
      await e.bekle();
      await e.goruntu('p_foto$ek');
      e.gezgin.currentState!.pop();
      await e.bekle();
      await e.kapat();
    });
  }

  testWidgets('tam ekran fotoğraf', (tester) async {
    final e = Ekran(tester);
    await e.kur(const Scaffold());
    ImageDetailScreen.ac(
      e.gezgin.currentContext!,
      imageUrls: [resim.url('5B7DB1'), resim.url('B15B7D')],
    ).ignore();
    await e.resimler();
    await e.goruntu('p_tam_ekran');
    await tester.drag(find.byType(PageView), const Offset(-300, 0));
    await e.resimler(3);
    await e.goruntu('p_tam_ekran_2');
    await e.kapat();
  });
}
