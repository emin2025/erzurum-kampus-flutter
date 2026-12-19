import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:erzurum_kampus/core/turkce.dart';
import 'package:erzurum_kampus/notlar/ders_notu.dart';
import 'package:erzurum_kampus/notlar/not_akisi.dart';
import 'package:erzurum_kampus/notlar/not_servisi.dart';
import 'package:erzurum_kampus/notlar/not_yukleyici.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// functions/notlar.js'teki aramaAnahtarlari ile aynı (test için).
List<String> anahtarlar(List<String> alanlar) {
  final kume = <String>{};
  for (final k in Turkce.aramaAnahtari(alanlar.join(' ')).split(' ')) {
    if (k.isEmpty) continue;
    if (k.length < 2) {
      kume.add(k);
      continue;
    }
    for (var i = 2; i <= (k.length < 15 ? k.length : 15); i++) {
      kume.add(k.substring(0, i));
    }
    if (k.length > 15) kume.add(k);
  }
  return kume.toList()..sort();
}

DersNotu not0({
  String id = 'n1',
  String sahip = 's',
  PaylasimTuru paylasim = PaylasimTuru.satilik,
  NotTuru tur = NotTuru.fotograf,
  List<String> resimler = const ['acik0'],
  int satis = 0,
}) =>
    DersNotu(id: id, userId: sahip, baslik: 'Fizik', paylasim: paylasim, tur: tur,
        resimler: resimler, kilitliResimSayisi: 2, satisSayisi: satis);

