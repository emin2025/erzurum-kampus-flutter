
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:erzurum_kampus/screens/NewPostScreenState.dart';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:url_launcher/url_launcher.dart';

// Kendi yollarını kontrol et
import '../theme/app_colors.dart';
import '../widgets/ad_banner_widget.dart';
import 'PostCard.dart';
import 'Post.dart';
import 'ProfilDuzenle.dart';
import 'notes/Note.dart';
import 'notes/NoteCard.dart';
import 'notes/NoteDetailScreen.dart';
import 'notes/NoteOptionsBottomSheet.dart';
import 'notes/NoteService.dart';
// import 'IlanVerScreen.dart'; // ← İlan verme ekranını buraya import et
import 'ChatScreen.dart';

const _kAdminUid = 'N5TiYfraLRZLTY7hrNUgHKT7t7O2';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    required this.userId,
    this.nereden = 'postProfili',
    this.kategori,
  });

  final String userId;
  final String nereden;
  final String? kategori;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen>
    with SingleTickerProviderStateMixin {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final String? _currentUserId = FirebaseAuth.instance.currentUser?.uid;

  Map<String, dynamic>? _userData;
  bool _isLoadingUser = true;
  int _activeTab = 0; // 0=gönderilerim, 1=favorilerim, 2=notlarım

  // Sayfa açılış animasyonu
  late final AnimationController _fadeCtrl;
  late final Animation<double> _fadeAnim;

  @override
  void initState() {
    super.initState();
    _fadeCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 500));
    _fadeAnim =
        CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut);
    _fetchUserData();
  }

  @override
  void dispose() {
    _fadeCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchUserData() async {
    try {
      final doc = await _db.collection('users').doc(widget.userId).get();
      if (doc.exists && mounted) {
        setState(() {
          _userData    = doc.data();
          _isLoadingUser = false;
        });
        _fadeCtrl.forward();
      } else {
        if (mounted) setState(() => _isLoadingUser = false);
      }
    } catch (e) {
      if (mounted) setState(() => _isLoadingUser = false);
    }
  }

  // ── Kullanıcı şikayet ────────────────────────────────────────────────────
  Future<void> _reportUser() async {
    final myUid = FirebaseAuth.instance.currentUser?.uid;
    if (myUid == null) return;

    final reportData = await showDialog<_ProfileReportData>(
      context: context,
      builder: (_) => const _ProfileReportDialog(),
    );
    if (reportData == null || !mounted) return;

    try {
      final existing = await _db.collection('UserReports')
          .where('reportedUserId', isEqualTo: widget.userId)
          .where('reporterUserId', isEqualTo: myUid)
          .limit(1).get();

      if (existing.docs.isNotEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Bu kullanıcıyı zaten şikayet ettiniz.'),
            behavior: SnackBarBehavior.floating,
          ));
        }
        return;
      }

      await _db.collection('UserReports').add({
        'reportedUserId': widget.userId,
        'reporterUserId': myUid,
        'reason':         reportData.fullReason,
        'mainCategory':   reportData.mainCategory,
        'subCategory':    reportData.subCategory,
        'detail':         reportData.detail,
        'targetType':     'user',
        'timestamp':      FieldValue.serverTimestamp(),
        'status':         'Bekliyor',
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: const Text('Şikayetiniz iletildi. Teşekkürler.'),
          backgroundColor: AppColors.accent,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          margin: const EdgeInsets.all(16),
        ));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Şikayet iletilemedi: $e'),
              behavior: SnackBarBehavior.floating),
        );
      }
    }
  }

  // ── Kullanıcı engelle ────────────────────────────────────────────────────
  Future<void> _blockUser() async {
    final myUid = FirebaseAuth.instance.currentUser?.uid;
    if (myUid == null || myUid == widget.userId) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Kullanıcıyı Engelle',
            style: TextStyle(fontWeight: FontWeight.w800)),
        content: const Text(
          'Bu kullanıcıyı engellerseniz ilanlarını ve mesajlarını göremezsiniz.\nEngeli ayarlardan kaldırabilirsiniz.',
          style: TextStyle(fontSize: 13, color: Color(0xFF64748B), height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Vazgeç',
                style: TextStyle(color: Color(0xFF64748B))),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFF97316),
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
            child: const Text('Engelle',
                style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      await _db
          .collection('users')
          .doc(myUid)
          .collection('blockedUsers')
          .doc(widget.userId)
          .set({
        'blockedUserId': widget.userId,
        'blockedAt': FieldValue.serverTimestamp(),
        'source': 'profile',
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Kullanıcı engellendi.'),
          behavior: SnackBarBehavior.floating,
        ));
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Engelleme başarısız: $e'),
              behavior: SnackBarBehavior.floating),
        );
      }
    }
  }

  // ── Telefon arama ─────────────────────────────────────────────────────────
  Future<void> _aramaYap(String telefon) async {
    final uri = Uri(scheme: 'tel', path: telefon);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content  : Text('Arama başlatılamadı.'),
            behavior : SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  //  BUILD
  // ─────────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final isOwnProfile = widget.userId == _currentUserId;

    final ad      = _userData?['ad']    as String? ?? '';
    final soyad   = _userData?['soyad'] as String? ?? '';
    final fullName = ad.isNotEmpty ? '$ad $soyad'.trim() : 'Bilinmeyen Kullanıcı';

    final profileImageUrl = _userData?['profilResmiUrl'] as String?;
    final bio             = (_userData?['bio']    as String? ?? '').trim();
    final bolum           = (_userData?['bolum']  as String? ?? '').trim();
    final telefon         = (_userData?['telefon'] as String? ?? '').trim();

    return Scaffold(

    // ── FAB: Sağ alta, ilan verme ─────────────────────────────────────────
      floatingActionButton: isOwnProfile
          ? FloatingActionButton.extended(
              heroTag        : 'ilan_ver_fab',
              onPressed      : () {
                
                 Navigator.push(context, MaterialPageRoute(
                  builder: (_) => const NewPostScreen(),
              ));
              },
              backgroundColor: AppColors.accent,
              foregroundColor: Colors.white,
              elevation      : 6,
              icon           : const Icon(Icons.add_rounded, size: 22),
              label          : const Text(
                'İlan Ver',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
              ),
            )
          : null,
      // 👇 Sadece bu satır değişti (startFloat -> endFloat) 👇
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,

      appBar: AppBar(
        elevation      : 0,
        title: Text(
          isOwnProfile ? 'Profilim' : 'Kullanıcı Profili',
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
        ),
        centerTitle: true,
        leading: IconButton(
          icon     : const Icon(Icons.arrow_back_ios_new_rounded),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          if (isOwnProfile)
            IconButton(
              icon     : const Icon(Icons.edit_outlined),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ProfilDuzenle()),
              ),
            )
          else
            PopupMenuButton<String>(
              icon: const Icon(Icons.more_vert_rounded),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              onSelected: (val) {
                if (val == 'report') _reportUser();
                else if (val == 'block') _blockUser();
              },
              itemBuilder: (_) => [
                const PopupMenuItem(
                  value: 'report',
                  child: Row(children: [
                    Icon(Icons.flag_rounded, color: Color(0xFFEF4444), size: 20),
                    SizedBox(width: 12),
                    Text('Kullanıcıyı Şikâyet Et',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                  ]),
                ),
                const PopupMenuItem(
                  value: 'block',
                  child: Row(children: [
                    Icon(Icons.person_off_rounded, color: Color(0xFFF97316), size: 20),
                    SizedBox(width: 12),
                    Text('Kullanıcıyı Engelle',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                  ]),
                ),
              ],
            ),
        ],
      ),

      body: Column(
        children: [
          Expanded(
            child: _isLoadingUser
                ? const Center(
                    child: CircularProgressIndicator(color: AppColors.accent))
                : FadeTransition(
                    opacity: _fadeAnim,
                    child: CustomScrollView(
                physics: const BouncingScrollPhysics(),
                slivers: [
                  // ── Profil Kartı ──────────────────────────────────────────
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.only(
                          left: 20, right: 20, top: 8, bottom: 8),
                      child: Column(
                        children: [
                          // Avatar
                          Hero(
                            tag : 'profile_${widget.userId}',
                            child: Container(
                              decoration: BoxDecoration(
                                shape    : BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color     : AppColors.accent.withOpacity(0.2),
                                    blurRadius: 24,
                                    offset    : const Offset(0, 8),
                                  ),
                                ],
                              ),
                              child: CircleAvatar(
                                radius         : 54,
                                backgroundColor: context.kcSurf2,
                                backgroundImage: profileImageUrl != null
                                    ? NetworkImage(profileImageUrl)
                                    : null,
                                child: profileImageUrl == null
                                    ? const Icon(Icons.person_rounded,
                                        size : 50,
                                        color: AppColors.accent)
                                    : null,
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),

                          // İsim
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            mainAxisSize     : MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  fullName,
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleLarge
                                      ?.copyWith(
                                        fontWeight: FontWeight.w800,
                                        color     : AppColors.textPrimary,
                                      ),
                                ),
                              ),
                              if (widget.userId == _kAdminUid)
                                const Padding(
                                  padding: EdgeInsets.only(left: 6),
                                  child: Icon(Icons.verified_rounded,
                                      color: Color(0xFF1D9BF0), size: 22),
                                ),
                            ],
                          ),

                          // Bölüm rozeti (varsa)
                          if (bolum.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 5),
                              decoration: BoxDecoration(
                                color: AppColors.accent.withOpacity(0.1),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.school_rounded,
                                      size : 14,
                                      color: AppColors.accent),
                                  const SizedBox(width: 5),
                                  Text(
                                    bolum,
                                    style: TextStyle(
                                      fontSize  : 13,
                                      fontWeight: FontWeight.w600,
                                      color     : AppColors.accent,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],

                          // Bio (varsa)
                          if (bio.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Text(
                              bio,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color : context.kcSub,
                                fontSize: 14,
                                height: 1.5,
                              ),
                            ),
                          ],

                          const SizedBox(height: 20),

                          // ── Bilgi Satırları (Telefon) ─────────────────────
                          if (telefon.isNotEmpty)
                            _buildInfoTile(
                              icon    : Icons.phone_rounded,
                              label   : telefon,
                              onTap   : () => _aramaYap(telefon),
                              trailing: Icon(
                                Icons.call_rounded,
                                size : 18,
                                color: AppColors.accent,
                              ),
                            ),

                          if (telefon.isNotEmpty) const SizedBox(height: 8),

                          // ── Mesaj Gönder Butonu (başkasının profili) ──────
                          if (!isOwnProfile) ...[
                            const SizedBox(height: 4),
                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton.icon(
                                onPressed: () {
                                  Navigator.push(context, MaterialPageRoute(
                                    builder: (_) => ChatScreen(
                                      hedefUserId: widget.userId,
                                    ),
                                  ));
                                },
                                icon : const Icon(
                                    Icons.chat_bubble_outline_rounded,
                                    size: 18),
                                label: const Text('Mesaj Gönder'),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.accent,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 24, vertical: 14),
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14)),
                                  elevation: 0,
                                ),
                              ),
                            ),
                          ],

                          const SizedBox(height: 28),

                          // ── Tab Bar ───────────────────────────────────────
                          if (isOwnProfile)
                            _buildTabBar()
                          else
                            Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                'İlanları',
                                style: TextStyle(
                                  fontSize  : 18,
                                  fontWeight: FontWeight.w800,
                                  color     : context.kcText,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),

                  // ── Ana İçerik ────────────────────────────────────────────
                  ..._buildContentSlivers(isOwnProfile),

                  // Alt boşluk (FAB için extra)
                  const SliverToBoxAdapter(child: SizedBox(height: 80)),
                ],
              ),
            ),
          ),
          const AdBannerWidget(),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  //  YARDIMCI WİDGETLAR
  // ─────────────────────────────────────────────────────────────────────────

  /// Tek bir bilgi satırı (Telefon, vb.)
  Widget _buildInfoTile({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    Widget? trailing,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color       : context.kcSurf,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
              color: AppColors.accent.withOpacity(0.15), width: 1.5),
          boxShadow: [
            BoxShadow(
              color     : Colors.black.withOpacity(0.04),
              blurRadius: 8,
              offset    : const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              padding   : const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color       : AppColors.accent.withOpacity(0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 18, color: AppColors.accent),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize  : 14,
                  fontWeight: FontWeight.w600,
                  color     : context.kcText,
                ),
              ),
            ),
            if (trailing != null) trailing,
          ],
        ),
      ),
    );
  }

  /// Gönderiler / Favoriler / Notlarım tab bar
  Widget _buildTabBar() {
    return Container(
      decoration: BoxDecoration(
        color       : context.kcSurf,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
              color    : Colors.black.withOpacity(0.04),
              blurRadius: 8,
              offset   : const Offset(0, 2)),
        ],
      ),
      child: Row(
        children: [
          _buildTabItem(
            label   : 'Gönderilerim',
            icon    : Icons.grid_view_rounded,
            selected: _activeTab == 0,
            onTap   : () => setState(() => _activeTab = 0),
          ),
          _buildTabItem(
            label   : 'Favorilerim',
            icon    : Icons.favorite_border_rounded,
            selected: _activeTab == 1,
            onTap   : () => setState(() => _activeTab = 1),
          ),
          _buildTabItem(
            label   : 'Notlarım',
            icon    : Icons.menu_book_rounded,
            selected: _activeTab == 2,
            onTap   : () => setState(() => _activeTab = 2),
          ),
        ],
      ),
    );
  }

  Widget _buildTabItem({
    required String label,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration : const Duration(milliseconds: 220),
          curve    : Curves.easeOut,
          padding  : const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color       : selected ? AppColors.accent : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon,
                  size : 16,
                  color: selected ? Colors.white : context.kcSub),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize  : 13,
                  fontWeight: FontWeight.w700,
                  color     : selected ? Colors.white : context.kcSub,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Boş durum widget'ı ────────────────────────────────────────────────────

  Widget _buildEmptyState({required IconData icon, required String text}) {
    return SliverToBoxAdapter(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.only(top: 48.0),
          child: Column(
            children: [
              Icon(icon, size: 64, color: context.kcMuted),
              const SizedBox(height: 16),
              Text(text,
                  style: TextStyle(color: context.kcSub, fontSize: 14)),
            ],
          ),
        ),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  //  İLANLAR SLİVERİ
  // ─────────────────────────────────────────────────────────────────────────

  Widget _buildUserPostsSliver(bool isOwnProfile) {
    return StreamBuilder<QuerySnapshot>(
      stream: _db
          .collection('Posts')
          .where('userId', isEqualTo: widget.userId)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const SliverToBoxAdapter(
            child: Center(
              child: Padding(
                padding: EdgeInsets.all(32.0),
                child  : CircularProgressIndicator(color: AppColors.accent),
              ),
            ),
          );
        }

        if (snapshot.hasError) {
          return SliverToBoxAdapter(
            child: Center(
                child: Text('Bir hata oluştu: ${snapshot.error}')),
          );
        }

        final docs = snapshot.data?.docs ?? [];

        if (docs.isEmpty) {
          return _buildEmptyState(
            icon: Icons.inbox_outlined,
            text: isOwnProfile
                ? 'Henüz hiç ilan paylaşmadın.'
                : 'Bu kullanıcının ilanı yok.',
          );
        }

        final posts = docs
            .map((doc) =>
                Post.fromMap(doc.data() as Map<String, dynamic>, doc.id))
            .whereType<Post>()
            .toList()
          ..sort((a, b) {
            final tA = a.timestamp;
            final tB = b.timestamp;
            if (tA == null && tB == null) return 0;
            if (tA == null) return 1;
            if (tB == null) return -1;
            return tB.compareTo(tA);
          });

        final adCount = posts.length ~/ 3;
        final totalCount = posts.length + adCount;
        return SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 1, vertical: 8),
          sliver : SliverList(
            delegate: SliverChildBuilderDelegate(
              (context, i) {
                if ((i + 1) % 4 == 0) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 4),
                    child: AdBannerWidget(),
                  );
                }
                final postIndex = i - (i ~/ 4);
                return RepaintBoundary(
                  child: PostCard(
                    key          : ValueKey(posts[postIndex].documentId),
                    post         : posts[postIndex],
                    currentUserId: _currentUserId,
                    onTap        : () {},
                    onMessage    : () {},
                    onBookmark   : () {},
                  ),
                );
              },
              childCount: totalCount,
              addRepaintBoundaries: false,
            ),
          ),
        );
      },
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  //  İÇERİK SLİVERLARI — Aktif sekmeye göre hangi sliver'ların gösterileceği
  // ─────────────────────────────────────────────────────────────────────────

  List<Widget> _buildContentSlivers(bool isOwnProfile) {
    if (!isOwnProfile) {
      return [
        _buildUserPostsSliver(false),
        _buildNotlarSliver(false),
      ];
    }
    switch (_activeTab) {
      case 1:  return [_buildFavoritePostsSliver()];
      case 2:  return [_buildNotlarSliver(true)];
      default: return [_buildUserPostsSliver(true)];
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  //  NOTLAR SLİVERİ
  // ─────────────────────────────────────────────────────────────────────────

  Widget _buildNotlarSliver(bool isOwnProfile) {
    return StreamBuilder<List<Note>>(
      stream: NoteService.instance.kullanicininNotlari(widget.userId),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const SliverToBoxAdapter(
            child: Center(
              child: Padding(
                padding: EdgeInsets.all(32.0),
                child: CircularProgressIndicator(color: AppColors.accent),
              ),
            ),
          );
        }

        final notlar = snap.data ?? [];

        if (notlar.isEmpty) {
          if (!isOwnProfile) {
            return const SliverToBoxAdapter(child: SizedBox.shrink());
          }
          return _buildEmptyState(
            icon: Icons.menu_book_outlined,
            text: 'Henüz hiç not paylaşmadın.',
          );
        }

        return SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!isOwnProfile)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 24, 20, 12),
                  child: Row(
                    children: [
                      const Icon(Icons.menu_book_rounded,
                          size: 18, color: AppColors.accent),
                      const SizedBox(width: 8),
                      Text(
                        'Notları',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: context.kcText,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: AppColors.accentSoft,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '${notlar.length}',
                          style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.accent),
                        ),
                      ),
                    ],
                  ),
                ),
              ...notlar.map((note) => NoteCard(
                    note: note,
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => NoteDetailScreen(
                          note: note,
                          currentUserId: _currentUserId,
                        ),
                      ),
                    ),
                    onOptions: () => NoteOptionsBottomSheet.show(
                      context: context,
                      note: note,
                      currentUserId: _currentUserId,
                    ),
                  )),
            ],
          ),
        );
      },
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  //  FAVORİLER SLİVERİ
  // ─────────────────────────────────────────────────────────────────────────

  Widget _buildFavoritePostsSliver() {
    return StreamBuilder<QuerySnapshot>(
      stream: _db
          .collection('users')
          .doc(widget.userId)
          .collection('favorites')
          .orderBy('timestamp', descending: true)
          .snapshots(),
      builder: (context, favSnapshot) {
        if (favSnapshot.connectionState == ConnectionState.waiting) {
          return const SliverToBoxAdapter(
            child: Center(
              child: Padding(
                padding: EdgeInsets.all(32.0),
                child  : CircularProgressIndicator(color: AppColors.accent),
              ),
            ),
          );
        }

        if (favSnapshot.hasError) {
          return SliverToBoxAdapter(
            child: Center(
                child: Text(
                    'Favoriler alınırken hata oluştu: ${favSnapshot.error}')),
          );
        }

        final favDocs = favSnapshot.data?.docs ?? [];

        if (favDocs.isEmpty) {
          return _buildEmptyState(
            icon: Icons.favorite_border_rounded,
            text: 'Henüz favorilenmiş ilan yok.',
          );
        }

        List<String> postIds = favDocs
            .map((doc) => doc['postId'] as String?)
            .whereType<String>()
            .toList();

        if (postIds.isEmpty) {
          return const SliverToBoxAdapter(child: SizedBox());
        }

        if (postIds.length > 30) postIds = postIds.sublist(0, 30);

        return FutureBuilder<QuerySnapshot>(
          future : _db
              .collection('Posts')
              .where('documentId', whereIn: postIds)
              .get(),
          builder: (context, postSnapshot) {
            if (postSnapshot.connectionState == ConnectionState.waiting) {
              return const SliverToBoxAdapter(
                child: Center(
                  child: Padding(
                    padding: EdgeInsets.all(32.0),
                    child  : CircularProgressIndicator(color: AppColors.accent),
                  ),
                ),
              );
            }

            final postDocs = postSnapshot.data?.docs ?? [];
            if (postDocs.isEmpty) {
              return _buildEmptyState(
                icon: Icons.search_off_rounded,
                text: 'Favori ilanlar bulunamadı.',
              );
            }

            final posts = postDocs
                .map((doc) =>
                    Post.fromMap(doc.data() as Map<String, dynamic>, doc.id))
                .whereType<Post>()
                .toList();

            posts.sort((a, b) {
              final idA    = a.documentId ?? '';
              final idB    = b.documentId ?? '';
              int indexA   = postIds.indexOf(idA);
              int indexB   = postIds.indexOf(idB);
              if (indexA == -1) indexA = 9999;
              if (indexB == -1) indexB = 9999;
              return indexA.compareTo(indexB);
            });

            final adCount2 = posts.length ~/ 3;
            final totalCount2 = posts.length + adCount2;
            return SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 1, vertical: 8),
              sliver : SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, i) {
                    if ((i + 1) % 4 == 0) {
                      return const Padding(
                        padding: EdgeInsets.symmetric(vertical: 4),
                        child: AdBannerWidget(),
                      );
                    }
                    final postIndex = i - (i ~/ 4);
                    return RepaintBoundary(
                      child: PostCard(
                        key          : ValueKey(posts[postIndex].documentId),
                        post         : posts[postIndex],
                        currentUserId: _currentUserId,
                        onTap        : () {},
                        onMessage    : () {},
                        onBookmark   : () {},
                      ),
                    );
                  },
                  childCount: totalCount2,
                  addRepaintBoundaries: false,
                ),
              ),
            );
          },
        );
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  Kullanıcı Şikayet Verisi
// ─────────────────────────────────────────────────────────────────────────────

