import 'package:erzurum_kampus/giris/giris_servisi.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('adSoyadAyir', () {
    test('son kelime soyad, kalanı ad', () {
      expect(GirisServisi.adSoyadAyir('mehmet emin yılmaz'), (
        'Mehmet Emin',
        'Yılmaz',
      ));
    });

    test('Türkçe büyük/küçük harf kuralı', () {
      expect(GirisServisi.adSoyadAyir('ilker IŞIK'), ('İlker', 'Işık'));
      expect(GirisServisi.adSoyadAyir('EMİNE ışıl'), ('Emine', 'Işıl'));
    });

    test('fazla boşluklar ve tek kelime', () {
      expect(GirisServisi.adSoyadAyir('  ayşe   kaya  '), ('Ayşe', 'Kaya'));
      expect(GirisServisi.adSoyadAyir('zeynep'), ('Zeynep', ''));
      expect(GirisServisi.adSoyadAyir('   '), ('', ''));
    });
  });

  group('epostaGecerli', () {
    test('olağan adresler geçer', () {
      expect(GirisServisi.epostaGecerli('ogrenci@atauni.edu.tr'), isTrue);
      expect(GirisServisi.epostaGecerli(' a.b+c@gmail.com '), isTrue);
    });

    test('eksik ya da bozuk adresler geçmez', () {
      expect(GirisServisi.epostaGecerli('ogrenci@'), isFalse);
      expect(GirisServisi.epostaGecerli('ogrenci.atauni.edu.tr'), isFalse);
      expect(GirisServisi.epostaGecerli('a@b'), isFalse);
      expect(GirisServisi.epostaGecerli(''), isFalse);
    });
  });

  group('hataMesaji', () {
    test('hatalı kimlik bilgisi tek mesajda toplanır', () {
      const beklenen = 'E-posta ya da şifre hatalı.';
      for (final kod in [
        'wrong-password',
        'invalid-credential',
        'INVALID_LOGIN_CREDENTIALS',
        'user-not-found',
      ]) {
        expect(GirisServisi.hataMesaji(kod), beklenen, reason: kod);
      }
    });

    test('bilinen kodlar Türkçe ve anlaşılır', () {
      expect(
        GirisServisi.hataMesaji('email-already-in-use'),
        contains('zaten'),
      );
      expect(GirisServisi.hataMesaji('weak-password'), contains('6 karakter'));
      expect(
        GirisServisi.hataMesaji('too-many-requests'),
        contains('bekleyip'),
      );
    });

    test('bilinmeyen kod genel mesaja düşer', () {
      expect(
        GirisServisi.hataMesaji('tuhaf-bir-kod'),
        startsWith('Giriş yapılamadı.'),
      );
    });
  });

  group('e-posta ile giriş', () {
    test('doğrulanmamış hesap içeri alınmaz, oturum kapatılır', () async {
      final auth = MockFirebaseAuth(
        mockUser: MockUser(uid: 'u1', email: 'a@b.com', isEmailVerified: false),
      );
      final servis = GirisServisi(
        auth: auth,
        db: FakeFirebaseFirestore(),
        pushKimligi: () => null,
      );

      final sonuc = await servis.epostaIleGir('a@b.com', '123456');

      expect(sonuc, GirisSonucu.dogrulamaBekliyor);
      expect(auth.currentUser, isNull);
    });

    test('doğrulanmış hesap girer, bildirim kimliği yazılır', () async {
      final db = FakeFirebaseFirestore();
      await db.collection('users').doc('u2').set({'pushToken': ''});
      final auth = MockFirebaseAuth(
        mockUser: MockUser(uid: 'u2', email: 'a@b.com', isEmailVerified: true),
      );
      final servis = GirisServisi(auth: auth, db: db, pushKimligi: () => 'p-1');

      final sonuc = await servis.epostaIleGir(' a@b.com ', '123456');
      await pumpEventQueue();

      expect(sonuc, GirisSonucu.basarili);
      expect(auth.currentUser?.uid, 'u2');
      final belge = await db.collection('users').doc('u2').get();
      expect(belge.data()?['pushToken'], 'p-1');
    });
  });

  group('kayıt', () {
    test(
      'kullanıcı belgesi doğru alanlarla yazılır ve oturum kapatılır',
      () async {
        final db = FakeFirebaseFirestore();
        final auth = MockFirebaseAuth(verifyEmailAutomatically: false);
        final servis = GirisServisi(
          auth: auth,
          db: db,
          pushKimligi: () => 'p-9',
        );

        await servis.kayitOl(
          adSoyad: 'ali veli KARA',
          eposta: ' ali@atauni.edu.tr ',
          sifre: 'gizli123',
        );

        expect(auth.currentUser, isNull);
        final belgeler = await db.collection('users').get();
        expect(belgeler.docs, hasLength(1));
        final v = belgeler.docs.single.data();
        expect(v, isNot(contains('email')), reason: 'herkes okuyabilir');
        expect(v, isNot(contains('telefon')), reason: 'kayıtta sorulmaz');
        final ozel = await belgeler.docs.single.reference
            .collection('ozel')
            .doc('iletisim')
            .get();
        expect(ozel.data(), {'email': 'ali@atauni.edu.tr'});
        expect(v['ad'], 'Ali Veli');
        expect(v['soyad'], 'Kara');
        expect(v['tamAd'], 'Ali Veli Kara');
        expect(v['profilResmiUrl'], '');
        expect(v['isEmailVerified'], isFalse);
        expect(v['girisYontemi'], 'email');
        expect(v['pushToken'], 'p-9');
        expect(v['yasalBeyan'], contains('Kullanıcı Sözleşmesi'));
        expect(v.containsKey('olusturmaTarihi'), isTrue);
      },
    );
  });

  test('oturumGecerli: doğrulanmamış e-posta hesabı geçersiz', () {
    expect(GirisServisi.oturumGecerli(MockUser(isEmailVerified: true)), isTrue);
    expect(
      GirisServisi.oturumGecerli(MockUser(isEmailVerified: false)),
      isFalse,
    );
  });

  test('şifre sıfırlama hata vermeden tamamlanır', () async {
    final servis = GirisServisi(
      auth: MockFirebaseAuth(),
      db: FakeFirebaseFirestore(),
      pushKimligi: () => null,
    );
    await expectLater(servis.sifreSifirla('kimse@yok.com'), completes);
  });
}
