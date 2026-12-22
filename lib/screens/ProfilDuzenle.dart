import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'package:erzurum_kampus/core/dostca_hata.dart';
import 'package:erzurum_kampus/core/telefon.dart';
import 'package:erzurum_kampus/core/turkce.dart';
import 'package:erzurum_kampus/giris/ekranlar/giris_ekrani.dart';
import 'package:erzurum_kampus/giris/ekranlar/sifre_sifirla_ekrani.dart';
import 'package:erzurum_kampus/giris/giris_servisi.dart';
import 'package:erzurum_kampus/services/hesap_silme_service.dart';
import 'package:erzurum_kampus/services/iletisim_bilgisi.dart';
import 'package:erzurum_kampus/services/kullanici_olaylari.dart';
import 'package:erzurum_kampus/services/kullanici_profil_senkron.dart';
import 'package:erzurum_kampus/services/oturum_servisi.dart';
import 'package:erzurum_kampus/services/profil_fotografi.dart';
import 'package:erzurum_kampus/services/profil_kopyalari.dart';
import 'package:erzurum_kampus/theme/app_colors.dart';
import 'package:erzurum_kampus/widgets/app_buttons.dart';
import 'package:erzurum_kampus/widgets/app_text_field.dart';
import 'package:erzurum_kampus/widgets/durum_gorunumleri.dart';
import 'package:erzurum_kampus/widgets/form_denetimi.dart';
import 'package:erzurum_kampus/widgets/kampus_bildirim.dart';
import 'package:erzurum_kampus/widgets/kampus_onay.dart';
import 'package:erzurum_kampus/widgets/kisi_avatari.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:image_picker/image_picker.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

/// Profil bilgilerini düzenleme ve hesabı silme.
class ProfilDuzenle extends StatefulWidget {
  const ProfilDuzenle({
    super.key,
    @visibleForTesting this.db,
    @visibleForTesting this.auth,
  });

  final FirebaseFirestore? db;
  final FirebaseAuth? auth;

  @override
  State<ProfilDuzenle> createState() => _ProfilDuzenleState();
}

enum _Durum { yukleniyor, hazir, hata }

class _ProfilDuzenleState extends State<ProfilDuzenle> {
  late final FirebaseFirestore _db = widget.db ?? FirebaseFirestore.instance;
  late final FirebaseAuth _auth = widget.auth ?? FirebaseAuth.instance;
  final _picker = ImagePicker();
  final _form = GlobalKey<FormState>();

  final _ad = TextEditingController();
  final _soyad = TextEditingController();
  final _bolum = TextEditingController();
  final _telefon = TextEditingController();
  final _bio = TextEditingController();
  late final _alanlar = [_ad, _soyad, _bolum, _telefon, _bio];

  _Durum _durum = _Durum.yukleniyor;
  Object? _hata;
  bool _belgeVar = true;

  /// Kayıtlı değerler; "kaydedilmemiş değişiklik var mı?" bunlara bakar.
  List<String> _ilk = const [];
  bool _degisti = false;

  /// "Numaram tüm kullanıcılara görünsün" seçimi ve kayıtlı hâli.
  bool _telefonGorunsun = false;
  bool _ilkTelefonGorunsun = false;

  bool _otoDenetim = false;
  bool _kaydediliyor = false;

  // ── Fotoğraf ──────────────────────────────────────────────────────────────
  String? _foto;
  File? _secilen;
  String? _yuklenen;
  bool _fotoKaldir = false;

  /// Hesap silinirken ekranı kapatan perdenin yazısı.
  String? _perde;

  // ══════════════════════════════════════════════════════════════════════════
  //  YÜKLEME
  // ══════════════════════════════════════════════════════════════════════════

  @override
  void initState() {
    super.initState();
    for (final a in _alanlar) {
      a.addListener(_degisiklikKontrol);
    }
    unawaited(_oku());
  }

  @override
  void dispose() {
    for (final a in _alanlar) {
      a.dispose();
    }
    super.dispose();
  }