class _ProfileReportData {
  const _ProfileReportData(this.mainCategory, this.subCategory, this.detail);
  final String mainCategory;
  final String subCategory;
  final String detail;
  String get fullReason => detail.isNotEmpty
      ? '$mainCategory › $subCategory: $detail'
      : '$mainCategory › $subCategory';
}

// ─────────────────────────────────────────────────────────────────────────────
//  Kullanıcı Şikayet Dialog'u (çok adımlı)
// ─────────────────────────────────────────────────────────────────────────────

class _ProfileReportDialog extends StatefulWidget {
  const _ProfileReportDialog();

  @override
  State<_ProfileReportDialog> createState() => _ProfileReportDialogState();
}

class _ProfileReportDialogState extends State<_ProfileReportDialog> {
  int     _step    = 0;
  String? _mainCat;
  String? _subCat;
  final   _detailCtrl = TextEditingController();

  static const _categories = [
    (
      label: 'Taciz / Zorbalık',
      icon : Icons.sentiment_very_dissatisfied_outlined,
      subs : ['Bana hakaret etti', 'Tehdit aldım', 'Israrla mesaj atıyor'],
    ),
    (
      label: 'Dolandırıcılık',
      icon : Icons.gpp_bad_outlined,
      subs : ['Ürün teslim etmedi', 'Sahte ürün sattı', 'Para alıp kayboldu'],
    ),
    (
      label: 'Sahte Hesap',
      icon : Icons.person_off_outlined,
      subs : ['Başkasını taklit ediyor', 'Sahte kimlik kullanıyor', 'Bot hesap'],
    ),
    (
      label: 'Spam / Reklam',
      icon : Icons.mark_email_unread_outlined,
      subs : ['Sürekli reklam mesajı', 'İzinsiz ticari teklif', 'Konu dışı ilan'],
    ),
    (
      label: 'Diğer',
      icon : Icons.more_horiz_rounded,
      subs : ['Yukarıdakilerden farklı bir sebep'],
    ),
  ];

