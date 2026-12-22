import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:onesignal_flutter/onesignal_flutter.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import '../core/dostca_hata.dart';
import '../services/iletisim_bilgisi.dart';

/// Giriş denemesinin sonucu.
enum GirisSonucu {
  /// Oturum açıldı, akışa geçilebilir.
  basarili,

  /// E-posta henüz doğrulanmadı; oturum kapatıldı.
  dogrulamaBekliyor,

  /// Kullanıcı vazgeçti (hesap seçiciyi kapattı, sözleşmeyi onaylamadı...).
  vazgecildi,
}

/// Kullanıcıya gösterilecek Türkçe mesajı taşıyan hata.
class GirisHatasi implements Exception {
  const GirisHatasi(this.mesaj);
  final String mesaj;

  @override
  String toString() => mesaj;
}

/// Giriş, kayıt ve şifre işlemlerinin tek adresi.
///
/// Ekranlar yalnızca bu sınıfı çağırır; Firebase ayrıntıları ve kullanıcı
/// belgesinin yapısı burada durur.
class GirisServisi {
  GirisServisi({
    FirebaseAuth? auth,
    FirebaseFirestore? db,
    String? Function()? pushKimligi,
    this.kayitSuresi = const Duration(seconds: 15),
  }) : _auth = auth,
       _db = db,
       _pushKimligi = pushKimligi;

  static final instance = GirisServisi();

  final FirebaseAuth? _auth;
  final FirebaseFirestore? _db;
  final String? Function()? _pushKimligi;

  /// Yeni hesabın belgesi için en uzun bekleme.
  final Duration kayitSuresi;

  FirebaseAuth get auth => _auth ?? FirebaseAuth.instance;
  FirebaseFirestore get db => _db ?? FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _kullanicilar =>
      db.collection('users');

  static const _sozlesmeBeyani =
      "Kullanıcı Sözleşmesi'ni okudum. Yapacağım tüm paylaşımlardan (fotoğraf, "
      'yorum, yazı vb.) Türkiye Cumhuriyeti yasaları önünde bizzat sorumlu '
      'olduğumu, yasal bir süreçte yetkili mercilerin talebi halinde kayıt '
      'bilgilerimin bu mercilerle paylaşılacağını kabul ediyorum.';

  // ── Durum ────────────────────────────────────────────────────────────────

  User? get mevcutKullanici => auth.currentUser;

  /// Google/Apple hesapları doğrulanmış sayılır; e-posta hesabı ise
  /// bağlantıya tıklanana kadar içeri alınmaz.
  static bool oturumGecerli(User k) =>
      k.emailVerified ||
      k.providerData.any(
        (p) => p.providerId == 'google.com' || p.providerId == 'apple.com',
      );

  String? _push() {
    try {
      final id = (_pushKimligi ?? () => OneSignal.User.pushSubscription.id)();
      return (id == null || id.isEmpty) ? null : id;
    } catch (_) {
      return null;
    }
  }

  /// Bildirim kimliğini kullanıcı belgesine yazar. OneSignal kimliği henüz
  /// hazır değilse bir kez daha bekleyip dener. Hata yutulur.
  Future<void> pushKimliginiYaz(
    String uid, {
    Duration bekleme = const Duration(seconds: 5),
  }) async {
    var id = _push();
    if (id == null) {
      await Future<void>.delayed(bekleme);
      id = _push();
      if (id == null) return;
    }
    try {
      await _kullanicilar.doc(uid).update({'pushToken': id});
    } catch (_) {}
  }

  // ── E-posta ──────────────────────────────────────────────────────────────

  Future<GirisSonucu> epostaIleGir(String eposta, String sifre) async {
    final kimlik = await _guvenli(
      () => auth.signInWithEmailAndPassword(
        email: eposta.trim(),
        password: sifre,
      ),
    );
    final k = kimlik.user;
    if (k == null) throw const GirisHatasi(DostcaHata.genel);
    if (!k.emailVerified) {
      await auth.signOut();
      return GirisSonucu.dogrulamaBekliyor;
    }
    unawaited(pushKimliginiYaz(k.uid));
    return GirisSonucu.basarili;
  }