  Future<void> _oku() async {
    if (_durum == _Durum.hata) {
      setState(() {
        _durum = _Durum.yukleniyor;
        _hata = null;
      });
    }
    try {
      final k = _auth.currentUser;
      if (k == null) throw StateError('Oturum kapalı');
      final [belge, ozelBelge] = await Future.wait([
        _db.collection('users').doc(k.uid).get(),
        IletisimBilgisi.ozelBelge(_db, k.uid).get(),
      ]);
      final veri = belge.data();
      if (veri == null && belge.metadata.isFromCache) {
        throw TimeoutException('Profil okunamadı: çevrim dışı');
      }
      if (!mounted) return;
      String alan(String ad) => '${veri?[ad] ?? ''}'.trim();
      _ad.text = alan('ad');
      _soyad.text = alan('soyad');
      _bolum.text = alan('bolum');
      final iletisim = IletisimBilgisi.sahibine(
        profil: veri,
        ozel: ozelBelge.data(),
      );
      // Eski sürüm "+905551234567" biçiminde yazıyordu.
      _telefon.text = Telefon.bicimle(iletisim.telefon);
      _bio.text = alan('bio');
      setState(() {
        _belgeVar = veri != null;
        _foto = ProfilFotografi.belgeden(veri);
        _ilk = [for (final a in _alanlar) a.text];
        _telefonGorunsun = _ilkTelefonGorunsun = iletisim.gorunur;
        _degisti = false;
        _durum = _Durum.hazir;
      });
      // Adresi belgeye yazılmamış eski hesaplar: fotoğraf Storage'da olabilir.
      if (_foto == null) {
        final depo = await ProfilFotografi.depodan(k.uid);
        if (depo != null && mounted && _foto == null) setState(() => _foto = depo);
      }
    } catch (e) {
      debugPrint('Profil bilgileri okunamadı: $e');
      if (!mounted) return;
      // Form açılmaz: boş alanlarla kaydedip eski bilgileri silmesin.
      setState(() {
        _durum = _Durum.hata;
        _hata = e;
      });
    }
  }

  void _degisiklikKontrol() {
    if (_durum != _Durum.hazir) return;
    var degisti = _secilen != null ||
        _fotoKaldir ||
        // Numara yokken seçimin bir etkisi yok.
        (_telefonGorunsun != _ilkTelefonGorunsun &&
            _telefon.text.trim().isNotEmpty);
    for (var i = 0; i < _alanlar.length && !degisti; i++) {
      degisti = _alanlar[i].text.trim() != _ilk[i];
    }
    if (degisti != _degisti) setState(() => _degisti = degisti);
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  FOTOĞRAF
  // ══════════════════════════════════════════════════════════════════════════

  bool get _fotoVar => _secilen != null || (_foto != null && !_fotoKaldir);

  Future<void> _fotografSec(ImageSource kaynak) async {
    try {
      final secim = await _picker.pickImage(
        source: kaynak,
        // Tam ekranda da net; 12 MB'lık fotoğraf olduğu gibi yüklenmez.
        maxWidth: 1080,
        maxHeight: 1080,
        imageQuality: 85,
        preferredCameraDevice: CameraDevice.front,
      );
      if (secim == null || !mounted) return;
      setState(() {
        _secilen = File(secim.path);
        _yuklenen = null;
        _fotoKaldir = false;
      });
      _degisiklikKontrol();
    } catch (e) {
      debugPrint('Fotoğraf açılamadı: $e');
      KampusToast.uyari(
        'Fotoğraf açılamadı',
        mesaj: kaynak == ImageSource.camera
            ? 'Kamera iznini ayarlardan açıp tekrar dener misin?'
            : 'Galeri iznini ayarlardan açıp tekrar dener misin?',
      );
    }
  }

  Future<void> _fotografMenusu() async {
    FocusScope.of(context).unfocus();
    final secim = await showModalBottomSheet<_FotoSecimi>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _FotoMenusu(kaldirilabilir: _fotoVar),
    );
    if (!mounted) return;
    switch (secim) {
      case _FotoSecimi.kamera:
        await _fotografSec(ImageSource.camera);
      case _FotoSecimi.galeri:
        await _fotografSec(ImageSource.gallery);
      case _FotoSecimi.kaldir:
        setState(() {
          _secilen = null;
          _yuklenen = null;
          _fotoKaldir = _foto != null;
        });
        _degisiklikKontrol();
      case null:
        break;
    }
  }

  static Reference _fotoYolu(String uid) =>
      FirebaseStorage.instance.ref('profil_images/${uid}_.jpg');