  List<String> get _currentSubs {
    for (final c in _categories) {
      if (c.label == _mainCat) return c.subs;
    }
    return _categories.last.subs;
  }

  @override
  void dispose() { _detailCtrl.dispose(); super.dispose(); }

  void _selectMain(String label) =>
      setState(() { _mainCat = label; _subCat = null; _step = 1; });

  void _selectSub(String label) =>
      setState(() { _subCat = label; _step = 2; });

  void _submit() => Navigator.pop(
    context,
    _ProfileReportData(_mainCat!, _subCat!, _detailCtrl.text.trim()),
  );

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 36),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeader(),
            const SizedBox(height: 8),
            _buildStepDots(),
            const SizedBox(height: 16),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              transitionBuilder: (child, anim) =>
                  FadeTransition(opacity: anim, child: child),
              child: _buildStepContent(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    const titles = ['Şikayet Sebebi', 'Detay Seçin', 'Açıklama Ekle'];
    final subs   = ['Bu kullanıcı hakkında ne sorun var?', _mainCat ?? '', _subCat ?? ''];
    return Row(children: [
      Container(
        width: 44, height: 44,
        decoration: BoxDecoration(
            color: const Color(0xFFFEE2E2),
            borderRadius: BorderRadius.circular(12)),
        child: const Icon(Icons.flag_rounded, color: Color(0xFFEF4444), size: 22),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(titles[_step],
              style: const TextStyle(
                  fontSize: 16, fontWeight: FontWeight.w800, color: Color(0xFF1E1B4B))),
          if (subs[_step].isNotEmpty)
            Text(subs[_step],
                style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
                maxLines: 1, overflow: TextOverflow.ellipsis),
        ]),
      ),
      if (_step > 0)
        IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 15),
          onPressed: () => setState(() => _step--),
          color: const Color(0xFF64748B),
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
        ),
    ]);
  }

  Widget _buildStepDots() {
    return Row(children: List.generate(3, (i) {
      return AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        margin: const EdgeInsets.only(right: 6),
        width: _step == i ? 22 : 7,
        height: 6,
        decoration: BoxDecoration(
          color: i <= _step ? const Color(0xFFEF4444) : const Color(0xFFE2E8F0),
          borderRadius: BorderRadius.circular(3),
        ),
      );
    }));
  }

  Widget _buildStepContent() {
    switch (_step) {
      case 0:
        return Column(
          key: const ValueKey('step0'),
          mainAxisSize: MainAxisSize.min,
          children: [
            ..._categories.map((cat) => GestureDetector(
              onTap: () => _selectMain(cat.label),
              child: Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                decoration: BoxDecoration(
                  color: context.kcSurf2,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: context.kcBord),
                ),
                child: Row(children: [
                  Icon(cat.icon, size: 18, color: context.kcSub),
                  const SizedBox(width: 12),
                  Expanded(child: Text(cat.label,
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600,
                          color: context.kcText))),
                  Icon(Icons.chevron_right_rounded, size: 17, color: context.kcMuted),
                ]),
              ),
            )),
            const SizedBox(height: 4),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: () => Navigator.pop(context, null),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(44),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  side: const BorderSide(color: Color(0xFFE2E8F0)),
                ),
                child: const Text('İptal',
                    style: TextStyle(color: Color(0xFF64748B), fontWeight: FontWeight.w700)),
              ),
            ),
          ],
        );

      case 1:
        return Column(
          key: const ValueKey('step1'),
          mainAxisSize: MainAxisSize.min,
          children: _currentSubs.map((sub) {
            final sel = _subCat == sub;
            return GestureDetector(
              onTap: () => _selectSub(sub),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                decoration: BoxDecoration(
                  color: sel
                      ? AppColors.accent.withOpacity(0.08)
                      : context.kcSurf2,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                      color: sel ? AppColors.accent : context.kcBord,
                      width: sel ? 2 : 1),
                ),
                child: Row(children: [
                  Expanded(child: Text(sub,
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600,
                          color: sel ? AppColors.accent : context.kcText))),
                  if (sel)
                    const Icon(Icons.check_circle_rounded, size: 18, color: AppColors.accent),
                ]),
              ),
            );
          }).toList(),
        );

      default:
        return Column(
          key: const ValueKey('step2'),
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _detailCtrl,
              maxLines: 4,
              maxLength: 300,
              decoration: InputDecoration(
                hintText: 'Durumu daha ayrıntılı anlatabilirsiniz... (isteğe bağlı)',
                hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
                filled: true,
                fillColor: context.kcSurf2,
                contentPadding: const EdgeInsets.all(14),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: context.kcBord)),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: context.kcBord)),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Color(0xFFEF4444), width: 2)),
              ),
            ),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: OutlinedButton(
                onPressed: () => Navigator.pop(context, null),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  side: const BorderSide(color: Color(0xFFE2E8F0)),
                ),
                child: const Text('İptal',
                    style: TextStyle(color: Color(0xFF64748B), fontWeight: FontWeight.w700)),
              )),
              const SizedBox(width: 12),
              Expanded(child: ElevatedButton(
                onPressed: _submit,
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  backgroundColor: const Color(0xFFEF4444),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: const Text('Şikâyet Et',
                    style: TextStyle(fontWeight: FontWeight.w800)),
              )),
            ]),
          ],
        );
    }
  }
}