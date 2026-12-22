import 'dart:async';

import 'package:erzurum_kampus/core/dostca_hata.dart';
import 'package:erzurum_kampus/giris/ekranlar/sifre_sifirla_ekrani.dart';
import 'package:erzurum_kampus/theme/app_colors.dart';
import 'package:erzurum_kampus/widgets/app_buttons.dart';
import 'package:erzurum_kampus/widgets/app_text_field.dart';
import 'package:erzurum_kampus/widgets/kampus_bildirim.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// E-posta ve şifreyle giren kullanıcının şifresini değiştirmesi.
class SifreDegismeEkrani extends StatefulWidget {
  const SifreDegismeEkrani({super.key, @visibleForTesting this.auth});

  final FirebaseAuth? auth;

  /// Google ya da Apple ile giren kullanıcının uygulamada şifresi yoktur;
  /// menüde bu sayfa ona gösterilmez.
  static bool kullanilabilir(User? k) =>
      k?.providerData.any((p) => p.providerId == 'password') ?? false;

  @override
  State<SifreDegismeEkrani> createState() => _SifreDegismeEkraniState();
}

class _SifreDegismeEkraniState extends State<SifreDegismeEkrani> {
  late final FirebaseAuth _auth = widget.auth ?? FirebaseAuth.instance;
  final _form = GlobalKey<FormState>();
  final _eski = TextEditingController();
  final _yeni = TextEditingController();
  final _tekrar = TextEditingController();

  bool _otoDenetim = false;
  bool _kaydediliyor = false;

  /// Sunucunun reddettiği şifre: alan değişene kadar hatası altında durur.
  String? _reddedilenEski;

  @override
  void dispose() {
    _eski.dispose();
    _yeni.dispose();
    _tekrar.dispose();
    super.dispose();
  }

  Future<void> _guncelle() async {
    FocusScope.of(context).unfocus();
    final k = _auth.currentUser;
    if (k == null || k.email == null || _kaydediliyor) return;
    if (!_form.currentState!.validate()) {
      setState(() => _otoDenetim = true);
      return;
    }

    setState(() => _kaydediliyor = true);
    try {
      // Kayıt ve giriş şifreyi olduğu gibi kullanır; burada da kırpılmaz.
      await k.reauthenticateWithCredential(EmailAuthProvider.credential(
        email: k.email!,
        password: _eski.text,
      ));
      await k.updatePassword(_yeni.text);
      TextInput.finishAutofillContext(); // telefon yeni şifreyi kaydetsin
      KampusToast.basari(
        'Şifren değişti',
        mesaj: 'Bir sonraki girişte yeni şifreni kullan.',
        ikon: Icons.lock_reset_rounded,
      );
      if (mounted) Navigator.pop(context);
      return;
    } on FirebaseAuthException catch (e) {
      debugPrint('Şifre değiştirilemedi: ${e.code}');
      if (e.code == 'wrong-password' || e.code == 'invalid-credential') {
        _reddedilenEski = _eski.text;
        HapticFeedback.mediumImpact();
      } else {
        KampusToast.hata('Şifren değiştirilemedi', mesaj: _mesaj(e));
      }
    } catch (e) {
      debugPrint('Şifre değiştirilemedi: $e');
      KampusToast.hata('Şifren değiştirilemedi', mesaj: DostcaHata.metin(e));
    }
    if (!mounted) return;
    setState(() {
      _kaydediliyor = false;
      _otoDenetim = true;
    });
    _form.currentState!.validate();
  }