  static Future<String> _fotografiYukle(String uid, File dosya) async {
    final ref = _fotoYolu(uid);
    final gorev = ref.putFile(
      dosya,
      SettableMetadata(
        contentType: dosya.path.toLowerCase().endsWith('.png')
            ? 'image/png'
            : 'image/jpeg',
      ),
    );
    try {
      await gorev.timeout(const Duration(seconds: 60));
    } on TimeoutException {
      unawaited(gorev.cancel());
      rethrow;
    }
    return ref.getDownloadURL();
  }

  static Future<void> _fotografiSil(String uid) async {
    try {
      await _fotoYolu(uid).delete();
    } catch (e) {
      debugPrint('Eski profil fotoğrafı silinemedi: $e');
    }
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  KAYDETME
  // ══════════════════════════════════════════════════════════════════════════

  Future<void> _kaydet() async {
    FocusScope.of(context).unfocus();
    final k = _auth.currentUser;
    if (k == null || _kaydediliyor) return;
    if (!formuDenetle(_form)) {
      setState(() => _otoDenetim = true);
      return;
    }

    setState(() => _kaydediliyor = true);
    try {
      // Yazma başarısız olup yeniden denenirse fotoğraf ikinci kez yüklenmez.
      if (_secilen case final dosya?) {
        _yuklenen ??= await _fotografiYukle(k.uid, dosya);
      }
      final foto = _fotoKaldir ? '' : _yuklenen ?? _foto;
      final ad = Turkce.sadelestir(_ad.text);
      final soyad = Turkce.sadelestir(_soyad.text);

      final kullanici = _db.collection('users').doc(k.uid);
      final ozel = IletisimBilgisi.ozelBelge(_db, k.uid);
      final toplu = _db.batch()
        ..set(kullanici, {
          'ad': ad,
          'soyad': soyad,
          // tamAd ve adAnahtar ad/soyad'dan türetilir: kayıp eşya eşleştirmesi
          // yeni isimle çalışsın.
          ...KullaniciProfilSenkron.isimAlanlari(ad, soyad),
          'bolum': Turkce.sadelestir(_bolum.text),
          'bio': _bio.text.trim(),
          'profilResmiUrl': ?foto,
          // Google'dan gelen eski adres, kaldırılan fotoğrafı geri getirmesin.
          if (_fotoKaldir) 'photoUrl': '',
          if (!_belgeVar) 'olusturmaTarihi': FieldValue.serverTimestamp(),
          'sonGuncelleme': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      IletisimBilgisi.telefonuYaz(
        toplu,
        kullanici: kullanici,
        ozel: ozel,
        telefon: Telefon.bicimle(_telefon.text),
        gorunur: _telefonGorunsun,
      );
      if (!_belgeVar) {
        toplu.set(ozel, {'email': k.email ?? ''}, SetOptions(merge: true));
      }
      final ulasti = await DostcaHata.yaz(toplu.commit());

      if (_fotoKaldir) unawaited(_fotografiSil(k.uid));
      KullaniciOlaylari.degisti(k.uid);
      unawaited(ProfilKopyalari.guncelle(
        uid: k.uid,
        ad: '$ad $soyad'.trim(),
        foto: foto ?? '',
        db: _db,
      ));
      HapticFeedback.mediumImpact();
      KampusToast.basari(
        'Profilin güncellendi',
        mesaj: ulasti
            ? 'Yeni bilgilerin ilanlarında ve mesajlarında görünecek.'
            : 'Bağlantın yavaş; bilgilerin internet gelince kaydedilecek.',
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      debugPrint('Profil kaydedilemedi: $e');
      KampusToast.hata(
        'Profil kaydedilemedi',
        mesaj: '${DostcaHata.metin(e)} Yazdıkların yerinde duruyor.',
      );
      if (mounted) setState(() => _kaydediliyor = false);
    }
  }

  Future<void> _cikisSor() async {
    if (_kaydediliyor || _perde != null) return;
    final cik = await kampusOnay(
      context,
      baslik: 'Değişiklikler kaydedilmedi',
      mesaj: 'Şimdi çıkarsan yaptığın değişiklikler kaybolur.',
      onay: 'Kaydetmeden Çık',
      vazgec: 'Düzenlemeye Dön',
      tehlikeli: true,
      ikon: Icons.edit_off_rounded,
    );
    if (cik && mounted) Navigator.pop(context);
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  HESAP SİLME
  // ══════════════════════════════════════════════════════════════════════════

  Future<void> _hesabiSil() async {
    FocusScope.of(context).unfocus();
    final user = _auth.currentUser;
    if (user == null) return;

    final onay = await kampusOnay(
      context,
      baslik: 'Hesabın silinsin mi?',
      mesaj: 'Bu işlem geri alınamaz.',
      onay: 'Hesabı Sil',
      tehlikeli: true,
      ikon: Icons.delete_forever_rounded,
      icerik: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SilmeMaddesi(
            ikon: Icons.visibility_off_outlined,
            metin: 'Profilin, ilanların ve notların hemen kaldırılır.',
          ),
          _SilmeMaddesi(
            ikon: Icons.shield_outlined,
            metin: 'Olası bir şikâyet (dolandırıcılık, taciz) incelenebilsin '
                'diye bilgilerin 30 gün kapalı bir arşivde tutulur. Arşiv '
                'herkese kapalıdır; süre dolunca fotoğraf ve videolarınla '
                'birlikte kalıcı olarak silinir.',
          ),
          _SilmeMaddesi(
            ikon: Icons.forum_outlined,
            metin: 'Gönderdiğin mesajlar karşı tarafın sohbet geçmişinde kalır.',
          ),
        ],
      ),
    );
    if (!onay || !mounted) return;
    if (!await _kimligiDogrula(user) || !mounted) return;

    setState(() => _perde = HesapSilmeAdimi.toplaniyor.metin);
    try {
      final googleHesabi =
          user.providerData.any((p) => p.providerId == 'google.com');
      await HesapSilmeService.instance.sil(
        user,
        adim: (adim) {
          if (mounted) setState(() => _perde = adim.metin);
        },
      );
      // Google oturumu da kapansın; bir sonraki girişte hesap seçici açılsın.
      if (googleHesabi) {
        unawaited(GoogleSignIn.instance.signOut().catchError((Object _) {}));
      }
      OturumServisi.unut();

      if (!mounted) return;
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute<void>(builder: (_) => const GirisEkrani()),
        (route) => false,
      );
      KampusToast.basari(
        'Hesabın silindi',
        mesaj: 'Kendine iyi bak. Kapımız sana her zaman açık.',
        ikon: Icons.waving_hand_rounded,
      );
    } on HesapSilmeHatasi catch (h) {
      if (mounted) setState(() => _perde = null);
      KampusToast.hata(h.baslik, mesaj: h.mesaj);
    }
  }

  /// Hesap silmek yakın zamanda giriş ister: kullanıcı hangi yöntemle
  /// girdiyse onunla bir kez daha doğrulanır.
  Future<bool> _kimligiDogrula(User user) async {
    final yontemler = {for (final p in user.providerData) p.providerId};
    if (yontemler.contains('password')) {
      final dogrulandi = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _SifreOnayi(user: user),
      );
      return dogrulandi ?? false;
    }

    setState(() => _perde = 'Kimliğin doğrulanıyor…');
    try {
      final AuthCredential kimlik;
      if (yontemler.contains('google.com')) {
        await GirisServisi.googleHazirla();
        final hesap = await GoogleSignIn.instance.authenticate();
        kimlik = GoogleAuthProvider.credential(
          idToken: hesap.authentication.idToken,
        );
      } else if (yontemler.contains('apple.com')) {
        final hamNonce = _nonce();
        final apple = await SignInWithApple.getAppleIDCredential(
          scopes: [AppleIDAuthorizationScopes.email],
          nonce: sha256.convert(utf8.encode(hamNonce)).toString(),
        );
        kimlik = OAuthProvider('apple.com').credential(
          idToken: apple.identityToken,
          rawNonce: hamNonce,
          accessToken: apple.authorizationCode,
        );
      } else {
        return true;
      }
      await user.reauthenticateWithCredential(kimlik);
      return true;
    } on GoogleSignInException catch (e) {
      if (e.code != GoogleSignInExceptionCode.canceled &&
          e.code != GoogleSignInExceptionCode.interrupted) {
        _dogrulanamadi('Google ile doğrulama tamamlanamadı. Tekrar dener misin?');
      }
    } on SignInWithAppleAuthorizationException catch (e) {
      if (e.code != AuthorizationErrorCode.canceled) {
        _dogrulanamadi('Apple ile doğrulama tamamlanamadı. Tekrar dener misin?');
      }
    } on FirebaseAuthException catch (e) {
      _dogrulanamadi(e.code == 'user-mismatch'
          ? 'Farklı bir hesap seçtin. Bu profili açtığın hesabı seçer misin?'
          : DostcaHata.metin(e));
    } catch (e) {
      debugPrint('Kimlik doğrulanamadı: $e');
      _dogrulanamadi(DostcaHata.metin(e));
    } finally {
      if (mounted) setState(() => _perde = null);
    }
    return false;
  }

  static void _dogrulanamadi(String mesaj) =>
      KampusToast.hata('Kimliğin doğrulanamadı', mesaj: mesaj);

  static String _nonce() {
    const karakterler =
        '0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._';
    final r = Random.secure();
    return [for (var i = 0; i < 32; i++) karakterler[r.nextInt(karakterler.length)]]
        .join();
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  BUILD
  // ══════════════════════════════════════════════════════════════════════════

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_degisti && !_kaydediliyor && _perde == null,
      onPopInvokedWithResult: (kapandi, _) {
        if (!kapandi) unawaited(_cikisSor());
      },
      child: Stack(
        children: [
          Scaffold(
            backgroundColor: context.kcBg,
            appBar: AppBar(
              elevation: 0,
              centerTitle: true,
              title: const Text(
                'Profili Düzenle',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
              ),
              leading: IconButton(
                tooltip: 'Geri',
                icon: const Icon(Icons.arrow_back_ios_new_rounded),
                onPressed: () => Navigator.maybePop(context),
              ),
            ),
            body: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              child: switch (_durum) {
                _Durum.yukleniyor => const _FormIskeleti(key: ValueKey('iskelet')),
                _Durum.hata => KampusDurumSayfasi(
                    key: const ValueKey('hata'),
                    child: KampusDurum.hata(
                      hata: _hata,
                      baslik: 'Bilgilerin yüklenemedi',
                      tekrar: _oku,
                    ),
                  ),
                _Durum.hazir => KeyedSubtree(
                    key: const ValueKey('form'),
                    child: _formu(),
                  ),
              },
            ),
          ),
          if (_perde case final yazi?) Positioned.fill(child: _Perde(yazi)),
        ],
      ),
    );
  }

  Widget _formu() {
    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        child: Form(
          key: _form,
          autovalidateMode: _otoDenetim
              ? AutovalidateMode.onUserInteraction
              : AutovalidateMode.disabled,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(child: _fotografi()),
              const SizedBox(height: 30),
              const FormBasligi('Kişisel Bilgiler'),
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: AppTextField(
                      controller: _ad,
                      label: 'Ad',
                      prefixIcon: Icons.person_outline_rounded,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.givenName],
                      maxLength: 40,
                      enabled: !_kaydediliyor,
                      validator: (v) => _isimDenetimi(v, 'Adını yaz.'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: AppTextField(
                      controller: _soyad,
                      label: 'Soyad',
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.familyName],
                      maxLength: 40,
                      enabled: !_kaydediliyor,
                      validator: (v) => _isimDenetimi(v, 'Soyadını yaz.'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              AppTextField(
                controller: _bolum,
                label: 'Bölüm ya da fakülte',
                prefixIcon: Icons.school_outlined,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                maxLength: 60,
                enabled: !_kaydediliyor,
              ),
              const SizedBox(height: 14),
              AppTextField(
                controller: _telefon,
                label: 'Telefon numarası',
                helper: 'İsteğe bağlı; boş bırakabilirsin.',
                prefixIcon: Icons.phone_outlined,
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.telephoneNumber],
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9+ ()\-]')),
                ],
                maxLength: 22,
                enabled: !_kaydediliyor,
                validator: Telefon.denetle,
              ),
              const SizedBox(height: 10),
              ValueListenableBuilder(
                valueListenable: _telefon,
                builder: (_, yazilan, _) => _TelefonGorunurlugu(
                  numaraVar: yazilan.text.trim().isNotEmpty,
                  gorunsun: _telefonGorunsun,
                  onChanged: _kaydediliyor
                      ? null
                      : (v) {
                          setState(() => _telefonGorunsun = v);
                          _degisiklikKontrol();
                        },
                ),
              ),
              const SizedBox(height: 28),
              const FormBasligi('Hakkında'),
              const SizedBox(height: 14),
              AppTextField(
                controller: _bio,
                label: 'Kendinden bahset',
                hint: 'Örn. Makine 3. sınıf, kitap ve bisiklet meraklısı',
                prefixIcon: Icons.edit_note_rounded,
                textCapitalization: TextCapitalization.sentences,
                minLines: 3,
                maxLines: 5,
                maxLength: 150,
                showCounter: true,
                enabled: !_kaydediliyor,
              ),
              const SizedBox(height: 26),
              PrimaryButton(
                label: 'Değişiklikleri Kaydet',
                isLoading: _kaydediliyor,
                onPressed: _degisti ? _kaydet : null,
              ),
              const SizedBox(height: 40),
              const FormBasligi('Hesap Yönetimi'),
              const SizedBox(height: 12),
              _HesabiSilSatiri(onTap: _kaydediliyor ? null : _hesabiSil),
            ],
          ),
        ),
      ),
    );
  }

  static String? _isimDenetimi(String? v, String bosMesaji) {
    final s = Turkce.sadelestir(v ?? '');
    if (s.isEmpty) return bosMesaji;
    // Yalnızca rakam ya da simgeden oluşan isimle kimse tanınmaz.
    if (!RegExp(r'\p{L}', unicode: true).hasMatch(s)) return 'Harflerle yaz.';
    return null;
  }

  Widget _fotografi() {
    const boyut = 120.0;
    final dosya = _secilen;
    return Semantics(
      button: true,
      label: _fotoVar ? 'Profil fotoğrafını değiştir' : 'Profil fotoğrafı ekle',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: _kaydediliyor ? null : _fotografMenusu,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Hero(
              tag: 'profil-foto-${_auth.currentUser?.uid}',
              child: Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: AppColors.accent.withValues(alpha: 0.2),
                    width: 4,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.accent.withValues(alpha: 0.15),
                      blurRadius: 24,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: dosya == null
                    ? KisiAvatari(
                        url: _fotoKaldir ? null : _foto,
                        ad: _ad.text,
                        boyut: boyut,
                      )
                    : ClipOval(
                        child: Image.file(
                          dosya,
                          width: boyut,
                          height: boyut,
                          fit: BoxFit.cover,
                          cacheWidth: (boyut *
                                  MediaQuery.devicePixelRatioOf(context))
                              .round(),
                        ),
                      ),
              ),
            ),
            Positioned(
              right: 0,
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFF4F46E5),
                  shape: BoxShape.circle,
                  border: Border.all(color: context.kcBg, width: 3),
                ),
                child: Icon(
                  _fotoVar ? Icons.edit_rounded : Icons.camera_alt_rounded,
                  color: Colors.white,
                  size: 19,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
//  PARÇALAR
// ═════════════════════════════════════════════════════════════════════════════

enum _FotoSecimi { kamera, galeri, kaldir }

class _FotoMenusu extends StatelessWidget {
  const _FotoMenusu({required this.kaldirilabilir});
  final bool kaldirilabilir;

  @override
  Widget build(BuildContext context) {
    final mavi = context.isDark ? const Color(0xFF93C5FD) : const Color(0xFF2563EB);
    return Container(
      decoration: BoxDecoration(
        color: context.kcSurf,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(0, 12, 0, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: context.kcBord,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'Profil Fotoğrafı',
                style: TextStyle(
                  fontSize: 17,
                  letterSpacing: -0.2,
                  fontWeight: FontWeight.w800,
                  color: context.kcText,
                ),
              ),
              const SizedBox(height: 10),
              _satir(context, Icons.camera_alt_rounded, 'Fotoğraf Çek',
                  context.kcVurgu, _FotoSecimi.kamera),
              _satir(context, Icons.photo_library_rounded, 'Galeriden Seç', mavi,
                  _FotoSecimi.galeri),
              if (kaldirilabilir)
                _satir(context, Icons.delete_outline_rounded, 'Fotoğrafı Kaldır',
                    context.kcHata, _FotoSecimi.kaldir),
            ],
          ),
        ),
      ),
    );
  }

  Widget _satir(BuildContext context, IconData ikon, String etiket, Color renk,
          _FotoSecimi secim) =>
      InkWell(
        onTap: () => Navigator.pop(context, secim),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 9),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: renk.withValues(alpha: context.isDark ? 0.18 : 0.1),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(ikon, size: 21, color: renk),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  etiket,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: secim == _FotoSecimi.kaldir
                        ? context.kcHata
                        : context.kcText,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
}

