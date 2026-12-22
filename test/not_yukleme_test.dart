import 'dart:io';
import 'dart:typed_data';

import 'package:erzurum_kampus/notlar/ders_notu.dart';
import 'package:erzurum_kampus/notlar/not_servisi.dart';
import 'package:erzurum_kampus/notlar/not_yukleyici.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import 'yardimci/depo.dart';

// Ders notu yayınlama: ücretli notun dosyası herkese açık kayda sızmamalı,
// yarım kalan yükleme geride dosya bırakmamalı.

const _ben = Profilim(ad: 'Ali Kaya', foto: 'f', bolum: 'B', universite: 'A');

void main() {
  late Directory klasor;
  late FakeFirebaseFirestore db;
  late SahteDepo depo;
  late NotYukleyici yukleyici;

  File foto(String ad) =>
      File('${klasor.path}/$ad')
        ..writeAsBytesSync(img.encodeJpg(img.Image(width: 40, height: 30)));

  File pdf() => File('${klasor.path}/ders.pdf')
    ..writeAsStringSync(
      '%PDF-1.4 << /Type /Pages /Count 3 >> << /Type /Page >> '
      '<< /Type/Page >> << /Type /Page /Parent 1 0 R >>',
    );

  setUp(() {
    klasor = Directory.systemTemp.createTempSync('not_yukleme');
    db = FakeFirebaseFirestore();
    depo = SahteDepo();
    yukleyici = NotYukleyici(
      db: db,
      depo: depo,
      auth: MockFirebaseAuth(signedIn: true, mockUser: MockUser(uid: 'ali')),
    );
  });
  tearDown(() => klasor.deleteSync(recursive: true));

  NotTaslagi taslak() => NotTaslagi()
    ..baslik = ' Final Özeti '
    ..ders = 'Veri Yapıları'
    ..aciklama = 'Kısa özet'
    ..etiketler = ['final'];

  Future<Map<String, dynamic>> not(String id) async =>
      (await db.doc('notes/$id').get()).data()!;

  Future<Map<String, dynamic>?> gizli(String id) async =>
      (await db.doc('notes/$id/private/dosya').get()).data();

  test('ücretsiz PDF: bağlantı kayıtta, sayfa sayısı doğru', () async {
    final oranlar = <double>[];
    final t = taslak()
      ..pdf = pdf()
      ..kapak = foto('kapak.jpg');
    final id = await yukleyici.yukle(t, _ben, ilerleme: oranlar.add);
    final n = await not(id);
    expect(n['baslik'], 'Final Özeti');
    expect(n['userAd'], 'Ali Kaya');
    expect(n['dosyaUrl'], 'https://depo/notes/ali/$id/not.pdf');
    expect(n['kapakResmiUrl'], contains('kapak.jpg'));
    expect(n['sayfaSayisi'], 3);
    expect(n['durum'], NotDurumu.yayinda);
    expect(n, isNot(contains('fiyat')));
    expect(await gizli(id), isNull);
    expect(
      depo.dosyalar['notes/ali/$id/not.pdf']?.contentType,
      'application/pdf',
    );
    expect(oranlar.last, 1);
  });

  test('satılık PDF: bağlantı yalnızca gizli kayıtta', () async {
    final t = taslak()
      ..paylasim = PaylasimTuru.satilik
      ..fiyat = 120
      ..pdf = pdf()
      ..onizlemeler = [foto('o0.jpg'), foto('o1.jpg')];
    final id = await yukleyici.yukle(t, _ben, ilerleme: (_) {});
    final n = await not(id);
    expect(n['fiyat'], 120);
    expect(n['previewResimler'], hasLength(2));
    expect('$n', isNot(contains('not.pdf')), reason: 'dosya sızmasın');
    expect((await gizli(id))!['url'], contains('not.pdf'));
    expect(
      (await db.doc('users/ali/notePdfs/$id').get()).data()!['url'],
      contains('not.pdf'),
    );
  });

  test('satılık fotoğraf notu: kilitli sayfalar kayda yazılmaz', () async {
    final t = taslak()
      ..tur = NotTuru.fotograf
      ..paylasim = PaylasimTuru.satilik
      ..fiyat = 50
      ..acikSayfa = 2
      ..fotograflar = [for (var i = 0; i < 5; i++) foto('s$i.jpg')];
    final id = await yukleyici.yukle(t, _ben, ilerleme: (_) {});
    final n = await not(id);
    expect(n['resimler'], hasLength(2));
    expect(n['kilitliResimSayisi'], 3);
    expect(n['sayfaSayisi'], 5);
    expect('$n', isNot(contains('kilitli/')), reason: 'sayfalar sızmasın');
    final kilitli = (await gizli(id))!['resimler'] as List;
    expect(
      [
        for (var i = 0; i < 3; i++)
          '${kilitli[i]}'.endsWith('resim_${i + 2}.jpg'),
      ],
      everyElement(isTrue),
      reason: 'sayfa sırası korunur',
    );
  });

  test('bir dosya yüklenemezse geride dosya ve kayıt kalmaz', () async {
    depo.hataSirasi = 2;
    final t = taslak()
      ..tur = NotTuru.fotograf
      ..fotograflar = [for (var i = 0; i < 8; i++) foto('s$i.jpg')];
    await expectLater(
      yukleyici.yukle(t, _ben, ilerleme: (_) {}),
      throwsA(isA<FirebaseException>()),
    );
    expect(depo.dosyalar, isEmpty);
    expect((await db.collection('notes').get()).docs, isEmpty);
    expect(depo.baslayanlar.length, lessThan(8));
  });

  test('durdurulan yükleme iz bırakmaz, yeniden denenebilir', () async {
    depo.takil = true;
    final t = taslak()
      ..tur = NotTuru.fotograf
      ..fotograflar = [for (var i = 0; i < 5; i++) foto('s$i.jpg')];
    final bekle = expectLater(
      yukleyici.yukle(t, _ben, ilerleme: (_) {}),
      throwsA(isA<NotYuklemeIptal>()),
    );
    while (depo.bekleyen < 3) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    yukleyici.iptalEt();
    await bekle;
    expect(depo.dosyalar, isEmpty);

    depo.takil = false;
    final id = await yukleyici.yukle(t, _ben, ilerleme: (_) {});
    expect((await not(id))['resimler'], hasLength(5));
  });

  test('PDF sayfa sayısı kök düğümü saymaz', () {
    int say(String s) =>
        NotKurallari.pdfSayfaSayisi(Uint8List.fromList(s.codeUnits));
    expect(say('/Type /Pages /Type /Page /Type/Page>>'), 2);
    expect(say('bozuk'), 0);
  });
}