void main() {
  group('Arama', () {
    test('sade metin sunucudakiyle aynı (functions/test/notlar.test.js)', () {
      expect(Turkce.aramaAnahtari('Fizik-1 FİNAL Notları'), 'fizik 1 final notlari');
      expect(Turkce.aramaAnahtari('IŞIK ve Işık'), 'isik ve isik');
      expect(Turkce.aramaAnahtari('  Çağrı   ŞÜKRÜ  '), 'cagri sukru');
      expect(Turkce.aramaAnahtari('Atatürk Üniversitesi'), 'ataturk universitesi');
    });

    test('sorgu kelimesi en uzun kelime, 15 harfle sınırlı', () {
      expect(NotArama.sorguKelimesi('fizik final notları'), 'notlari');
      expect(NotArama.sorguKelimesi('Elektromanyetizma'), 'elektromanyetiz');
      expect(NotArama.sorguKelimesi('1'), '1');
      expect(NotArama.sorguKelimesi('a'), isNull);
      expect(NotArama.sorguKelimesi('   '), isNull);
    });

    test('bütün kelimeler eşleşmeli; tek harf yok sayılır', () {
      final n = DersNotu(id: 'x', userId: 's',
          aramaAnahtarlari: anahtarlar(['Fizik 1 Final', 'Atatürk Üniversitesi']));
      expect(NotArama.eslesir(n, 'fiz fin'), isTrue);
      expect(NotArama.eslesir(n, 'FİZİK 1'), isTrue);
      expect(NotArama.eslesir(n, 'ataturk a'), isTrue);
      expect(NotArama.eslesir(n, 'fizik kimya'), isFalse);
      expect(NotArama.eslesir(n, ''), isTrue);
    });
  });

  group('Model', () {
    test('eski kayıt okunur, kapak ve önizleme seçilir', () {
      final n = DersNotu.fromMap({
        'userId': 'u', 'baslik': 'B', 'paylasimTuru': 'satis', 'notTuru': 'pdf',
        'previewResimler': ['p0', ''], 'fiyat': 40, 'begeniSayisi': 2.0,
      }, 'id');
      expect(n.satilik, isTrue);
      expect(n.fotografli, isFalse);
      expect(n.kapak, 'p0');
      expect(n.onizlemeler, ['p0']);
      expect(n.begeniSayisi, 2);
      expect(n.yayinda, isTrue);
      expect(n.fiyat, 40.0);
    });

    test('fotoğraf notu: toplam sayfa açık + kilitli', () {
      final n = DersNotu.fromMap({'notTuru': 'metin', 'resimler': ['a'], 'kilitliResimSayisi': 4,
        'durum': 'kaldirildi'}, 'id');
      expect(n.fotografSayisi, 5);
      expect(n.yayinda, isFalse);
    });

    test('talep durumu', () {
      expect(TalepDurumu.oku('onaylandi'), TalepDurumu.onaylandi);
      expect(TalepDurumu.oku(null), TalepDurumu.yok);
      expect(TalepDurumu.yok.kayit, isNull);
    });
  });

  group('Yükleme kuralları', () {
    test('fotoğrafların açık / kilitli ayrımı', () {
      expect(NotKurallari.fotograflariBol(5, satilik: false, acikSayfa: 1), (acik: 5, kilitli: 0));
      expect(NotKurallari.fotograflariBol(5, satilik: true, acikSayfa: 2), (acik: 2, kilitli: 3));
      expect(NotKurallari.fotograflariBol(5, satilik: true, acikSayfa: 9), (acik: 3, kilitli: 2));
      expect(NotKurallari.fotograflariBol(2, satilik: true, acikSayfa: 3), (acik: 1, kilitli: 1));
      expect(NotKurallari.fotograflariBol(3, satilik: true, acikSayfa: 0), (acik: 1, kilitli: 2));
      expect(NotKurallari.fotograflariBol(1, satilik: true, acikSayfa: 1), (acik: 1, kilitli: 0));
    });

    test('PDF sayfa sayısı', () {
      const pdf = '%PDF-1.4\n1 0 obj << /Type /Pages /Kids [2 0 R 3 0 R] >>\n'
          '2 0 obj << /Type /Page /Parent 1 0 R >>\n3 0 obj <</Type/Page/Parent 1 0 R>>\n'
          '4 0 obj << /Type /PageLabel >>';
      expect(NotKurallari.pdfSayfaSayisi(Uint8List.fromList(latin1.encode(pdf))), 2);
      expect(NotKurallari.pdfSayfaSayisi(Uint8List(0)), 0);
    });
  });

  group('Servis', () {
    late FakeFirebaseFirestore db;
    late NotServisi alici;
    late NotServisi satici;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      db = FakeFirebaseFirestore();
      alici = NotServisi(db: db, auth: MockFirebaseAuth(signedIn: true, mockUser: MockUser(uid: 'b')));
      satici = NotServisi(db: db, auth: MockFirebaseAuth(signedIn: true, mockUser: MockUser(uid: 's')));
      await db.doc('users/b').set({'ad': 'Ayşe', 'soyad': 'Demir', 'profilResmiUrl': 'foto'});
      await db.doc('users/s').set({'ad': 'Ali', 'degerlendirmeOrt': 4.5, 'degerlendirmeSayisi': 2, 'uyariVar': true});
      await db.doc('notes/n1').set({'userId': 's', 'baslik': 'Fizik', 'paylasimTuru': 'satis', 'notTuru': 'metin',
        'resimler': ['acik0'], 'kilitliResimSayisi': 2});
      await db.doc('notes/n1/private/dosya').set({'resimler': ['k1', 'k2']});
    });

    test('talep: adıyla yazılır, kendi notuna açılamaz, geri çekilir', () async {
      await alici.talepEt(not0(), mesaj: '  Merhaba  ');
      final t = (await db.doc('notes/n1/talepler/b').get()).data()!;
      expect(t['durum'], 'bekliyor');
      expect(t['userAd'], 'Ayşe Demir');
      expect(t['mesaj'], 'Merhaba');
      await expectLater(satici.talepEt(not0()), throwsA(isA<FirebaseException>()));
      expect(await alici.talebimiDinle('n1').first.then((x) => x?.durum), TalepDurumu.bekliyor);
      await alici.talebiGeriCek('n1');
      expect((await db.doc('notes/n1/talepler/b').get()).exists, isFalse);
    });

    test('satıcı onaylar / reddeder (yalnızca durum)', () async {
      await alici.talepEt(not0());
      await satici.talebiYanitla('n1', 'b', onay: true);
      expect((await db.doc('notes/n1/talepler/b').get()).data()!['durum'], 'onaylandi');
      await satici.talebiYanitla('n1', 'b', onay: false);
      expect((await db.doc('notes/n1/talepler/b').get()).data()!['durum'], 'reddedildi');
      final sayac = (await db.doc('notes/n1').get()).data()!;
      expect(sayac.containsKey('talepSayisi'), isFalse, reason: 'sayaçları sunucu yazar');
    });

    test('içerik: erişimsiz null, onaylı alıcıya kilitli sayfalar, sahibine hepsi', () async {
      expect(await alici.icerigiGetir(not0()), isNull);
      await db.doc('notes/n1/onaylananlar/b').set({'resimler': ['k1', 'k2']});
      expect((await alici.icerigiGetir(not0()))!.resimler, ['acik0', 'k1', 'k2']);
      expect((await satici.icerigiGetir(not0()))!.resimler, ['acik0', 'k1', 'k2']);
      final ucretsiz = DersNotu(id: 'u', userId: 's', tur: NotTuru.pdf, dosyaUrl: 'pdf');
      expect((await alici.icerigiGetir(ucretsiz))!.pdfUrl, 'pdf');
    });

    test('eski satılık PDF: bağlantı satıcının listesinden', () async {
      await db.doc('users/s/notePdfs/p1').set({'url': 'eski-pdf'});
      final n = DersNotu(id: 'p1', userId: 's', paylasim: PaylasimTuru.satilik, tur: NotTuru.pdf);
      expect((await satici.icerigiGetir(n))!.pdfUrl, 'eski-pdf');
    });

    test('beğeni yalnızca beğeni belgesi', () async {
      await alici.begen('n1', begeni: true);
      expect(await alici.begendimMi('n1').first, isTrue);
      await alici.begen('n1', begeni: false);
      expect(await alici.begendimMi('n1').first, isFalse);
    });

    test('indirme aynı cihazda bir kez, sahibi sayılmaz', () async {
      await db.doc('notes/n1').update({'indirmeSayisi': 0});
      await alici.indirildi(not0());
      await alici.indirildi(not0());
      await satici.indirildi(not0());
      expect((await db.doc('notes/n1').get()).data()!['indirmeSayisi'], 1);
    });

    test('sorun ve şikâyet bir kez', () async {
      expect(await alici.sorunBildir(not0(), sebep: 'Erişim gelmedi'), isTrue);
      expect(await alici.sorunBildir(not0(), sebep: 'Tekrar'), isFalse);
      final k = (await db.doc('uyusmazliklar/n1_b').get()).data()!;
      expect(k['sellerUid'], 's');
      expect(await alici.sikayetEt(not0(), sebep: 'Kopya'), isTrue);
      expect(await alici.sikayetEt(not0(), sebep: 'Kopya'), isFalse);
      expect((await db.doc('Reports/not_n1_b').get()).data()!['targetType'], 'Not');
    });

    test('değerlendirme satıcıyı ve puanı yazar', () async {
      await alici.degerlendir(not0(), yildiz: 9, yorum: 'Çok faydalı');
      final d = (await db.doc('notes/n1/degerlendirmeler/b').get()).data()!;
      expect(d['yildiz'], 5);
      expect(d['saticiUid'], 's');
      expect((await alici.degerlendirmemiDinle('n1').first)!.yorum, 'Çok faydalı');
    });

    test('alıcısı olan not silinemez, yayından kaldırılır', () async {
      await expectLater(satici.sil(not0(satis: 1)), throwsA(isA<FirebaseException>()));
      await satici.yayinDurumu('n1', yayinda: false);
      expect((await db.doc('notes/n1').get()).data()!['durum'], 'kaldirildi');
      await satici.sil(not0());
      expect((await db.doc('notes/n1').get()).exists, isFalse);
    });

    test('satıcı özeti', () async {
      final o = await alici.saticiyiDinle('s').first;
      expect(o.ad, 'Ali');
      expect(o.puan, 4.5);
      expect(o.uyariVar, isTrue);
    });
  });

  group('Akış', () {
    late FakeFirebaseFirestore db;

    Future<void> ekle(String id, int dk, {String tur = 'bagis', String durum = 'yayinda', List<String> ad = const ['Fizik']}) =>
        db.doc('notes/$id').set({
          'userId': 's', 'baslik': ad.join(' '), 'paylasimTuru': tur, 'durum': durum,
          'aramaAnahtarlari': anahtarlar(ad),
          'timestamp': Timestamp.fromMillisecondsSinceEpoch(dk * 60000),
        });

    setUp(() async {
      db = FakeFirebaseFirestore();
      for (var i = 0; i < 25; i++) {
        await ekle('n$i', i, tur: i.isEven ? 'bagis' : 'satis', ad: i < 3 ? ['Kimya', 'Final'] : ['Fizik']);
      }
      await ekle('kaldirilan', 100, durum: 'kaldirildi');
    });

    test('sayfa sayfa, yeniden eskiye, kaldırılan görünmez', () async {
      final a = NotAkisi(db: db, olaylariDinle: false);
      await a.yenile();
      // İlk sayfadaki 20 kaydın biri yayından kaldırılmış: 19 görünür.
      expect(a.notlar.length, 19);
      expect(a.notlar.first.id, 'n24');
      expect(a.bitti, isFalse);
      await a.dahaFazla();
      expect(a.notlar.length, 25);
      expect(a.bitti, isTrue);
      expect(a.notlar.any((n) => n.id == 'kaldirilan'), isFalse);
      a.dispose();
    });

    test('filtre ve arama sunucuda', () async {
      final a = NotAkisi(db: db, olaylariDinle: false);
      a.filtrele(NotFiltresi.satilik);
      await Future<void>.delayed(Duration.zero);
      await a.yenile();
      expect(a.notlar.every((n) => n.satilik), isTrue);
      a.filtrele(NotFiltresi.hepsi);
      a.ara('kimya fin');
      await a.yenile();
      expect(a.notlar.map((n) => n.id), ['n2', 'n1', 'n0']);
      a.ara('kimya biyoloji');
      await a.yenile();
      expect(a.notlar, isEmpty);
      a.dispose();
    });
  });
}
