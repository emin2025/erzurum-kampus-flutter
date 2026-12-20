
import 'package:cached_network_image/cached_network_image.dart';
import 'package:erzurum_kampus/screens/InboxScreen.dart';
import 'package:erzurum_kampus/notlar/ekranlar/notlar_ekrani.dart';
import 'package:erzurum_kampus/notlar/ekranlar/notlarim_ekrani.dart';
import 'package:erzurum_kampus/screens/ProfilDuzenle.dart';
import 'package:erzurum_kampus/screens/Sifre_Degisme_Ekrani.dart';
import 'package:erzurum_kampus/giris/ekranlar/giris_ekrani.dart';
import 'package:erzurum_kampus/giris/sozlesme.dart';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:onesignal_flutter/onesignal_flutter.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/legal_service.dart';
import '../services/profil_fotografi.dart';
import '../services/theme_service.dart';
import '../theme/app_colors.dart';

import 'ProfileScreen.dart';

/// Ekranın sağından kayarak açılan özel seçenekler menüsü (Java'daki DialogSlideFromRight)
void showOptionsSideMenu(BuildContext context, {required String paylasimTuru}) {
  showGeneralDialog(
    context: context,
    barrierDismissible: true,
    barrierLabel: "Seçenekler Menüsü",
    barrierColor: Colors.black.withOpacity(0.5), // Arka plan karartması
    transitionDuration: const Duration(milliseconds: 350), // Kayma hızı
    pageBuilder: (context, animation, secondaryAnimation) {
      final bgColor = Theme.of(context).scaffoldBackgroundColor;
      return Align(
        alignment: Alignment.centerRight,
        child: Material(
          elevation: 16,
          color: bgColor,
          borderRadius: const BorderRadius.horizontal(left: Radius.circular(28)),
          clipBehavior: Clip.antiAlias,
          child: SizedBox(
            width: MediaQuery.of(context).size.width * 0.75,
            height: MediaQuery.of(context).size.height,
            child: _OptionsMenuContent(tur: paylasimTuru),
          ),
        ),
      );
    },
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      // Sağdan sola kayma animasyonu
      return SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(1, 0),
          end: Offset.zero,
        ).animate(CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
        )),
        child: child,
      );
    },
  );
}

class _OptionsMenuContent extends StatefulWidget {
  final String tur;
  const _OptionsMenuContent({required this.tur});

  @override
  State<_OptionsMenuContent> createState() => _OptionsMenuContentState();
}

class _OptionsMenuContentState extends State<_OptionsMenuContent> {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  User? _currentUser;
  bool _isLoading = true;

  String _userName = 'Kullanıcı';
  String _userEmail = '';
  String? _profileImageUrl;

  @override
  void initState() {
    super.initState();
    _currentUser = _auth.currentUser;
    _fetchUserData();
  }

