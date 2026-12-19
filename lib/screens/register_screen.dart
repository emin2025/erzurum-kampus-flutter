import 'package:erzurum_kampus/theme/app_colors.dart';
import 'package:erzurum_kampus/widgets/app_buttons.dart';
import 'package:erzurum_kampus/widgets/app_text_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:onesignal_flutter/onesignal_flutter.dart';
import 'login_screen.dart';
import '../services/legal_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_sign_in/google_sign_in.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen>
    with SingleTickerProviderStateMixin {
  // ── Form ────────────────────────────────────
  final _formKey = GlobalKey<FormState>();

  // ── Controllers ────────────────────────────
  final _adController = TextEditingController();
  final _soyadController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  // ── FocusNode'lar (form'da tab sırası için) ─
  final _soyadFocus = FocusNode();
  final _emailFocus = FocusNode();
  final _phoneFocus = FocusNode();
  final _passwordFocus = FocusNode();
  final _confirmPasswordFocus = FocusNode();

  // ── State ───────────────────────────────────
  bool _isLoading = false;
  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  bool _contractAccepted = false;
  bool _contractError = false;

  // ── Animasyon ───────────────────────────────
  late final AnimationController _fadeController;
  late final Animation<double> _fadeAnimation;
  late final Animation<Offset> _slideAnimation;

  // ── Lifecycle ───────────────────────────────
  @override
  void initState() {
    super.initState();
    _fadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _fadeAnimation =
        CurvedAnimation(parent: _fadeController, curve: Curves.easeOut);
    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.05),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _fadeController, curve: Curves.easeOut));
    _fadeController.forward();
  }

  @override
  void dispose() {
    _adController.dispose();
    _soyadController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _soyadFocus.dispose();
    _emailFocus.dispose();
    _phoneFocus.dispose();
    _passwordFocus.dispose();
    _confirmPasswordFocus.dispose();
    _fadeController.dispose();
    super.dispose();
  }

  // ── İş Mantığı ──────────────────────────────

  /// Her kelimenin baş harfini büyük yap.
  
 // ── İş Mantığı ──────────────────────────────

  /// Her kelimenin baş harfini büyük yap.
  String _capitalize(String str) {
    if (str.isEmpty) return str;
    return str
        .split(' ')
        .map((w) => w.isEmpty ? '' : '${w[0].toUpperCase()}${w.substring(1).toLowerCase()}')
        .join(' ');
  }

  // Java'daki hata yakalama mantığının Flutter karşılığı
  String _mapFirebaseError(String errorCode) {
    switch (errorCode) {
      case 'weak-password':
        return 'Şifre çok zayıf. En az 6 karakter olmalı.';
      case 'email-already-in-use':
        return 'Bu e-posta adresi zaten kullanımda.';
      case 'invalid-email':
        return 'Geçersiz bir e-posta adresi girdiniz.';
      case 'network-request-failed':
        return 'İnternet bağlantınızı kontrol edin.';
      default:
        return 'Bir hata oluştu: $errorCode';
    }
  }

  // ── E-POSTA İLE KAYIT ──
  Future<void> _handleRegister() async {
    FocusScope.of(context).unfocus();

    if (!_contractAccepted) {
      setState(() => _contractError = true);
      _showSnackBar('Devam etmek için kullanıcı sözleşmesini onaylayın.', isError: true);
      return;
    }

    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _isLoading = true);

    final ad = _capitalize(_adController.text.trim());
    final soyad = _capitalize(_soyadController.text.trim());
    final email = _emailController.text.trim();
    final telefon = _phoneController.text.trim();
    final uluslararasiTelefon = telefon.isEmpty ? '' : '+90$telefon';
    final tamAd = '$ad $soyad';

    try {
      // 1. Firebase Authentication'da kullanıcı oluştur
      final credential = await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: email,
        password: _passwordController.text,
      );

      final user = credential.user;
      if (user != null) {
        // 2. Firestore'a Java'daki yapıyla aynı verileri kaydet
        await FirebaseFirestore.instance.collection('users').doc(user.uid).set({
          'email': email,
          'ad': ad,
          'soyad': soyad,
          'telefon': uluslararasiTelefon,
          'tamAd': tamAd,
          'isEmailVerified': false,
          'girisYontemi': 'email',
          'pushToken': OneSignal.User.pushSubscription.id ?? '', // 🔥 YENİ EKLENDİ
          'profilResmiUrl': '',
          'yasalBeyan': "Kullanıcı Sözleşmesi'ni okudum. Yapacağım tüm paylaşımlardan (fotoğraf, yorum, yazı vb.) Türkiye Cumhuriyeti yasaları önünde bizzat sorumlu olduğumu, yasal bir süreçte yetkili mercilerin talebi halinde kayıt bilgilerimin bu mercilerle paylaşılacağını kabul ediyorum.",
          'olusturmaTarihi': FieldValue.serverTimestamp(),
        });

        // 3. Doğrulama e-postası gönder
        await user.sendEmailVerification();
        
        // 4. Oturumu kapat (kullanıcı maili doğrulayıp Login sayfasından girmeli)
        await FirebaseAuth.instance.signOut();

        if (!mounted) return;
        setState(() => _isLoading = false);
        _showSnackBar('Kayıt başarılı! Lütfen e-postanızı doğrulayın.');
        
        Future.delayed(const Duration(milliseconds: 1500), () {
          if (!mounted) return;
          _navigateToLoginWithEmail(email);
        });
      }
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      _showSnackBar(_mapFirebaseError(e.code), isError: true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      _showSnackBar('Beklenmeyen bir hata oluştu.', isError: true);
    }
  }

 // ── GOOGLE İLE KAYIT/GİRİŞ (Yeni V7 Mimarisi) ──
  Future<void> _handleGoogleRegister() async {
    if (!_contractAccepted) {
      setState(() => _contractError = true);
      _showSnackBar('Lütfen önce sözleşmeyi onaylayın.', isError: true);
      return;
    }

    try {
      await GoogleSignIn.instance.initialize();

      final GoogleSignInAccount? googleUser =
          await GoogleSignIn.instance.authenticate();

      if (googleUser == null) {
        return;
      }

      setState(() => _isLoading = true);

      final googleAuth = googleUser.authentication;

      final AuthCredential credential = GoogleAuthProvider.credential(
        idToken: googleAuth.idToken,
      );

      final UserCredential userCredential = await FirebaseAuth.instance.signInWithCredential(credential);
      final User? firebaseUser = userCredential.user;

      if (firebaseUser != null) {
        final uid = firebaseUser.uid;
        
        // Kullanıcı Firestore'da var mı kontrol et
        final docSnapshot = await FirebaseFirestore.instance.collection('users').doc(uid).get();

        if (docSnapshot.exists) {

// Eski kullanıcı ise güncel cihaz token'ını veritabanına yazalım
          await FirebaseFirestore.instance.collection('users').doc(uid).update({
            'pushToken': OneSignal.User.pushSubscription.id ?? '',
          });

          // Eski kullanıcı
          final mevcutAd = docSnapshot.data()?['ad'] ?? '';
          if (!mounted) return;
          _showSnackBar('Hoş geldin, $mevcutAd!');
          // TODO: Akış Sayfasına yönlendir
        } else {
          // Yeni kullanıcı: Bilgileri Firestore'a kaydet
          final ad = googleUser.displayName?.split(' ').first ?? '';
          final soyad = googleUser.displayName?.split(' ').skip(1).join(' ') ?? '';
          final tamAd = googleUser.displayName ?? '';
          final photoUrl = googleUser.photoUrl ?? '';

          await FirebaseFirestore.instance.collection('users').doc(uid).set({
            'email': firebaseUser.email,
            'ad': ad,
            'soyad': soyad,
            'tamAd': tamAd,
            'telefon': '',
            'profilResmiUrl': photoUrl,
            'isEmailVerified': true, 
            'girisYontemi': 'google',
            'pushToken': OneSignal.User.pushSubscription.id ?? '', // 🔥 YENİ EKLENDİ
            'yasalBeyan': "Kullanıcı Sözleşmesi'ni okudum. Yapacağım tüm paylaşımlardan (fotoğraf, yorum, yazı vb.) Türkiye Cumhuriyeti yasaları önünde bizzat sorumlu olduğumu, yasal bir süreçte yetkili mercilerin talebi halinde kayıt bilgilerimin bu mercilerle paylaşılacağını kabul ediyorum.",
            'olusturmaTarihi': FieldValue.serverTimestamp(),
          });

          if (!mounted) return;
          _showSnackBar('Hoş geldin, $ad! Hesabın oluşturuldu.');
          // TODO: Akış Sayfasına yönlendir
        }
      }
    } catch (e) {
      if (!mounted) return;
      _showSnackBar('Google ile giriş başarısız oldu.', isError: true);
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _navigateToLoginWithEmail(String email) {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => LoginScreen(initialEmail: email),
      ),
    );
  }

  void _showSnackBar(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? AppColors.error : AppColors.success,
      ),
    );
  }

  // ── Validatorlar ─────────────────────────────

  String? _validateAd(String? v) {
    if (v == null || v.trim().isEmpty) return 'Ad gerekli';
    return null;
  }

  String? _validateSoyad(String? v) {
    if (v == null || v.trim().isEmpty) return 'Soyad gerekli';
    if (_adController.text.trim().length + v.trim().length >= 24) {
      return 'Ad + Soyad en fazla 23 karakter olabilir';
    }
    return null;
  }

  String? _validateEmail(String? v) {
    if (v == null || v.trim().isEmpty) return 'E-posta gerekli';
    if (!RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$').hasMatch(v)) {
      return 'Geçerli bir e-posta giriniz';
    }
    return null;
  }

  String? _validatePassword(String? v) {
    if (v == null || v.trim().isEmpty) return 'Şifre gerekli';
    if (v.length < 6) return 'En az 6 karakter olmalı';
    return null;
  }

  String? _validateConfirmPassword(String? v) {
    if (v == null || v.trim().isEmpty) return 'Şifre tekrarı gerekli';
    if (v != _passwordController.text) return 'Şifreler eşleşmiyor';
    return null;
  }

  // ── UI ──────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: const _BackButton(),
      ),
      body: FadeTransition(
        opacity: _fadeAnimation,
        child: SlideTransition(
          position: _slideAnimation,
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildHeadline(),
                  const SizedBox(height: 32),
                  _buildNameRow(),
                  const SizedBox(height: 16),
                  AppTextField(
                    controller: _emailController,
                    label: 'E-posta Adresi',
                    prefixIcon: Icons.email_outlined,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    focusNode: _emailFocus,
                    textInputAction: TextInputAction.next,
                    onFieldSubmitted: (_) => _phoneFocus.requestFocus(),
                    validator: _validateEmail,
                  ),
                  const SizedBox(height: 16),
                  AppTextField(
                    controller: _phoneController,
                    label: 'Telefon (İsteğe Bağlı)',
                    prefixIcon: Icons.phone_outlined,
                    keyboardType: TextInputType.phone,
                    prefixText: '+90 ',
                    autofillHints: const [AutofillHints.telephoneNumber],
                    focusNode: _phoneFocus,
                    textInputAction: TextInputAction.next,
                    onFieldSubmitted: (_) => _passwordFocus.requestFocus(),
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(10),
                    ],
                  ),
                  const SizedBox(height: 16),
                  AppTextField(
                    controller: _passwordController,
                    label: 'Şifre',
                    prefixIcon: Icons.lock_outline_rounded,
                    isPassword: true,
                    obscureText: _obscurePassword,
                    onToggleObscure: () =>
                        setState(() => _obscurePassword = !_obscurePassword),
                    autofillHints: const [AutofillHints.newPassword],
                    focusNode: _passwordFocus,
                    textInputAction: TextInputAction.next,
                    onFieldSubmitted: (_) =>
                        _confirmPasswordFocus.requestFocus(),
                    validator: _validatePassword,
                  ),
                  const SizedBox(height: 16),
                  AppTextField(
                    controller: _confirmPasswordController,
                    label: 'Şifre Tekrar',
                    prefixIcon: Icons.lock_outline_rounded,
                    isPassword: true,
                    obscureText: _obscureConfirm,
                    onToggleObscure: () =>
                        setState(() => _obscureConfirm = !_obscureConfirm),
                    autofillHints: const [AutofillHints.newPassword],
                    focusNode: _confirmPasswordFocus,
                    textInputAction: TextInputAction.done,
                    onFieldSubmitted: (_) => _handleRegister(),
                    validator: _validateConfirmPassword,
                  ),
                  const SizedBox(height: 24),
                  _ContractCheckbox(
                    accepted: _contractAccepted,
                    hasError: _contractError,
                    onChanged: (v) => setState(() {
                      _contractAccepted = v ?? false;
                      if (_contractAccepted) _contractError = false;
                    }),
                    onTapText: _showContractDialog,
                  ),
                  const SizedBox(height: 12),
                  const AydinlatmaMetniLink(),
                  const SizedBox(height: 24),
                  PrimaryButton(
                    label: 'Kayıt Ol',
                    onPressed: _isLoading ? null : _handleRegister,
                    isLoading: _isLoading,
                  ),
                  const SizedBox(height: 20),
                  const OrDivider(),
                  const SizedBox(height: 20),
                  SocialButton(
                    label: 'Google ile Devam Et',
                    onPressed: _handleGoogleRegister,
                    iconWidget: const _GoogleIcon(),
                  ),
                  const SizedBox(height: 36),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeadline() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Aramıza Katıl', style: Theme.of(context).textTheme.displayMedium),
        const SizedBox(height: 8),
        Text(
          'Erzurum Kampüs deneyimini yaşamak için hesabını oluştur.',
          style: Theme.of(context)
              .textTheme
              .bodyLarge
              ?.copyWith(color: context.kcSub),
        ),
      ],
    );
  }

  Widget _buildNameRow() {
    return Row(
      children: [
        Expanded(
          child: AppTextField(
            controller: _adController,
            label: 'Ad',
            prefixIcon: Icons.person_outline_rounded,
            textCapitalization: TextCapitalization.words,
            autofillHints: const [AutofillHints.givenName],
            textInputAction: TextInputAction.next,
            onFieldSubmitted: (_) => _soyadFocus.requestFocus(),
            validator: _validateAd,
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: AppTextField(
            controller: _soyadController,
            label: 'Soyad',
            prefixIcon: Icons.person_outline_rounded,
            textCapitalization: TextCapitalization.words,
            autofillHints: const [AutofillHints.familyName],
            focusNode: _soyadFocus,
            textInputAction: TextInputAction.next,
            onFieldSubmitted: (_) => _emailFocus.requestFocus(),
            validator: _validateSoyad,
          ),
        ),
      ],
    );
  }

  // ── Sözleşme Dialog ──────────────────────────
  void _showContractDialog() {
    showDialog(
      context: context,
      builder: (_) => const ContractDialog(),
    ).then((accepted) {
      if (accepted == true) {
        setState(() {
          _contractAccepted = true;
          _contractError = false;
        });
      }
    });
  }
}