/// Numara yalnızca bu kutu işaretlenirse başkalarına gösterilir.
class _TelefonGorunurlugu extends StatelessWidget {
  const _TelefonGorunurlugu({
    required this.numaraVar,
    required this.gorunsun,
    required this.onChanged,
  });

  final bool numaraVar;
  final bool gorunsun;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final acik = numaraVar && gorunsun;
    final degistir = numaraVar ? onChanged : null;
    return MergeSemantics(
      child: Material(
        color: acik ? context.kcVurguZemin : context.kcSurf,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: acik
                ? AppColors.accent.withValues(alpha: context.isDark ? 0.5 : 0.35)
                : context.kcBord,
            width: 1.5,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: degistir == null
              ? null
              : () {
                  HapticFeedback.selectionClick();
                  degistir(!gorunsun);
                },
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 14, 8),
            child: Row(
              children: [
                Checkbox(
                  value: acik,
                  activeColor: AppColors.accent,
                  side: BorderSide(
                    color: numaraVar ? context.kcSub : context.kcBord,
                    width: 1.8,
                  ),
                  onChanged:
                      degistir == null ? null : (v) => degistir(v ?? false),
                ),
                const SizedBox(width: 2),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Numaram tüm kullanıcılara görünsün',
                        style: TextStyle(
                          fontSize: 14,
                          height: 1.35,
                          fontWeight: FontWeight.w600,
                          color: numaraVar ? context.kcText : context.kcSub,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        !numaraVar
                            ? 'Seçmek için önce numaranı yaz.'
                            : acik
                                ? 'Profilinde görünür; isteyen seni arayabilir.'
                                : 'İşaretlemezsen numaranı yalnızca sen görürsün.',
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.35,
                          color: context.kcSub,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HesabiSilSatiri extends StatelessWidget {
  const _HesabiSilSatiri({required this.onTap});
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: context.kcSurf,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: context.kcBord, width: 1.5),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: context.kcHataZemin,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(Icons.delete_outline_rounded,
                      color: context.kcHata, size: 20),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Hesabı Sil',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: context.kcHata,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Profilin hemen kaldırılır, bilgilerin 30 gün sonra '
                        'kalıcı olarak silinir.',
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.35,
                          color: context.kcSub,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Icon(Icons.chevron_right_rounded, color: context.kcMuted),
              ],
            ),
          ),
        ),
      );
}

