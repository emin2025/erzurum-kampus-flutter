import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:image_picker/image_picker.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import '../theme/app_colors.dart';
import 'login_screen.dart';

class ProfilDuzenle extends StatefulWidget {
  const ProfilDuzenle({super.key});

  @override
  State<ProfilDuzenle> createState() => _ProfilDuzenleState();
}

class _ProfilDuzenleState extends State<ProfilDuzenle> with SingleTickerProviderStateMixin {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseStorage _storage = FirebaseStorage.instance;
  final ImagePicker _picker = ImagePicker();

  final _formKey = GlobalKey<FormState>();

  // Kontrolcüler
  final TextEditingController _adController = TextEditingController();
  final TextEditingController _soyadController = TextEditingController();
  final TextEditingController _telefonController = TextEditingController();
  final TextEditingController _bolumController = TextEditingController();
  final TextEditingController _bioController = TextEditingController();

  User? _currentUser;
  bool _isLoading = true;
  bool _isSaving = false;
  bool _isDeleting = false;
  
  String? _mevcutProfilUrl;
  File? _secilenResim;

  late AnimationController _animController;
  late Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();
    _currentUser = _auth.currentUser;
    
    // Sayfa açılış animasyonu
    _animController = AnimationController(vsync: this, duration: const Duration(milliseconds: 600));
    _fadeAnimation = CurvedAnimation(parent: _animController, curve: Curves.easeOut);
    