  /// Hesap açar, kullanıcı belgesini yazar ve (istenirse) doğrulama
  /// bağlantısı gönderir. İş bitince oturum kapatılır. Kod akışında bağlantı
  /// gönderilmez ([baglantiGonder] false): kullanıcı e-postasına gelen 6
  /// haneli kodu girer.
  Future<void> kayitOl({
    required String adSoyad,
    required String eposta,
    required String sifre,
    bool baglantiGonder = true,
  }) async {
    final (ad, soyad) = adSoyadAyir(adSoyad);
    final kimlik = await _guvenli(
      () => auth.createUserWithEmailAndPassword(
        email: eposta.trim(),
        password: sifre,
      ),
    );
    final k = kimlik.user;
    if (k == null) throw const GirisHatasi(DostcaHata.genel);

    try {
      final belge = _belgeyiYaz(k.uid, eposta: eposta.trim(), {
        'ad': ad,
        'soyad': soyad,
        'tamAd': '$ad $soyad'.trim(),
        'profilResmiUrl': '',
        'isEmailVerified': false,
        'girisYontemi': 'email',
        'pushToken': _push() ?? '',
        'yasalBeyan': _sozlesmeBeyani,
        'olusturmaTarihi': FieldValue.serverTimestamp(),
      });
      // Bağlantı tam bu anda koparsa yazma hiç bitmez; ekran takılı kalmasın.
      await belge.timeout(kayitSuresi);
    } catch (e) {
      // Belgesi olmayan yarım hesap kalmasın.
      try {
        await k.delete();
      } catch (_) {}
      await auth.signOut();
      throw GirisHatasi(DostcaHata.metin(e));
    }

    if (baglantiGonder) {
      try {
        await k.sendEmailVerification();
      } catch (_) {
        // Gönderilemediyse girişte "tekrar gönder" seçeneği var.
      }
    }
    await auth.signOut();
  }

  /// Doğrulama e-postasını yeniden gönderir (bunun için kısa süreliğine
  /// oturum açılır ve hemen kapatılır).
  Future<void> dogrulamaGonder(String eposta, String sifre) async {
    final kimlik = await _guvenli(
      () => auth.signInWithEmailAndPassword(
        email: eposta.trim(),
        password: sifre,
      ),
    );
    try {
      await _guvenli(() async => kimlik.user?.sendEmailVerification());
    } finally {
      await auth.signOut();
    }
  }

  /// Şifre sıfırlama bağlantısı gönderir. Hesap olup olmadığı bilgisi
  /// sızmasın diye "kullanıcı bulunamadı" da başarılı sayılır.
  Future<void> sifreSifirla(String eposta) async {
    try {
      await _guvenli(() => auth.sendPasswordResetEmail(email: eposta.trim()));
    } on _KullaniciYok {
      return;
    }
  }

  // ── Google ───────────────────────────────────────────────────────────────

  static Future<void>? _googleKurulum;

  /// google_sign_in 7'de initialize() uygulama ömründe yalnızca bir kez
  /// çağrılmalı; ikinci çağrı tanımsız davranışa yol açar. Hesap silme
  /// ekranındaki yeniden doğrulama da bunu kullanır.
  static Future<void> googleHazirla() {
    return _googleKurulum ??= GoogleSignIn.instance.initialize().catchError((
      Object e,
    ) {
      _googleKurulum = null; // başarısızsa bir sonraki denemede yeniden kur
      throw e;
    });
  }

  Future<GirisSonucu> googleIleGir({
    required Future<bool> Function() sozlesmeOnayi,
  }) async {
    final GoogleSignInAccount hesap;
    try {
      await googleHazirla();
      // v7'de doğrudan authenticate(): signOut + authorizeScopes çifti
      // Android'de iki ayrı etkinlik açıp döngüye giriyordu.
      hesap = await GoogleSignIn.instance.authenticate();
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled ||
          e.code == GoogleSignInExceptionCode.interrupted) {
        return GirisSonucu.vazgecildi;
      }
      throw const GirisHatasi(
        'Google ile giriş yapılamadı. Tekrar dener misin?',
      );
    }