/// Silmeden önce şifre: yanlışsa pencere kapanmaz, hata alanın altında görünür.
class _SifreOnayi extends StatefulWidget {
  const _SifreOnayi({required this.user});
  final User user;

  @override
  State<_SifreOnayi> createState() => _SifreOnayiState();
}

class _SifreOnayiState extends State<_SifreOnayi> {
  final _sifre = TextEditingController();
  final _form = GlobalKey<FormState>();
  bool _bekliyor = false;
  String? _hata;

  @override
  void dispose() {
    _sifre.dispose();
    super.dispose();
  }

  Future<void> _dogrula() async {
    if (_bekliyor || !_form.currentState!.validate()) return;
    setState(() => _bekliyor = true);
    try {
      await widget.user.reauthenticateWithCredential(EmailAuthProvider.credential(
        email: widget.user.email ?? '',
        // Kayıt ve giriş şifreyi olduğu gibi kullanır; burada da kırpılmaz.
        password: _sifre.text,
      ));
      if (mounted) Navigator.pop(context, true);
      return;
    } on FirebaseAuthException catch (e) {
      _hata = switch (e.code) {
        'wrong-password' || 'invalid-credential' => 'Şifre hatalı.',
        'too-many-requests' =>
          'Çok fazla deneme yapıldı. Biraz bekleyip tekrar dene.',
        _ => DostcaHata.metin(e),
      };
    } catch (e) {
      _hata = DostcaHata.metin(e);
    }
    if (!mounted) return;
    setState(() => _bekliyor = false);
    _form.currentState!.validate();
    _hata = null; // yazmaya başlayınca hata kendiliğinden kalksın
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_bekliyor,
      child: Dialog(
        backgroundColor: context.kcSurf,
        surfaceTintColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 14),
            child: Form(
              key: _form,
              autovalidateMode: AutovalidateMode.onUserInteraction,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Sen olduğundan emin olalım',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 18,
                      letterSpacing: -0.3,
                      fontWeight: FontWeight.w800,
                      color: context.kcText,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Hesabını silmek için şifreni yaz.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 14, color: context.kcSub),
                  ),
                  const SizedBox(height: 18),
                  AppTextField(
                    controller: _sifre,
                    label: 'Şifren',
                    prefixIcon: Icons.lock_outline_rounded,
                    isPassword: true,
                    autofocus: true,
                    enabled: !_bekliyor,
                    textInputAction: TextInputAction.done,
                    autofillHints: const [AutofillHints.password],
                    onFieldSubmitted: (_) => _dogrula(),
                    validator: (v) =>
                        _hata ?? ((v ?? '').isEmpty ? 'Şifreni yaz.' : null),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _bekliyor
                              ? null
                              : () => Navigator.pop(context, false),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 48),
                            side: BorderSide(color: context.kcBord),
                            foregroundColor: context.kcText,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14)),
                          ),
                          child: const Text('Vazgeç'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton(
                          onPressed: _bekliyor ? null : _dogrula,
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 48),
                            backgroundColor: const Color(0xFFDC2626),
                            disabledBackgroundColor:
                                const Color(0xFFDC2626).withValues(alpha: 0.6),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14)),
                          ),
                          child: _bekliyor
                              ? const SizedBox.square(
                                  dimension: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.4,
                                    color: Colors.white,
                                  ),
                                )
                              : const Text(
                                  'Onayla',
                                  style: TextStyle(fontWeight: FontWeight.w700),
                                ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  TextButton(
                    onPressed: _bekliyor
                        ? null
                        : () {
                            final navigator = Navigator.of(context);
                            navigator.pop(false);
                            navigator.push(MaterialPageRoute<void>(
                              builder: (_) =>
                                  SifreSifirlaEkrani(eposta: widget.user.email),
                            ));
                          },
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, 44),
                      foregroundColor: context.kcVurgu,
                    ),
                    child: const Text('Şifremi unuttum'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Hesap silinirken ekranı kapatır: yarıda bırakılıp çıkılmasın.
class _Perde extends StatelessWidget {
  const _Perde(this.yazi);
  final String yazi;

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.black.withValues(alpha: 0.62),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(color: Colors.white),
              const SizedBox(height: 18),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: Text(
                  yazi,
                  key: ValueKey(yazi),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Lütfen uygulamayı kapatma.',
                style: TextStyle(color: Colors.white70, fontSize: 13),
              ),
            ],
          ),
        ),
      );
}