    _kullaniciVerileriniCek();
  }

  @override
  void dispose() {
    _adController.dispose();
    _soyadController.dispose();
    _telefonController.dispose();
    _bolumController.dispose();
    _bioController.dispose();
    _animController.dispose();
    super.dispose();
  }

  // ─── VERİ ÇEKME ─────────────────────────────────────────────────────────────
  Future<void> _kullaniciVerileriniCek() async {
    if (_currentUser == null) return;
    try {
      final doc = await _db.collection('users').doc(_currentUser!.uid).get();
      if (doc.exists && mounted) {
        final data = doc.data()!;
        setState(() {
          _adController.text = data['ad'] ?? '';
          _soyadController.text = data['soyad'] ?? '';
          _telefonController.text = data['telefon'] ?? '';
          _bolumController.text = data['bolum'] ?? '';
          _bioController.text = data['bio'] ?? '';
          _mevcutProfilUrl = data['profilResmiUrl'];
          _isLoading = false;
        });
        _animController.forward(); // Veriler gelince animasyonla göster
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // ─── RESİM SEÇME ────────────────────────────────────────────────────────────
  Future<void> _resimSec(ImageSource source) async {
    try {
      final pickedFile = await _picker.pickImage(
        source: source,
        imageQuality: 70, // Optimize edilmiş boyut
      );
      if (pickedFile != null && mounted) {
        setState(() {
          _secilenResim = File(pickedFile.path);
        });
      }
    } catch (e) {
    }
  }

  void _resimSecenekleriniGoster() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        padding: const EdgeInsets.all(24),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2))),
            const SizedBox(height: 24),
            const Text('Profil Fotoğrafı Seç', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _ModalButton(icon: Icons.camera_alt_rounded, label: 'Kamera', color: AppColors.accent, onTap: () {
                  Navigator.pop(context);
                  _resimSec(ImageSource.camera);
                }),
                _ModalButton(icon: Icons.photo_library_rounded, label: 'Galeri', color: Colors.blueAccent, onTap: () {
                  Navigator.pop(context);
                  _resimSec(ImageSource.gallery);
                }),
              ],
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  // ─── VERİ KAYDETME ──────────────────────────────────────────────────────────
  Future<void> _profiliKaydet() async {
    if (!_formKey.currentState!.validate()) return;
    if (_currentUser == null) return;

    setState(() => _isSaving = true);

    try {
      String? yeniResimUrl = _mevcutProfilUrl;

      // 1. Eğer yeni resim seçildiyse Storage'a yükle
      if (_secilenResim != null) {
        final ref = _storage.ref().child('profil_images/${_currentUser!.uid}_.jpg');
        await ref.putFile(_secilenResim!);
        yeniResimUrl = await ref.getDownloadURL();
      }

      // 2. Firestore'u güncelle
      await _db.collection('users').doc(_currentUser!.uid).update({
        'ad': _adController.text.trim(),
        'soyad': _soyadController.text.trim(),
        'telefon': _telefonController.text.trim(),
        'bolum': _bolumController.text.trim(),
        'bio': _bioController.text.trim(),
        if (yeniResimUrl != null) 'profilResmiUrl': yeniResimUrl,
        'sonGuncelleme': FieldValue.serverTimestamp(),
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Profiliniz başarıyla güncellendi! 🎉', style: TextStyle(fontWeight: FontWeight.bold)),
            backgroundColor: AppColors.success,
            behavior: SnackBarBehavior.floating,
          ),
        );
        Navigator.pop(context); // Düzenleme sayfasından çık
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Hata oluştu: $e'), backgroundColor: Colors.redAccent),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  // ─── HESAP SİLME ────────────────────────────────────────────────────────────

  String _generateNonce([int length = 32]) {
    const chars =
        '0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._';
    final random = Random.secure();
    return List.generate(length, (_) => chars[random.nextInt(chars.length)])
        .join();
  }

  String _sha256ofString(String input) =>
      sha256.convert(utf8.encode(input)).toString();

  Future<String?> _showPasswordDialog() {
    return showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const _PasswordConfirmDialog(),
    );
  }

  Future<void> _deleteCollection(CollectionReference coll) async {
    final snap = await coll.get();
    for (final doc in snap.docs) {
      await doc.reference.delete();
    }
  }

  Future<void> _hesabiSil() async {
    final user = _auth.currentUser;
    if (user == null) return;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.red.shade50,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.delete_forever_rounded,
                color: Colors.red, size: 24),
          ),
          const SizedBox(width: 12),
          const Text('Hesabı Sil',
              style: TextStyle(fontWeight: FontWeight.w800)),
        ]),
        content: const Text(
          'Bu işlem geri alınamaz!\n\n'
          '• Profiliniz kalıcı olarak silinecek\n'
          '• Tüm ilanlarınız kaldırılacak\n'
          '• Favorileriniz ve mesajlarınız silinecek\n\n'
          'Hesabınızı kalıcı olarak silmek istiyor musunuz?',
          style: TextStyle(height: 1.6),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Vazgeç',
                style: TextStyle(color: AppColors.textSecondary)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red, foregroundColor: Colors.white),
            child: const Text('Hesabı Sil'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;

    final providers = user.providerData.map((p) => p.providerId).toList();
    AuthCredential? credential;

    try {
      if (providers.contains('password')) {
        final password = await _showPasswordDialog();
        if (password == null || password.isEmpty || !mounted) return;
        credential = EmailAuthProvider.credential(
          email: user.email ?? '',
          password: password,
        );
      } else if (providers.contains('google.com')) {
        await GoogleSignIn.instance.initialize();
        final googleUser = await GoogleSignIn.instance.authenticate();
        if (googleUser == null || !mounted) return;
        credential = GoogleAuthProvider.credential(
            idToken: googleUser.authentication.idToken);
      } else if (providers.contains('apple.com')) {
        final rawNonce = _generateNonce();
        final nonce = _sha256ofString(rawNonce);
        final appleCredential = await SignInWithApple.getAppleIDCredential(
          scopes: [AppleIDAuthorizationScopes.email],
          nonce: nonce,
        );
        final identityToken = appleCredential.identityToken;
        if (identityToken == null || !mounted) return;
        credential = OAuthProvider('apple.com').credential(
          idToken: identityToken,
          rawNonce: rawNonce,
          accessToken: appleCredential.authorizationCode,
        );
      }
    } on SignInWithAppleAuthorizationException catch (e) {
      if (e.code == AuthorizationErrorCode.canceled) return;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Kimlik doğrulaması başarısız: ${e.message}'),
          backgroundColor: Colors.red,
        ));
      }
      return;
    } catch (e) {
      final msg = e.toString();
      if (msg.contains('canceled') || msg.contains('cancel')) return;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Kimlik doğrulaması başarısız: $e'),
          backgroundColor: Colors.red,
        ));
      }
      return;
    }

    if (credential != null) {
      try {
        await user.reauthenticateWithCredential(credential);
      } on FirebaseAuthException catch (e) {
        if (!mounted) return;
        final msg = (e.code == 'wrong-password' ||
                e.code == 'invalid-credential')
            ? 'Şifre hatalı. Lütfen tekrar deneyin.'
            : 'Kimlik doğrulaması başarısız: ${e.message}';
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(msg), backgroundColor: Colors.red));
        return;
      }
    }

    if (!mounted) return;
    setState(() => _isDeleting = true);

    try {
      final uid = user.uid;
      await _deleteCollection(
          _db.collection('users').doc(uid).collection('blockedUsers'));
      await _deleteCollection(
          _db.collection('users').doc(uid).collection('favorites'));
      final postsSnap = await _db
          .collection('Posts')
          .where('userId', isEqualTo: uid)
          .get();
      for (final doc in postsSnap.docs) {
        await doc.reference.delete();
      }
      await _db.collection('users').doc(uid).delete();
      await user.delete();

      if (!mounted) return;
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const LoginScreen()),
        (route) => false,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isDeleting = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Hesap silinemedi: $e'),
        backgroundColor: Colors.red,
        behavior: SnackBarBehavior.floating,
      ));
    }
  }

  // ─── EKRAN ÇİZİMİ (UI) ──────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        title: Text('Profili Düzenle', style: TextStyle(color: context.kcText, fontWeight: FontWeight.bold, fontSize: 18)),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: AppColors.textPrimary),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Stack(
        children: [
          if (_isLoading)
            const Center(child: CircularProgressIndicator(color: AppColors.accent))
          else
            FadeTransition(
              opacity: _fadeAnimation,
              child: GestureDetector(
                onTap: () => FocusScope.of(context).unfocus(),
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      children: [
                        // Avatar Bölümü
                        Center(
                          child: Stack(
                            alignment: Alignment.bottomRight,
                            children: [
                              Hero(
                                tag: 'profile_avatar',
                                child: Container(
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(color: AppColors.accent.withOpacity(0.2), width: 4),
                                    boxShadow: [
                                      BoxShadow(color: AppColors.accent.withOpacity(0.15), blurRadius: 24, offset: const Offset(0, 8)),
                                    ],
                                  ),
                                 child: CircleAvatar(
                                    radius: 60,
                                    backgroundColor: Colors.grey.shade100,
                                    backgroundImage: _secilenResim != null
                                        ? FileImage(_secilenResim!) as ImageProvider
                                        : (_mevcutProfilUrl != null && _mevcutProfilUrl!.isNotEmpty
                                            ? CachedNetworkImageProvider(_mevcutProfilUrl!) // 🔥 CACHE SİSTEMİ EKLENDİ
                                            : null),
                                    child: (_secilenResim == null && (_mevcutProfilUrl == null || _mevcutProfilUrl!.isEmpty))
                                        ? const Icon(Icons.person_rounded, size: 50, color: Colors.grey)
                                        : null,
                                  ),
                                ),
                              ),
                              GestureDetector(
                                onTap: _resimSecenekleriniGoster,
                                child: Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: AppColors.accent,
                                    shape: BoxShape.circle,
                                    border: Border.all(color: Colors.white, width: 3),
                                    boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 8)],
                                  ),
                                  child: const Icon(Icons.camera_alt_rounded, color: Colors.white, size: 20),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 32),

                        // Form Alanları
                        _buildSectionTitle('Kişisel Bilgiler'),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(child: _buildTextField(controller: _adController, label: 'Ad', icon: Icons.person_outline_rounded)),
                            const SizedBox(width: 16),
                            Expanded(child: _buildTextField(controller: _soyadController, label: 'Soyad')),
                          ],
                        ),
                        const SizedBox(height: 16),
                        _buildTextField(
                          controller: _bolumController,
                          label: 'Bölüm / Fakülte',
                          icon: Icons.school_outlined,
                        ),
                        const SizedBox(height: 16),
                        _buildTextField(
                          controller: _telefonController,
                          label: 'Telefon Numarası',
                          icon: Icons.phone_outlined,
                          keyboardType: TextInputType.phone,
                        ),

                        const SizedBox(height: 32),
                        _buildSectionTitle('Hakkımda'),
                        const SizedBox(height: 16),
                        _buildTextField(
                          controller: _bioController,
                          label: 'Kendinizden bahsedin...',
                          icon: Icons.edit_note_rounded,
                          maxLines: 4,
                          maxLength: 150,
                        ),

                        const SizedBox(height: 40),

                        // Kaydet Butonu
                        SizedBox(
                          width: double.infinity,
                          height: 56,
                          child: ElevatedButton(
                            onPressed: _isSaving ? null : _profiliKaydet,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.accent,
                              foregroundColor: Colors.white,
                              elevation: 8,
                              shadowColor: AppColors.accent.withOpacity(0.4),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                            ),
                            child: _isSaving
                                ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 3))
                                : const Text('Değişiklikleri Kaydet', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, letterSpacing: 0.5)),
                          ),
                        ),
                        const SizedBox(height: 48),

                        // ── Hesap Yönetimi ──
                        _buildSectionTitle('Hesap Yönetimi'),
                        const SizedBox(height: 12),
                        Container(
                          width: double.infinity,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                                color: Colors.grey.shade200, width: 1.5),
                          ),
                          child: ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 4),
                            leading: Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: Colors.red.shade50,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(Icons.delete_outline_rounded,
                                  color: Colors.red.shade400, size: 20),
                            ),
                            title: Text(
                              'Hesabı Sil',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: Colors.red.shade400,
                              ),
                            ),
                            subtitle: const Text(
                              'Hesabınız ve tüm verileriniz kalıcı olarak silinir.',
                              style: TextStyle(
                                  fontSize: 11,
                                  color: AppColors.textMuted),
                            ),
                            trailing: Icon(Icons.chevron_right_rounded,
                                color: Colors.grey.shade400),
                            onTap: _hesabiSil,
                          ),
                        ),

                        const SizedBox(height: 40),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          if (_isDeleting)
            Container(
              color: Colors.black54,
              child: const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(color: Colors.white),
                    SizedBox(height: 16),
                    Text(
                      'Hesap siliniyor...',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ─── TASARIM YARDIMCILARI ───────────────────────────────────────────────────

  Widget _buildSectionTitle(String title) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Text(
        title,
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppColors.textPrimary, letterSpacing: 0.5),
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    IconData? icon,
    TextInputType keyboardType = TextInputType.text,
    int maxLines = 1,
    int? maxLength,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      maxLines: maxLines,
      maxLength: maxLength,
      style: const TextStyle(fontWeight: FontWeight.w500, color: AppColors.textPrimary),
      validator: (value) {
        if (label == 'Ad' || label == 'Soyad') {
          if (value == null || value.trim().isEmpty) return 'Bu alan boş bırakılamaz';
        }
        return null;
      },
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: AppColors.textSecondary),
        prefixIcon: icon != null ? Icon(icon, color: AppColors.textMuted) : null,
        filled: true,
        fillColor: Colors.white,
        counterText: "", // maxLength altındaki sayacı gizler (isteğe bağlı)
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: Colors.grey.shade200, width: 1.5),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppColors.accent, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Colors.redAccent, width: 1.5),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Colors.redAccent, width: 2),
        ),
      ),
    );
  }
}