// ─────────────────────────────────────────────
// Alt bileşenler — sayfadan ayrıştırıldı
// ─────────────────────────────────────────────

class _BackButton extends StatelessWidget {
  const _BackButton();

  @override
  Widget build(BuildContext context) {
    return IconButton(
      icon: Icon(
        Icons.arrow_back_ios_new_rounded,
        size: 20,
        color: context.kcText,
      ),
      onPressed: () => Navigator.pop(context),
    );
  }
}

class _ContractCheckbox extends StatelessWidget {
  const _ContractCheckbox({
    required this.accepted,
    required this.hasError,
    required this.onChanged,
    required this.onTapText,
  });

  final bool accepted;
  final bool hasError;
  final ValueChanged<bool?> onChanged;
  final VoidCallback onTapText;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SizedBox(
          width: 24,
          height: 24,
          child: Checkbox(
            value: accepted,
            onChanged: onChanged,
            side: BorderSide(
              color: hasError ? AppColors.error : AppColors.border,
              width: 2,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: GestureDetector(
            onTap: onTapText,
            child: Text.rich(
              TextSpan(
                text: 'Kullanıcı ',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: hasError ? AppColors.error : context.kcSub,
                ),
                children: [
                  TextSpan(
                    text: 'Sözleşmesi',
                    style: TextStyle(
                      color: hasError ? AppColors.error : AppColors.accent,
                      fontWeight: FontWeight.w700,
                      decoration: TextDecoration.underline,
                      decorationColor:
                          hasError ? AppColors.error : AppColors.accent,
                    ),
                  ),
                  const TextSpan(text: "'ni okudum ve kabul ediyorum."),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Sözleşme içeriğini gösteren tam ekran dialog.
class ContractDialog extends StatelessWidget {
  const ContractDialog();

  static const _contractText =
      'KULLANICI SÖZLEŞMESİ VE YASAL SORUMLULUK BEYANI\n\n'
      '1. Taraflar ve Amaç\n'
      'Bu uygulama, öğrencilerin iletişim kurmasını sağlayan bir platformdur. '
      'Uygulama yönetimi yalnızca yer sağlayıcı konumundadır.\n\n'
      '2. Kabul Edilemez İçerik ve Sıfır Tolerans\n'
      'Uygulamada aşağıdaki içeriklere ve davranışlara kesinlikle tolerans gösterilmez:\n'
      '• Hakaret, tehdit, taciz veya zorbalık içeren paylaşımlar\n'
      '• Müstehcen, şiddet veya nefret söylemi barındıran içerikler\n'
      '• Spam, yanıltıcı bilgi veya dolandırıcılık amaçlı ilanlar\n'
      '• Başkalarının kişisel bilgilerini izinsiz paylaşmak\n'
      '• Telif hakkı ihlali veya sahte kimlikle işlem yapmak\n\n'
      'Bu tür içerik bildirimleri 24 saat içinde değerlendirilir; '
      'ihlal tespit edildiğinde içerik kaldırılır ve hesap askıya alınır.\n\n'
      '3. İçerik Denetimi\n'
      'Uygulama, kullanıcılara içerikleri şikayet etme ve diğer kullanıcıları '
      'engelleme araçları sunar. Şikayet edilen içerikler ve kullanıcılar '
      'uygulama ekibi tarafından incelenir.\n\n'
      '4. Paylaşım Sorumluluğu\n'
      'Kullanıcı, uygulama içerisinde oluşturduğu profil, paylaştığı gönderi '
      've diğer tüm içeriklerin doğruluğundan bizzat sorumludur.\n\n'
      '5. Yasal Beyan\n'
      'Kullanıcı;\n'
      '• Yaptığı paylaşımların Türkiye Cumhuriyeti yasalarına aykırı olmayacağını,\n'
      '• Kişileri veya kurumları hedef alan, hakaret içeren veya suç teşkil eden '
      'içerikler paylaşmayacağını,\n'
      '• Bu tür bir paylaşım yapması durumunda doğacak tüm maddi, manevi, hukuki '
      've cezai sorumluluğun tamamen kendisine ait olduğunu,\n'
      '• Olası bir yasal süreçte, yetkili mercilerin talebi halinde uygulama '
      'yönetiminin kullanıcının kayıt bilgilerini ve uygulamada tutulan '
      'kayıtları bu mercilerle paylaşacağını\n'
      'peşinen kabul ve beyan eder.\n\n'
      '6. Yaptırım\n'
      'Kurallara uymayan kullanıcıların hesapları uyarı yapılmaksızın süresiz '
      'olarak kapatılıp yasal süreçlere tabi tutulacaktır.\n\n'
      '7. Kişisel Veriler\n'
      'Kişisel verileriniz, 6698 sayılı KVKK kapsamında hazırlanan '
      'Aydınlatma Metni\'nde belirtilen amaçlarla işlenir. Aydınlatma '
      'Metni\'ne aşağıdaki bağlantıdan ulaşabilirsiniz.';

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Başlık
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.accentSoft,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.gavel_rounded,
                    size: 20,
                    color: AppColors.accent,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Kullanıcı Sözleşmesi',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Divider(color: context.kcBord),
            const SizedBox(height: 16),

            // İçerik
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.45,
              ),
              child: SingleChildScrollView(
                child: Text(
                  _contractText,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        height: 1.65,
                        color: context.kcText,
                      ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            const AydinlatmaMetniLink(),
            const SizedBox(height: 20),

            // Aksiyonlar
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context, false),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                    ),
                    child: Text(
                      'Kapat',
                      style: Theme.of(context)
                          .textTheme
                          .titleSmall
                          ?.copyWith(color: AppColors.textSecondary),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: PrimaryButton(
                    label: 'Kabul Ediyorum',
                    height: 48,
                    onPressed: () => Navigator.pop(context, true),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// "Kişisel verileriniz Aydınlatma Metni kapsamında işlenir." bilgilendirmesi.
/// KVKK gereği bir onay kutusu değildir; yalnızca bilgilendirir.
class AydinlatmaMetniLink extends StatelessWidget {
  const AydinlatmaMetniLink({super.key});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: openAydinlatmaMetni,
      child: Text.rich(
        TextSpan(
          style: TextStyle(fontSize: 13, color: context.kcSub, height: 1.4),
          children: const [
            TextSpan(text: 'Kişisel verileriniz '),
            TextSpan(
              text: 'Aydınlatma Metni',
              style: TextStyle(
                color: AppColors.accent,
                fontWeight: FontWeight.w700,
                decoration: TextDecoration.underline,
                decorationColor: AppColors.accent,
              ),
            ),
            TextSpan(text: ' kapsamında işlenir.'),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
class _GoogleIcon extends StatelessWidget {
  const _GoogleIcon();

  static const String _svg = '''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48">
<path fill="#EA4335" d="M24 9.5c3.54 0 6.71 1.22 9.21 3.6l6.85-6.85C35.9 2.38 30.47 0 24 0 14.62 0 6.51 5.38 2.56 13.22l7.98 6.19C12.43 13.72 17.74 9.5 24 9.5z"/>
<path fill="#4285F4" d="M46.98 24.55c0-1.57-.15-3.09-.38-4.55H24v9.02h12.94c-.58 2.96-2.26 5.48-4.78 7.18l7.73 6c4.51-4.18 7.09-10.36 7.09-17.65z"/>
<path fill="#FBBC05" d="M10.53 28.59c-.48-1.45-.76-2.99-.76-4.59s.27-3.14.76-4.59l-7.98-6.19C.92 16.46 0 20.12 0 24c0 3.88.92 7.54 2.56 10.78l7.97-6.19z"/>
<path fill="#34A853" d="M24 48c6.48 0 11.93-2.13 15.89-5.81l-7.73-6c-2.15 1.45-4.92 2.3-8.16 2.3-6.26 0-11.57-4.22-13.47-9.91l-7.98 6.19C6.51 42.62 14.62 48 24 48z"/>
</svg>''';

  @override
  Widget build(BuildContext context) {
    return SvgPicture.string(_svg, width: 22, height: 22);
  }
}