  // 🔥 Java'daki fetchUserData() metodunun Dart karşılığı
  Future<void> _fetchUserData() async {
    if (_currentUser == null) {
      if (mounted) setState(() => _isLoading = false);
      return;
    }

    try {
      final doc = await _db.collection('users').doc(_currentUser!.uid).get();
      if (doc.exists && mounted) {
        final data = doc.data();
        
        final ad = data?['ad'] as String?;
        final soyad = data?['soyad'] as String?;
        final email = data?['email'] as String?;
        final profilResmiUrl = ProfilFotografi.belgeden(data);

        setState(() {
          if (ad != null && soyad != null) {
            _userName = '$ad $soyad';
          } else if (ad != null) {
            _userName = ad;
          }

          _userEmail = email ?? _currentUser!.email ?? '';
          _profileImageUrl = profilResmiUrl;
          _isLoading = false;
        });
        if (profilResmiUrl == null) {
          final depo = await ProfilFotografi.depodan(_currentUser!.uid);
          if (depo != null && mounted) setState(() => _profileImageUrl = depo);
        }
      } else {
        if (mounted) setState(() => _isLoading = false);
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _cikisYap() async {
    // Çıkış onayı dialogu
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Oturumu Kapat'),
        content: const Text('Mevcut hesabınızdan çıkış yapmak istediğinize emin misiniz?'),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('İptal', style: TextStyle(color: AppColors.textSecondary)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
            ),
            child: const Text('Çıkış Yap'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      try {
        if (_currentUser != null) {
          await _db.collection('users').doc(_currentUser!.uid).update({
            'pushToken': FieldValue.delete(),
          });
        }
      } catch (_) {} 

      await _auth.signOut();
      if (!mounted) return;
      
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Oturum kapatıldı')),
      );

      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (context) => const GirisEkrani()),
        (Route<dynamic> route) => false, 
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isLoggedIn = _currentUser != null;
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final textPrimary   = cs.onSurface;
    final textSecondary = cs.onSurface.withValues(alpha: 0.55);
    final textMuted     = cs.onSurface.withValues(alpha: 0.35);
    final borderColor   = cs.outline;
    final bgColor       = Theme.of(context).scaffoldBackgroundColor;
    final surfaceColor  = cs.surface;

    return Container(
      color: bgColor,
      child: SafeArea(
        child: Column(
          children: [
            // ── ÜST PROFİL ALANI ─────────────────────────────────────────
            if (isLoggedIn)
              GestureDetector(
                onTap: () {
                  Navigator.pop(context);
                  Navigator.push(context, MaterialPageRoute(
                    builder: (_) => ProfileScreen(userId: _currentUser!.uid, kategori: widget.tur),
                  ));
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
                  width: double.infinity,
                  color: surfaceColor,
                  child: _isLoading
                      ? const Center(child: CircularProgressIndicator(color: AppColors.accent))
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CircleAvatar(
                              radius: 36,
                              backgroundColor: AppColors.accentSoft,
                              foregroundImage: _profileImageUrl != null
                                  ? CachedNetworkImageProvider(_profileImageUrl!,
                                      maxWidth: 216, maxHeight: 216)
                                  : null,
                              onForegroundImageError:
                                  _profileImageUrl != null ? (_, _) {} : null,
                              child: const Icon(Icons.person_rounded, size: 40, color: AppColors.accent),
                            ),
                            const SizedBox(height: 12),
                            Text(_userName,
                                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: textPrimary),
                                textAlign: TextAlign.center),
                            const SizedBox(height: 4),
                            if (_userEmail.isNotEmpty)
                              Text(_userEmail,
                                  style: TextStyle(fontSize: 13, color: textSecondary),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis),
                          ],
                        ),
                ),
              ),

            Divider(height: 1, color: borderColor),

            // ── MENÜ LİSTESİ ─────────────────────────────────────────────
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(
                  children: [
                    if (isLoggedIn) ...[
                      _MenuRow(
                        icon: Icons.person_outline_rounded,
                        title: 'Profilim',
                        isPrimary: true,
                        textPrimary: textPrimary,
                        textSecondary: textSecondary,
                        onTap: () {
                          Navigator.pop(context);
                          Navigator.push(context, MaterialPageRoute(
                            builder: (_) => ProfileScreen(userId: _currentUser!.uid, kategori: widget.tur),
                          ));
                        },
                      ),
                      const SizedBox(height: 4),
                      _MenuRow(
                        icon: Icons.edit_outlined,
                        title: 'Profili Düzenle',
                        textPrimary: textPrimary,
                        textSecondary: textSecondary,
                        onTap: () {
                          Navigator.pop(context);
                          Navigator.push(context, MaterialPageRoute(builder: (_) => const ProfilDuzenle()));
                        },
                      ),
                      _MenuRow(
                        icon: Icons.menu_book_rounded,
                        title: 'Tüm Notlar',
                        isPrimary: true,
                        textPrimary: textPrimary,
                        textSecondary: textSecondary,
                        onTap: () {
                          Navigator.pop(context);
                          Navigator.push(context, MaterialPageRoute(builder: (_) => const NotlarEkrani()));
                        },
                      ),
                      _MenuRow(
                        icon: Icons.lock_open_rounded,
                        title: 'Notlarım',
                        textPrimary: textPrimary,
                        textSecondary: textSecondary,
                        onTap: () {
                          Navigator.pop(context);
                          Navigator.push(context, MaterialPageRoute(builder: (_) => const NotlarimEkrani(baslangic: 1)));
                        },
                      ),
                      _MenuRow(
                        icon: Icons.chat_bubble_outline_rounded,
                        title: 'Sohbet',
                        textPrimary: textPrimary,
                        textSecondary: textSecondary,
                        onTap: () {
                          Navigator.pop(context);
                          Navigator.push(context, MaterialPageRoute(builder: (_) => InboxScreen()));
                        },
                      ),
                      _MenuRow(
                        icon: Icons.lock_outline_rounded,
                        title: 'Şifre İşlemleri',
                        textPrimary: textPrimary,
                        textSecondary: textSecondary,
                        onTap: () {
                          Navigator.pop(context);
                          Navigator.push(context, MaterialPageRoute(builder: (_) => const SifreDegismeEkrani()));
                        },
                      ),
                      _MenuRow(
                        icon: Icons.block_rounded,
                        title: 'Engellenen Kullanıcılar',
                        textPrimary: textPrimary,
                        textSecondary: textSecondary,
                        onTap: () {
                          Navigator.pop(context);
                          Navigator.push(context, MaterialPageRoute(builder: (_) => const _EngellenilerEkrani()));
                        },
                      ),
                      _MenuRow(
                        icon: Icons.help_outline_rounded,
                        title: 'Yardım ve Destek',
                        textPrimary: textPrimary,
                        textSecondary: textSecondary,
                        onTap: () {
                          Navigator.pop(context);
                          _showUltraModernSupportBottomSheet(context);
                        },
                      ),
                      _MenuRow(
                        icon: Icons.notifications_outlined,
                        title: 'Uygulama Bildirimleri',
                        textPrimary: textPrimary,
                        textSecondary: textSecondary,
                        onTap: () => _bildirimAyarlariGoster(context),
                      ),

                      // ── KARANLIK MOD TOGGLE ──────────────────────────
                      _DarkModeRow(
                        isDark: isDark,
                        textPrimary: textPrimary,
                        textSecondary: textSecondary,
                        onToggle: () => setState(() {
                          ThemeService.instance.toggle();
                        }),
                      ),

                      Padding(
                        padding: const EdgeInsets.only(left: 56, right: 16, top: 4, bottom: 12),
                        child: Text(
                          'Bize uygulama içinden öneri ve şikayetlerinizi iletebilirsiniz.',
                          style: TextStyle(fontSize: 12, color: textMuted, fontStyle: FontStyle.italic),
                        ),
                      ),
                    ] else ...[
                      _MenuRow(
                        icon: Icons.person_add_outlined,
                        title: 'Kayıt Ol',
                        iconColor: Colors.green,
                        isPrimary: true,
                        textPrimary: textPrimary,
                        textSecondary: textSecondary,
                        onTap: () {
                          Navigator.pop(context);
                          Navigator.push(context, MaterialPageRoute(builder: (_) => const GirisEkrani(mod: GirisModu.kayit)));
                        },
                      ),

                      // Giriş yapmamış kullanıcı için de dark mode toggle
                      _DarkModeRow(
                        isDark: isDark,
                        textPrimary: textPrimary,
                        textSecondary: textSecondary,
                        onToggle: () => setState(() {
                          ThemeService.instance.toggle();
                        }),
                      ),
                    ],

                    Divider(height: 24, color: borderColor),

                    // ── SOSYAL MEDYA ─────────────────────────────────────
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                      child: Text('Bizi Takip Edin',
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700,
                              color: textMuted, letterSpacing: 0.8)),
                    ),
                    _SocialRow(
                      icon: Icons.camera_alt_outlined,
                      title: 'Instagram',
                      handle: '@erzurumkampus',
                      gradientColors: const [Color(0xFFE1306C), Color(0xFFFF9A00)],
                      textPrimary: textPrimary,
                      textSecondary: textSecondary,
                      onTap: () async {
                        final uri = Uri.parse('https://www.instagram.com/erzurumkampus/');
                        if (await canLaunchUrl(uri)) {
                          await launchUrl(uri, mode: LaunchMode.externalApplication);
                        }
                      },
                    ),

                    Divider(height: 24, color: borderColor),

                    // ── YASAL ────────────────────────────────────────────
                    _MenuRow(
                      icon: Icons.privacy_tip_outlined,
                      title: 'KVKK Aydınlatma Metni',
                      textPrimary: textPrimary,
                      textSecondary: textSecondary,
                      onTap: openAydinlatmaMetni,
                    ),
                    _MenuRow(
                      icon: Icons.gavel_rounded,
                      title: 'Kullanıcı Sözleşmesi',
                      textPrimary: textPrimary,
                      textSecondary: textSecondary,
                      onTap: () => showDialog(
                        context: context,
                        builder: (_) => const ContractDialog(),
                      ),
                    ),
                    _MenuRow(
                      icon: Icons.ads_click_rounded,
                      title: 'Reklam Tercihleri',
                      textPrimary: textPrimary,
                      textSecondary: textSecondary,
                      onTap: () =>
                          AdConsentService.instance.showConsentDialog(context),
                    ),

                    Divider(height: 24, color: borderColor),

                    // ── GİRİŞ / ÇIKIŞ ────────────────────────────────────
                    if (isLoggedIn)
                      _MenuRow(
                        icon: Icons.logout_rounded,
                        title: 'Oturumu Kapat',
                        iconColor: Colors.redAccent,
                        textColor: Colors.redAccent,
                        textPrimary: textPrimary,
                        textSecondary: textSecondary,
                        onTap: _cikisYap,
                      )
                    else
                      _MenuRow(
                        icon: Icons.login_rounded,
                        title: 'Giriş Yap',
                        iconColor: Colors.blueAccent,
                        textColor: Colors.blueAccent,
                        textPrimary: textPrimary,
                        textSecondary: textSecondary,
                        onTap: () {
                          Navigator.pop(context);
                          Navigator.push(context, MaterialPageRoute(builder: (_) => const GirisEkrani()));
                        },
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Karanlık Mod Toggle Satırı ────────────────────────────────────────────────

class _DarkModeRow extends StatelessWidget {
  final bool isDark;
  final VoidCallback onToggle;
  final Color textPrimary;
  final Color textSecondary;

  const _DarkModeRow({
    required this.isDark,
    required this.onToggle,
    required this.textPrimary,
    required this.textSecondary,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onToggle,
      splashColor: AppColors.accentSoft,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        child: Row(
          children: [
            Icon(
              isDark ? Icons.dark_mode_rounded : Icons.light_mode_rounded,
              size: 22,
              color: isDark ? const Color(0xFF818CF8) : AppColors.textSecondary,
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                'Karanlık Mod',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: textPrimary,
                ),
              ),
            ),
            Switch.adaptive(
              value: isDark,
              onChanged: (_) => onToggle(),
              activeColor: AppColors.accent,
              activeTrackColor: AppColors.accentSoft,
              inactiveThumbColor: Colors.white,
              inactiveTrackColor: textSecondary.withValues(alpha: 0.25),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Sosyal Medya Satırı ───────────────────────────────────────────────────────

class _SocialRow extends StatelessWidget {
  final IconData     icon;
  final String       title;
  final String       handle;
  final List<Color>  gradientColors;
  final VoidCallback onTap;
  final Color        textPrimary;
  final Color        textSecondary;

  const _SocialRow({
    required this.icon,
    required this.title,
    required this.handle,
    required this.gradientColors,
    required this.onTap,
    required this.textPrimary,
    required this.textSecondary,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      splashColor: gradientColors.first.withValues(alpha: 0.1),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        child: Row(children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: gradientColors,
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 20, color: Colors.white),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title,
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: textPrimary)),
              Text(handle,
                  style: TextStyle(fontSize: 12, color: textSecondary)),
            ]),
          ),
          Icon(Icons.open_in_new_rounded, size: 16, color: textSecondary),
        ]),
      ),
    );
  }
}

// ── Menü Satırı ───────────────────────────────────────────────────────────────

class _MenuRow extends StatelessWidget {
  final IconData icon;
  final String   title;
  final VoidCallback onTap;
  final bool     isPrimary;
  final Color?   iconColor;
  final Color?   textColor;
  final Color    textPrimary;
  final Color    textSecondary;

  const _MenuRow({
    required this.icon,
    required this.title,
    required this.onTap,
    required this.textPrimary,
    required this.textSecondary,
    this.isPrimary = false,
    this.iconColor,
    this.textColor,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      splashColor: AppColors.accentSoft,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: isPrimary ? 20 : 28,
          vertical:   isPrimary ? 16 : 14,
        ),
        child: Row(
          children: [
            Icon(
              icon,
              size:  isPrimary ? 24 : 22,
              color: iconColor ?? (isPrimary ? AppColors.accent : textSecondary),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize:   15,
                  fontWeight: isPrimary ? FontWeight.bold : FontWeight.w500,
                  color:      textColor ?? textPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════════════════
//  YARDIM VE DESTEK (ULTRA MODERN BOTTOM SHEET)
// ══════════════════════════════════════════════════════════════════════════

void _bildirimAyarlariGoster(BuildContext context) {
  final izinVar = OneSignal.Notifications.permission;

  if (izinVar) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Row(
          children: [
            Icon(Icons.check_circle_outline, color: Colors.white, size: 20),
            SizedBox(width: 10),
            Text('Bildirimler zaten açık ✓'),
          ],
        ),
        backgroundColor: AppColors.accent,
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        duration: const Duration(seconds: 3),
      ),
    );
    return;
  }

  showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: const Row(
        children: [
          Icon(Icons.notifications_off_outlined, color: Colors.orange),
          SizedBox(width: 10),
          Text('Bildirimler Kapalı'),
        ],
      ),
      content: const Text(
        'Kayıp eşyalarınız için gelen tekliflerden ve yeni mesajlardan anında haberdar olmak için bildirimlere izin verin.\n\nBildirimleri açmak için Ayarlar\'a gidip "Bildirimler"i etkinleştirin.',
        style: TextStyle(height: 1.5),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Daha Sonra', style: TextStyle(color: AppColors.textSecondary)),
        ),
        ElevatedButton.icon(
          onPressed: () {
            Navigator.pop(ctx);
            openAppSettings();
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.accent,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          icon: const Icon(Icons.settings_outlined, size: 18),
          label: const Text('Ayarlar\'a Git'),
        ),
      ],
    ),
  );
}

void _showUltraModernSupportBottomSheet(BuildContext context) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true, // Klavyenin üzerine çıkabilmesi için gerekli
    backgroundColor: Colors.transparent,
    builder: (context) => const _SupportBottomSheetContent(),
  );
}