// Bottom Sheet içindeki buton tasarımı
class _ModalButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _ModalButton({required this.icon, required this.label, required this.color, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: color.withOpacity(0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color, size: 32),
          ),
          const SizedBox(height: 8),
          Text(label, style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.textPrimary)),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  Şifre onay diyaloğu — kendi StatefulWidget'ı olduğu için controller
//  lifecycle'ı güvenli yönetilir, StatefulBuilder karmaşası yoktur.
// ─────────────────────────────────────────────────────────────────────────────
class _PasswordConfirmDialog extends StatefulWidget {
  const _PasswordConfirmDialog();

  @override
  State<_PasswordConfirmDialog> createState() => _PasswordConfirmDialogState();
}

class _PasswordConfirmDialogState extends State<_PasswordConfirmDialog> {
  late final TextEditingController _ctrl;
  bool _obscure = true;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: const Text('Kimliğinizi Doğrulayın',
          style: TextStyle(fontWeight: FontWeight.w800)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Hesabınızı silmek için şifrenizi girin.',
            style: TextStyle(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _ctrl,
            obscureText: _obscure,
            autofocus: true,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) {
              if (_ctrl.text.trim().isEmpty) return;
              Navigator.pop(context, _ctrl.text.trim());
            },
            decoration: InputDecoration(
              hintText: 'Şifreniz',
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12)),
              suffixIcon: IconButton(
                icon: Icon(
                    _obscure ? Icons.visibility_off : Icons.visibility,
                    size: 20),
                onPressed: () => setState(() => _obscure = !_obscure),
              ),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('İptal',
              style: TextStyle(color: AppColors.textSecondary)),
        ),
        ElevatedButton(
          onPressed: () {
            if (_ctrl.text.trim().isEmpty) return;
            Navigator.pop(context, _ctrl.text.trim());
          },
          style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red, foregroundColor: Colors.white),
          child: const Text('Onayla'),
        ),
      ],
    );
  }
}