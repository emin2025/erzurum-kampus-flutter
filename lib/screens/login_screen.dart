import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'package:erzurum_kampus/screens/feed_screen.dart';
import 'package:erzurum_kampus/screens/forgot_password_screen.dart';
import 'package:erzurum_kampus/theme/app_colors.dart';
import 'package:erzurum_kampus/widgets/app_buttons.dart';
import 'package:erzurum_kampus/widgets/app_text_field.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:onesignal_flutter/onesignal_flutter.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'register_screen.dart' show RegisterScreen, ContractDialog;

class LoginScreen extends StatefulWidget {
  /// Kayıt ekranından yönlendirilirken e-postayı önceden doldurur.
  const LoginScreen({super.key, this.initialEmail});

  final String? initialEmail;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen>
    with SingleTickerProviderStateMixin {
  // ── Controllers ────────────────────────────
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _emailFocusNode = FocusNode();
  final _passwordFocusNode = FocusNode();

  // ── State ───────────────────────────────────
  bool _isLoading = false;
  bool _isGoogleLoading = false;
  bool _isAppleLoading = false;
  bool _obscurePassword = true;
  bool _showVerificationBanner = false;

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
      duration: const Duration(milliseconds: 700),
    );
    _fadeAnimation = CurvedAnimation(
      parent: _fadeController,
      curve: Curves.easeOut,
    );
    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.06),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _fadeController, curve: Curves.easeOut));

    if (widget.initialEmail != null && widget.initialEmail!.isNotEmpty) {
      _emailController.text = widget.initialEmail!;
      _showVerificationBanner = true;
    }

    _checkCurrentUser();
    _fadeController.forward();
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _emailFocusNode.dispose();
    _passwordFocusNode.dispose();
    _fadeController.dispose();
    super.dispose();
  }

  // ── İş Mantığı ──────────────────────────────