class _SupportBottomSheetContent extends StatefulWidget {
  const _SupportBottomSheetContent();

  @override
  State<_SupportBottomSheetContent> createState() => _SupportBottomSheetContentState();
}

class _SupportBottomSheetContentState extends State<_SupportBottomSheetContent> {
  final TextEditingController _feedbackController = TextEditingController();
  final List<String> _categories = ['Öneri', 'Hata Bildirimi', 'Şikayet', 'Soru', 'Diğer'];
  String _selectedCategory = 'Öneri';
  bool _isLoading = false;

  Future<void> _submitFeedback() async {
    final text = _feedbackController.text.trim();
    if (text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Lütfen detaylı bir açıklama yazın.'), backgroundColor: Colors.redAccent),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      final user = FirebaseAuth.instance.currentUser;
      await FirebaseFirestore.instance.collection('SupportRequests').add({
        'userId': user?.uid ?? 'Anonim',
        'kategori': _selectedCategory,
        'mesaj': text,
        'tarih': FieldValue.serverTimestamp(),
        'durum': 'Bekliyor', // Admin paneli vs. için
      });

      if (!mounted) return;
      Navigator.pop(context); // Sheet'i kapat

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Mesajınız başarıyla iletildi. Teşekkür ederiz!'),
          backgroundColor: AppColors.accent,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Bir hata oluştu: $e'), backgroundColor: Colors.redAccent),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  void dispose() {
    _feedbackController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Klavyenin açık olup olmadığını ve yüksekliğini hesaplamak için
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      margin: EdgeInsets.only(top: MediaQuery.of(context).padding.top + 20),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
        boxShadow: [
          BoxShadow(color: Colors.black26, blurRadius: 20, offset: Offset(0, -5))
        ],
      ),
      padding: EdgeInsets.fromLTRB(24, 12, 24, bottomInset + 24),
      child: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Handle (Kaydırma Çubuğu)
            Center(
              child: Container(
                width: 40,
                height: 5,
                decoration: BoxDecoration(
                  color: Colors.grey[300],
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
            const SizedBox(height: 24),

            // Başlık Alanı
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.accent.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(Icons.support_agent_rounded, color: AppColors.accent, size: 28),
                ),
                const SizedBox(width: 16),
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Bize Ulaşın',
                      style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                    ),
                    Text(
                      'Nasıl yardımcı olabiliriz?',
                      style: TextStyle(fontSize: 14, color: AppColors.textSecondary),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 32),

            // Kategori Seçimi (Yatay Kaydırılabilir Şık Tipler)
            const Text(
              'Konu Başlığı Seçin',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
            ),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              child: Row(
                children: _categories.map((category) {
                  final isSelected = _selectedCategory == category;
                  return GestureDetector(
                    onTap: () => setState(() => _selectedCategory = category),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      margin: const EdgeInsets.only(right: 12),
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                      decoration: BoxDecoration(
                        color: isSelected ? AppColors.accent : Colors.grey[100],
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: isSelected ? AppColors.accent : Colors.transparent,
                          width: 1.5,
                        ),
                        boxShadow: isSelected
                            ? [BoxShadow(color: AppColors.accent.withOpacity(0.3), blurRadius: 8, offset: const Offset(0, 3))]
                            : [],
                      ),
                      child: Text(
                        category,
                        style: TextStyle(
                          color: isSelected ? Colors.white : AppColors.textSecondary,
                          fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 28),

            // Metin Alanı
            const Text(
              'Detaylar',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _feedbackController,
              maxLines: 5,
              textInputAction: TextInputAction.done,
              decoration: InputDecoration(
                hintText: 'Aklınızdakileri bizimle paylaşın...',
                hintStyle: const TextStyle(color: AppColors.textMuted),
                filled: true,
                fillColor: Colors.grey[50],
                contentPadding: const EdgeInsets.all(16),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide(color: Colors.grey.shade200, width: 1.5),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: const BorderSide(color: AppColors.accent, width: 2),
                ),
              ),
            ),
            const SizedBox(height: 32),

            // Gönder Butonu
            SizedBox(
              width: double.infinity,
              height: 56,
              child: ElevatedButton(
                onPressed: _isLoading ? null : _submitFeedback,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.accent,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: _isLoading
                    ? const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 3),
                      )
                    : const Text(
                        'Gönder',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════════════════
//  ENGELLENİLER EKRANI
// ══════════════════════════════════════════════════════════════════════════

class _EngellenilerEkrani extends StatelessWidget {
  const _EngellenilerEkrani();

  @override
  Widget build(BuildContext context) {
    final myUid = FirebaseAuth.instance.currentUser?.uid;
    if (myUid == null) return const SizedBox.shrink();

    return Scaffold(
      appBar: AppBar(
        elevation: 0,
        centerTitle: true,
        title: const Text(
          'Engellenen Kullanıcılar',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('users')
            .doc(myUid)
            .collection('blockedUsers')
            .orderBy('blockedAt', descending: true)
            .snapshots(),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(
                child: CircularProgressIndicator(color: AppColors.accent));
          }

          final docs = snap.data?.docs ?? [];

          if (docs.isEmpty) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.block_rounded,
                      size: 64, color: AppColors.textMuted.withValues(alpha: 0.4)),
                  const SizedBox(height: 16),
                  const Text(
                    'Engellenen kullanıcı yok.',
                    style: TextStyle(
                        color: AppColors.textSecondary, fontSize: 15),
                  ),
                ],
              ),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            itemCount: docs.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, i) {
              final blockedUid = docs[i].id;
              return _EngelliKullaniciKarti(
                myUid: myUid,
                blockedUid: blockedUid,
              );
            },
          );
        },
      ),
    );
  }
}

class _EngelliKullaniciKarti extends StatefulWidget {
  const _EngelliKullaniciKarti({
    required this.myUid,
    required this.blockedUid,
  });