/// Hesap silme onayındaki bilgi satırı.
class _SilmeMaddesi extends StatelessWidget {
  const _SilmeMaddesi({required this.ikon, required this.metin});

  final IconData ikon;
  final String metin;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Icon(ikon, size: 18, color: context.kcHata),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                metin,
                style: TextStyle(fontSize: 13, height: 1.45, color: context.kcSub),
              ),
            ),
          ],
        ),
      );
}

class _FormIskeleti extends StatelessWidget {
  const _FormIskeleti({super.key});

  @override
  Widget build(BuildContext context) => IskeletNabzi(
        child: ListView(
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
          children: const [
            Center(child: IskeletKutu(boy: 120, daire: true)),
            SizedBox(height: 34),
            Align(
              alignment: Alignment.centerLeft,
              child: IskeletKutu(en: 130, boy: 15),
            ),
            SizedBox(height: 16),
            Row(
              children: [
                Expanded(child: IskeletKutu(boy: 54, yaricap: 16)),
                SizedBox(width: 12),
                Expanded(child: IskeletKutu(boy: 54, yaricap: 16)),
              ],
            ),
            SizedBox(height: 14),
            IskeletKutu(en: double.infinity, boy: 54, yaricap: 16),
            SizedBox(height: 14),
            IskeletKutu(en: double.infinity, boy: 54, yaricap: 16),
            SizedBox(height: 34),
            IskeletKutu(en: double.infinity, boy: 110, yaricap: 16),
          ],
        ),
      );
}