    final idToken = hesap.authentication.idToken;
    if (idToken == null) {
      throw const GirisHatasi(
        'Google kimliği doğrulanamadı. Tekrar dener misin?',
      );
    }
    final kimlik = await _guvenli(
      () => auth.signInWithCredential(
        GoogleAuthProvider.credential(idToken: idToken),
      ),
    );
    final k = kimlik.user;
    if (k == null) throw const GirisHatasi(DostcaHata.genel);

    final ad = (hesap.displayName ?? '').trim();
    return _sosyalHesabiTamamla(
      k,
      yontem: 'google',
      adSoyad: ad,
      foto: hesap.photoUrl ?? '',
      sozlesmeOnayi: sozlesmeOnayi,
    );
  }

  // ── Apple ────────────────────────────────────────────────────────────────

  Future<GirisSonucu> appleIleGir({
    required Future<bool> Function() sozlesmeOnayi,
  }) async {
    final hamNonce = _nonce();
    final AuthorizationCredentialAppleID apple;
    try {
      apple = await SignInWithApple.getAppleIDCredential(
        scopes: [
          AppleIDAuthorizationScopes.email,
          AppleIDAuthorizationScopes.fullName,
        ],
        nonce: sha256.convert(utf8.encode(hamNonce)).toString(),
      );
    } on SignInWithAppleAuthorizationException catch (e) {
      if (e.code == AuthorizationErrorCode.canceled) {
        return GirisSonucu.vazgecildi;
      }
      throw const GirisHatasi(
        'Apple ile giriş yapılamadı. Tekrar dener misin?',
      );
    }

    final token = apple.identityToken;
    if (token == null || token.isEmpty) {
      throw const GirisHatasi(
        'Apple kimliği doğrulanamadı. Tekrar dener misin?',
      );
    }
    final kimlik = await _guvenli(
      () => auth.signInWithCredential(
        OAuthProvider('apple.com').credential(
          idToken: token,
          rawNonce: hamNonce,
          accessToken: apple.authorizationCode,
        ),
      ),
    );
    final k = kimlik.user;
    if (k == null) throw const GirisHatasi(DostcaHata.genel);

    return _sosyalHesabiTamamla(
      k,
      yontem: 'apple',
      adSoyad: '${apple.givenName ?? ''} ${apple.familyName ?? ''}'.trim(),
      foto: '',
      yedekEposta: apple.email,
      sozlesmeOnayi: sozlesmeOnayi,
    );
  }

  /// Sosyal girişte belgesi olmayan kullanıcı yenidir: sözleşmeyi onaylarsa
  /// belgesi yazılır, onaylamazsa açılan hesap geri silinir.
  Future<GirisSonucu> _sosyalHesabiTamamla(
    User k, {
    required String yontem,
    required String adSoyad,
    required String foto,
    required Future<bool> Function() sozlesmeOnayi,
    String? yedekEposta,
  }) async {
    final belge = await _guvenli(() => _kullanicilar.doc(k.uid).get());

    if (belge.exists) {
      // Giriş bunu beklemez: zayıf internette ekran takılı kalıyordu.
      unawaited(pushKimliginiYaz(k.uid));
      return GirisSonucu.basarili;
    }

    if (!await sozlesmeOnayi()) {
      try {
        await k.delete();
      } catch (_) {}
      await auth.signOut();
      return GirisSonucu.vazgecildi;
    }

    final (ad, soyad) = adSoyadAyir(adSoyad);
    final adi = yontem == 'google' ? 'Google' : 'Apple';
    // Bağlantı koptuysa kayıt sırada bekler, internet gelince gönderilir.
    await _guvenli(
      () => DostcaHata.yaz(
        sure: kayitSuresi,
        _belgeyiYaz(k.uid, eposta: k.email ?? yedekEposta ?? '', {
          'ad': ad,
          'soyad': soyad,
          'tamAd': '$ad $soyad'.trim(),
          'profilResmiUrl': foto,
          'isEmailVerified': true,
          'girisYontemi': yontem,
          'pushToken': _push() ?? '',
          'yasalBeyan': 'Kullanıcı Sözleşmesi $adi girişinde onaylandı.',
          'olusturmaTarihi': FieldValue.serverTimestamp(),
        }),
      ),
    );
    return GirisSonucu.basarili;
  }

  // ── Yardımcılar ──────────────────────────────────────────────────────────

  /// Yeni hesabın belgeleri. E-posta, herkesin okuyabildiği profil belgesine
  /// değil yalnızca sahibinin okuyabildiği belgeye yazılır; telefon kayıtta
  /// hiç sorulmaz (bkz. [IletisimBilgisi]).
  Future<void> _belgeyiYaz(
    String uid,
    Map<String, Object> profil, {
    required String eposta,
  }) =>
      (db.batch()
            ..set(_kullanicilar.doc(uid), profil)
            ..set(IletisimBilgisi.ozelBelge(db, uid), {'email': eposta}))
          .commit();

  /// Firebase çağrısını çalıştırır; hatayı Türkçe [GirisHatasi]'na çevirir.
  Future<T> _guvenli<T>(Future<T> Function() islem) async {
    try {
      return await islem();
    } on FirebaseAuthException catch (e) {
      if (e.code == 'user-not-found') throw const _KullaniciYok();
      throw GirisHatasi(hataMesaji(e.code));
    } on GirisHatasi {
      rethrow;
    } catch (e) {
      throw GirisHatasi(DostcaHata.metin(e));
    }
  }

  @visibleForTesting
  static String hataMesaji(String kod) => switch (kod) {
    'wrong-password' ||
    'invalid-credential' ||
    'INVALID_LOGIN_CREDENTIALS' ||
    'user-not-found' => 'E-posta ya da şifre hatalı.',
    'invalid-email' => 'E-posta adresi geçersiz görünüyor.',
    'user-disabled' =>
      'Bu hesap askıya alınmış. Destek için bize yazabilirsin.',
    'too-many-requests' =>
      'Çok fazla deneme yapıldı. Biraz bekleyip tekrar dener misin?',
    'network-request-failed' => DostcaHata.baglanti,
    'email-already-in-use' =>
      'Bu e-postayla zaten bir hesap var. Giriş yapmayı dene.',
    'weak-password' => 'Şifre çok zayıf. En az 6 karakter kullan.',
    'account-exists-with-different-credential' =>
      'Bu e-posta başka bir giriş yöntemiyle kayıtlı. O yöntemle giriş yap.',
    'operation-not-allowed' => 'Bu giriş yöntemi şu an kullanılamıyor.',
    _ => 'Giriş yapılamadı. ${DostcaHata.genel}',
  };

  static final _epostaDeseni = RegExp(
    r"^[\w.!#$%&'*+/=?^`{|}~-]+@[a-zA-Z0-9-]+(\.[a-zA-Z0-9-]+)*\.[a-zA-Z]{2,}$",
  );

  static bool epostaGecerli(String e) => _epostaDeseni.hasMatch(e.trim());

  /// "Mehmet Emin Yılmaz" → ("Mehmet Emin", "Yılmaz"). Her kelimenin ilk
  /// harfi Türkçe kurala göre büyütülür.
  static (String, String) adSoyadAyir(String tam) {
    final kelimeler = tam
        .trim()
        .split(RegExp(r'\s+'))
        .where((k) => k.isNotEmpty)
        .map(_buyukHarfle)
        .toList();
    if (kelimeler.isEmpty) return ('', '');
    if (kelimeler.length == 1) return (kelimeler.first, '');
    return (
      kelimeler.sublist(0, kelimeler.length - 1).join(' '),
      kelimeler.last,
    );
  }

  static String _buyukHarfle(String k) {
    final ilk = switch (k[0]) {
      'i' => 'İ',
      'ı' => 'I',
      final h => h.toUpperCase(),
    };
    final kalan = k
        .substring(1)
        .replaceAll('I', 'ı')
        .replaceAll('İ', 'i')
        .toLowerCase();
    return '$ilk$kalan';
  }

  static String _nonce([int uzunluk = 32]) {
    const karakterler =
        '0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._';
    final r = Random.secure();
    return List.generate(
      uzunluk,
      (_) => karakterler[r.nextInt(karakterler.length)],
    ).join();
  }
}

class _KullaniciYok implements GirisHatasi {
  const _KullaniciYok();
  @override
  String get mesaj => 'E-posta ya da şifre hatalı.';
}