// ── İş Mantığı ──────────────────────────────

  // Firebase hatalarını Türkçeleştirme
  String _mapFirebaseError(String errorCode) {
    switch (errorCode) {
      case 'user-not-found':
        return 'Bu e-posta adresiyle kayıtlı bir hesap bulunamadı.';
      case 'wrong-password':
      case 'invalid-credential':
        return 'E-posta veya şifre hatalı.';
      case 'user-disabled':
        return 'Bu hesap yöneticiler tarafından engellenmiş.';
      case 'too-many-requests':
        return 'Çok fazla başarısız deneme yaptınız. Lütfen daha sonra tekrar deneyin.';
      default:
        return 'Giriş yapılamadı. Lütfen bilgilerinizi kontrol edin.';
    }
  }

  // ── ONESIGNAL TOKEN GÜNCELLEME ──
  Future<void> _updatePushToken(String uid) async {
    var subId = OneSignal.User.pushSubscription.id;

    if (subId == null || subId.isEmpty) {
      await Future.delayed(const Duration(seconds: 5));
      subId = OneSignal.User.pushSubscription.id;
      if (subId == null || subId.isEmpty) return;

      try {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(uid)
            .update({'pushToken': subId});
      } catch (_) {}
      return;
    }

    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .update({'pushToken': subId});
    } catch (_) {}
  }

  // ── 1. OTOMATİK OTURUM KONTROLÜ ──
 // ── 1. OTOMATİK OTURUM KONTROLÜ ──
  void _checkCurrentUser() {
    final user = FirebaseAuth.instance.currentUser;
    // Eğer kullanıcı zaten giriş yapmışsa
    if (user != null) {
      final isSocialLogin = user.providerData.any((p) =>
          p.providerId == 'google.com' || p.providerId == 'apple.com');
      if (user.emailVerified || isSocialLogin) {
        
        // 🔥 UYGULAMAYA OTOMATİK GİRERKEN BİLE TOKENI GÜNCELLE 🔥
        _updatePushToken(user.uid); 
        
        // E-postası doğrulanmışsa veya Google ile girmişse bekletmeden içeri al
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _navigateToFeed();
        });
      } else {
        // E-postası doğrulanmamışsa uyarıyı göster ve oturumu arka planda kapat
        setState(() => _showVerificationBanner = true);
        FirebaseAuth.instance.signOut();
      }
    }
  }
  // ── 2. E-POSTA İLE GİRİŞ ──
  Future<void> _handleEmailLogin() async {
    FocusScope.of(context).unfocus();

    final email = _emailController.text.trim();
    final password = _passwordController.text.trim();

    if (email.isEmpty || password.isEmpty) {
      _showSnackBar('Lütfen tüm alanları doldurunuz.', isError: true);
      return;
    }
    if (!_isValidEmail(email)) {
      _showSnackBar('Geçerli bir e-posta adresi giriniz.', isError: true);
      return;
    }

    setState(() => _isLoading = true);

    try {
      final credential = await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: email,
        password: password,
      );

      if (credential.user?.emailVerified == true) {

        await _updatePushToken(credential.user!.uid);        
        
        if (!mounted) return;
        setState(() => _isLoading = false);
        _navigateToFeed();
      } else {
        setState(() { 
          _showVerificationBanner = true; 
          _isLoading = false; 
        });
        _showSnackBar('Lütfen e-postanızı doğrulayın. Spam klasörünü kontrol etmeyi unutmayın.', isError: true);
        await FirebaseAuth.instance.signOut();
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

  // ── 3. GOOGLE İLE GİRİŞ (V7) ──
  Future<void> _handleGoogleLogin() async {
    FocusScope.of(context).unfocus();
    setState(() => _isGoogleLoading = true);

    try {
      await GoogleSignIn.instance.initialize();

      // v7'de signOut() + authenticate() yerine doğrudan authenticate() kullan.
      // signOut() + authorizationClient.authorizeScopes() çifti Android'de
      // iki ayrı HiddenActivity açarak döngüye yol açıyordu.
      final GoogleSignInAccount? googleUser =
          await GoogleSignIn.instance.authenticate();

      if (googleUser == null) {
        setState(() => _isGoogleLoading = false);
        return;
      }

      final googleAuth = googleUser.authentication;

      final idToken = googleAuth.idToken;
      if (idToken == null) {
        if (!mounted) return;
        _showSnackBar('Google kimlik doğrulaması başarısız oldu. Lütfen tekrar deneyin.', isError: true);
        return;
      }

      final AuthCredential credential = GoogleAuthProvider.credential(
        idToken: idToken,
      );

      final UserCredential userCredential = await FirebaseAuth.instance.signInWithCredential(credential);
      final User? firebaseUser = userCredential.user;

      if (firebaseUser != null) {
        final uid = firebaseUser.uid;
        
        // 🔥 TOKEN'I BURADA BİR KERE ALIYORUZ VE KONSOLA YAZDIRIYORUZ 🔥
        final pushToken = OneSignal.User.pushSubscription.id ?? '';
        
        final docSnapshot = await FirebaseFirestore.instance.collection('users').doc(uid).get();

        if (!docSnapshot.exists) {
          // YENİ KULLANICI: Önce EULA göster
          if (!mounted) return;
          final eulaAccepted = await showDialog<bool>(
            context: context,
            barrierDismissible: false,
            builder: (_) => const ContractDialog(),
          );
          if (eulaAccepted != true) {
            try { await firebaseUser.delete(); } catch (_) {}
            await FirebaseAuth.instance.signOut();
            return;
          }

          final ad = googleUser.displayName?.split(' ').first ?? '';
          final soyad = googleUser.displayName?.split(' ').skip(1).join(' ') ?? '';

          await FirebaseFirestore.instance.collection('users').doc(uid).set({
            'email': firebaseUser.email,
            'ad': ad,
            'soyad': soyad,
            'tamAd': googleUser.displayName ?? '',
            'telefon': '',
            'photoUrl': googleUser.photoUrl ?? '',
            'isEmailVerified': true,
            'girisYontemi': 'google',
            'pushToken': pushToken,
            'yasalBeyan': 'Kullanıcı Sözleşmesi Google girişinde onaylandı.',
            'olusturmaTarihi': FieldValue.serverTimestamp(),
          });
        } else {
          // ESKİ KULLANICI: Zaten hesabı var, sadece yeni token'ı güncelliyoruz
          if (pushToken.isNotEmpty) {
            await FirebaseFirestore.instance.collection('users').doc(uid).update({
              'pushToken': pushToken,
            });
          }
        }

        if (!mounted) return;
        _showSnackBar('Giriş başarılı, yönlendiriliyorsunuz...');
        _navigateToFeed();
      }
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      _showSnackBar(_mapFirebaseError(e.code), isError: true);
    } catch (e) {
      if (!mounted) return;
      final msg = e.toString();
      if (msg.contains('canceled') || msg.contains('cancelled') || msg.contains('cancel')) return;
      _showSnackBar('Google ile giriş yapılırken bir hata oluştu.', isError: true);
    } finally {
      if (mounted) {
        setState(() => _isGoogleLoading = false);
      }
    }
  }


  // ── 4. APPLE İLE GİRİŞ ──
  String _generateNonce([int length = 32]) {
    const chars =
        '0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._';
    final random = Random.secure();
    return List.generate(length, (_) => chars[random.nextInt(chars.length)])
        .join();
  }

  String _sha256ofString(String input) =>
      sha256.convert(utf8.encode(input)).toString();

  Future<void> _handleAppleLogin() async {
    FocusScope.of(context).unfocus();
    setState(() => _isAppleLoading = true);

    try {
      final rawNonce = _generateNonce();
      final nonce = _sha256ofString(rawNonce);

      final appleCredential = await SignInWithApple.getAppleIDCredential(
        scopes: [
          AppleIDAuthorizationScopes.email,
          AppleIDAuthorizationScopes.fullName,
        ],
        nonce: nonce,
      );

      final identityToken = appleCredential.identityToken;
      if (identityToken == null || identityToken.isEmpty) {
        if (!mounted) return;
        _showSnackBar('Apple kimlik doğrulaması başarısız oldu. Lütfen tekrar deneyin.', isError: true);
        return;
      }

      final oauthCredential = OAuthProvider('apple.com').credential( idToken: identityToken, rawNonce: rawNonce, accessToken: appleCredential.authorizationCode, );

      final userCredential =
          await FirebaseAuth.instance.signInWithCredential(oauthCredential);
      final firebaseUser = userCredential.user;

      if (firebaseUser == null) {
        if (!mounted) return;
        _showSnackBar('Firebase oturumu açılamadı. Lütfen tekrar deneyin.', isError: true);
        return;
      }

      final uid = firebaseUser.uid;
      final pushToken = OneSignal.User.pushSubscription.id ?? '';

      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .get();

      if (!doc.exists) {
        // YENİ KULLANICI: Önce EULA göster
        if (!mounted) return;
        final eulaAccepted = await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (_) => const ContractDialog(),
        );
        if (eulaAccepted != true) {
          try { await firebaseUser.delete(); } catch (_) {}
          await FirebaseAuth.instance.signOut();
          return;
        }

        final givenName = appleCredential.givenName ?? '';
        final familyName = appleCredential.familyName ?? '';
        await FirebaseFirestore.instance
            .collection('users')
            .doc(uid)
            .set({
          'email': firebaseUser.email ?? appleCredential.email ?? '',
          'ad': givenName,
          'soyad': familyName,
          'tamAd': '$givenName $familyName'.trim(),
          'telefon': '',
          'photoUrl': '',
          'isEmailVerified': true,
          'girisYontemi': 'apple',
          'pushToken': pushToken,
          'yasalBeyan': 'Kullanıcı Sözleşmesi Apple girişinde onaylandı.',
          'olusturmaTarihi': FieldValue.serverTimestamp(),
        });
      } else if (pushToken.isNotEmpty) {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(uid)
            .update({'pushToken': pushToken});
      }

      if (!mounted) return;
      _showSnackBar('Apple ile giriş başarılı!');
      _navigateToFeed();
    } on SignInWithAppleAuthorizationException catch (e) {
      if (e.code == AuthorizationErrorCode.canceled) return;
      if (!mounted) return;
      _showSnackBar('Apple girişi başarısız oldu: ${e.message}', isError: true);
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      _showSnackBar(_mapFirebaseError(e.code), isError: true);
    } catch (e) {
      if (!mounted) return;
      _showSnackBar('Hata: $e', isError: true);
    } finally {
      if (mounted) setState(() => _isAppleLoading = false);
    }
  }

  void _navigateToFeed() {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const FeedScreen()),
    );
  }

  bool _isValidEmail(String email) =>
      RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$').hasMatch(email);

  void _showSnackBar(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? AppColors.error : AppColors.success,
      ),
    );
  }

  // ── UI ──────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: FadeTransition(
          opacity: _fadeAnimation,
          child: SlideTransition(
            position: _slideAnimation,
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 48),
                  _AppLogo(),
                  const SizedBox(height: 36),
                  _buildHeadline(),
                  const SizedBox(height: 32),
                  if (_showVerificationBanner) ...[
                    _VerificationBanner(),
                    const SizedBox(height: 20),
                  ],
                  AppTextField(
                    controller: _emailController,
                    label: 'E-posta Adresi',
                    prefixIcon: Icons.email_outlined,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    focusNode: _emailFocusNode,
                    textInputAction: TextInputAction.next,
                    onFieldSubmitted: (_) => _passwordFocusNode.requestFocus(),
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
                    autofillHints: const [AutofillHints.password],
                    focusNode: _passwordFocusNode,
                    textInputAction: TextInputAction.done,
                    onFieldSubmitted: (_) => _handleEmailLogin(),
                  ),
                  const SizedBox(height: 8),
                  _buildForgotPassword(),
                  const SizedBox(height: 28),
                  PrimaryButton(
                    label: 'Giriş Yap',
                    onPressed: (_isLoading || _isGoogleLoading || _isAppleLoading)
                        ? null
                        : _handleEmailLogin,
                    isLoading: _isLoading,
                  ),
                  const SizedBox(height: 24),
                  const OrDivider(),
                  const SizedBox(height: 24),
                  SocialButton(
                    label: 'Google ile Giriş Yap',
                    isLoading: _isGoogleLoading,
                    onPressed: (_isLoading || _isGoogleLoading || _isAppleLoading)
                        ? null
                        : _handleGoogleLogin,
                    iconWidget: _GoogleIcon(),
                  ),
                  if (Platform.isIOS || Platform.isMacOS) ...[
                    const SizedBox(height: 12),
                    SocialButton(
                      label: 'Apple ile Giriş Yap',
                      isLoading: _isAppleLoading,
                      onPressed: (_isLoading || _isGoogleLoading || _isAppleLoading)
                          ? null
                          : _handleAppleLogin,
                      iconWidget: Icon(
                        Icons.apple,
                        size: 26,
                        color: Theme.of(context).brightness == Brightness.dark
                            ? Colors.white
                            : Colors.black,
                      ),
                    ),
                  ],
                  const SizedBox(height: 40),
                  _buildRegisterLink(),
                  const SizedBox(height: 24),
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
        Text(
          'Hoş Geldin',
          style: Theme.of(context).textTheme.displayMedium,
        ),
        const SizedBox(height: 8),
        Text(
          'Erzurum Kampüs dünyasına giriş yap.',
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                color: context.kcSub,
              ),
        ),
      ],
    );
  }

 Widget _buildForgotPassword() {
    return Align(
      alignment: Alignment.centerRight,
      child: TextButton(
        onPressed: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const ForgotPasswordScreen()),
          );
        },
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        child: const Text(
          'Şifremi Unuttum',
          style: TextStyle(
            color: AppColors.accent,
            fontWeight: FontWeight.w600,
            fontSize: 14,
          ),
        ),
      ),
    );
  }

  Widget _buildRegisterLink() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          'Hesabın yok mu?',
          style: Theme.of(context)
              .textTheme
              .bodyMedium
              ?.copyWith(color: context.kcSub),
        ),
        TextButton(
          onPressed: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const RegisterScreen()),
            );
          },
          child: const Text(
            'Kayıt Ol',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: AppColors.accent,
              fontSize: 14,
            ),
          ),
        ),
      ],
    );
  }
}

// ── Ayrı küçük widget'lar ─────────────────────

/// Uygulama logosu — _LoginScreenState dışına çıkarıldı, const widget.
class _AppLogo extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 68,
      height: 68,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF312E81), Color(0xFF6366F1)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppColors.accentGlow,
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: const Icon(
        Icons.school_rounded,
        size: 34,
        color: Colors.white,
      ),
    );
  }
}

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

/// E-posta doğrulama uyarı afişi.
class _VerificationBanner extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final isDark = context.isDark;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF2D1F00) : AppColors.warningSoft,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.warning.withOpacity(0.4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.mark_email_unread_outlined,
              size: 20, color: AppColors.warning),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'E-postanıza gönderilen doğrulama linkine tıklayarak hesabınızı onaylayın. Spam klasörünüzü de kontrol edin.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: context.kcText,
                    fontWeight: FontWeight.w500,
                    height: 1.5,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}