  final String myUid;
  final String blockedUid;

  @override
  State<_EngelliKullaniciKarti> createState() => _EngelliKullaniciKartiState();
}

class _EngelliKullaniciKartiState extends State<_EngelliKullaniciKarti> {
  // Future bir kez oluşturulur; her rebuild'de yeni Firestore isteği atmaz
  late final Future<DocumentSnapshot> _userFuture;

  @override
  void initState() {
    super.initState();
    _userFuture = FirebaseFirestore.instance
        .collection('users')
        .doc(widget.blockedUid)
        .get();
  }

  Future<void> _engeliKaldir() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Engeli Kaldır',
            style: TextStyle(fontWeight: FontWeight.w800)),
        content: const Text(
          'Bu kullanıcının engelini kaldırmak istediğinize emin misiniz? '
          'İlanlarını ve mesajlarını tekrar görebilirsiniz.',
          style: TextStyle(height: 1.5),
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
              backgroundColor: AppColors.accent,
              foregroundColor: Colors.white,
            ),
            child: const Text('Engeli Kaldır'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(widget.myUid)
          .collection('blockedUsers')
          .doc(widget.blockedUid)
          .delete();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Engel kaldırıldı.'),
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.accent,
        ));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('İşlem başarısız: $e'),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<DocumentSnapshot>(
      future: _userFuture,
      builder: (context, snap) {
        String ad = 'Kullanıcı';
        String? profilResmi;

        if (snap.hasData && snap.data!.exists) {
          final data = snap.data!.data() as Map<String, dynamic>?;
          final a = data?['ad'] as String? ?? '';
          final s = data?['soyad'] as String? ?? '';
          ad = '$a $s'.trim().isEmpty ? 'Kullanıcı' : '$a $s'.trim();
          profilResmi = ProfilFotografi.belgeden(data);
        }

        return Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.border, width: 1),
          ),
          child: ListTile(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            leading: CircleAvatar(
              radius: 24,
              backgroundColor: AppColors.accentSoft,
              foregroundImage: profilResmi != null
                  ? CachedNetworkImageProvider(profilResmi,
                      maxWidth: 144, maxHeight: 144)
                  : null,
              onForegroundImageError: profilResmi != null ? (_, _) {} : null,
              child: const Icon(Icons.person_rounded,
                  size: 26, color: AppColors.accent),
            ),
            title: Text(
              ad,
              style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                  color: AppColors.textPrimary),
            ),
            trailing: TextButton(
              onPressed: _engeliKaldir,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.accent,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
                backgroundColor: AppColors.accentSoft,
              ),
              child: const Text('Engeli Kaldır',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
            ),
          ),
        );
      },
    );
  }
}