  static String _mesaj(FirebaseAuthException e) => switch (e.code) {
        'weak-password' => 'Yeni şifre çok kolay tahmin edilir. Biraz daha uzun seç.',
        'too-many-requests' =>
          'Çok fazla deneme yapıldı. Biraz bekleyip tekrar dener misin?',
        'requires-recent-login' =>
          'Güvenliğin için çıkış yapıp yeniden girmen gerekiyor.',
        _ => DostcaHata.metin(e),
      };

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_kaydediliyor,
      child: Scaffold(
        backgroundColor: context.kcBg,
        appBar: AppBar(
          elevation: 0,
          centerTitle: true,
          title: const Text(
            'Şifre İşlemleri',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
          ),
          leading: IconButton(
            tooltip: 'Geri',
            icon: const Icon(Icons.arrow_back_ios_new_rounded),
            onPressed: () => Navigator.maybePop(context),
          ),
        ),
        body: GestureDetector(
          onTap: () => FocusScope.of(context).unfocus(),
          child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
            child: AutofillGroup(
              child: Form(
                key: _form,
                autovalidateMode: _otoDenetim
                    ? AutovalidateMode.onUserInteraction
                    : AutovalidateMode.disabled,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: context.kcVurguZemin,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(Icons.lock_reset_rounded,
                            size: 56, color: context.kcVurgu),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'Şifreni değiştir',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 21,
                        letterSpacing: -0.4,
                        fontWeight: FontWeight.w800,
                        color: context.kcText,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Önce şu anki şifreni, sonra yenisini yaz.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 14, color: context.kcSub),
                    ),
                    const SizedBox(height: 32),
                    const FormBasligi('Şu anki şifren'),
                    const SizedBox(height: 10),
                    AppTextField(
                      controller: _eski,
                      hint: 'Giriş yaparken kullandığın şifre',
                      prefixIcon: Icons.lock_outline_rounded,
                      isPassword: true,
                      enabled: !_kaydediliyor,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.password],
                      validator: (v) {
                        if ((v ?? '').isEmpty) return 'Şu anki şifreni yaz.';
                        if (v == _reddedilenEski) return 'Bu şifre doğru değil.';
                        return null;
                      },
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: _kaydediliyor
                            ? null
                            : () => Navigator.push(
                                  context,
                                  MaterialPageRoute<void>(
                                    builder: (_) => SifreSifirlaEkrani(
                                      eposta: _auth.currentUser?.email,
                                    ),
                                  ),
                                ),
                        style: TextButton.styleFrom(
                          minimumSize: const Size(0, 44),
                          foregroundColor: context.kcVurgu,
                        ),
                        child: const Text('Şifremi unuttum'),
                      ),
                    ),
                    const SizedBox(height: 10),
                    const FormBasligi('Yeni şifren'),
                    const SizedBox(height: 10),
                    AppTextField(
                      controller: _yeni,
                      hint: 'En az 6 karakter',
                      prefixIcon: Icons.lock_outline_rounded,
                      isPassword: true,
                      enabled: !_kaydediliyor,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.newPassword],
                      validator: (v) {
                        final s = v ?? '';
                        if (s.isEmpty) return 'Yeni şifreni yaz.';
                        if (s.length < 6) return 'En az 6 karakter olsun.';
                        if (s == _eski.text) return 'Şu ankinden farklı bir şifre seç.';
                        return null;
                      },
                    ),
                    const SizedBox(height: 14),
                    AppTextField(
                      controller: _tekrar,
                      hint: 'Yeni şifreni bir kez daha yaz',
                      prefixIcon: Icons.lock_outline_rounded,
                      isPassword: true,
                      enabled: !_kaydediliyor,
                      textInputAction: TextInputAction.done,
                      autofillHints: const [AutofillHints.newPassword],
                      onFieldSubmitted: (_) => _guncelle(),
                      validator: (v) {
                        if ((v ?? '').isEmpty) return 'Yeni şifreni bir kez daha yaz.';
                        if (v != _yeni.text) return 'İki şifre aynı değil.';
                        return null;
                      },
                    ),
                    const SizedBox(height: 28),
                    PrimaryButton(
                      label: 'Şifreyi Güncelle',
                      isLoading: _kaydediliyor,
                      onPressed: _guncelle,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
