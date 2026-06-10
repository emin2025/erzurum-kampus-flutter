import 'package:erzurum_kampus/theme/app_colors.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'Note.dart';
import 'NoteCard.dart';
import 'NoteDetailScreen.dart';
import 'NoteOptionsBottomSheet.dart';
import 'NoteRequestFeedScreen.dart';
import 'NoteService.dart';
import 'NoteRehberiScreen.dart';
import 'NoteUploadScreen.dart';

class NoteFeedScreen extends StatefulWidget {
  const NoteFeedScreen({super.key});

  @override
  State<NoteFeedScreen> createState() => _NoteFeedScreenState();
}

class _NoteFeedScreenState extends State<NoteFeedScreen>
    with SingleTickerProviderStateMixin {
  final _service = NoteService.instance;
  final _searchController = TextEditingController();

  late final TabController _tabController;

  // 'hepsi' | 'bagis' | 'satis'
  String _aktifFiltre = 'hepsi';
  String _aramaMetni = '';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging) return;
      if (_tabController.index == 3) {
        // Talepler sekmesi → ayrı sayfa olarak aç, sekmeyi sıfırla
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _tabController.animateTo(0);
          Navigator.push(
            context,
            MaterialPageRoute(
                builder: (_) => const NoteRequestFeedScreen()),
          );
        });
        return;
      }
      setState(() {
        switch (_tabController.index) {
          case 0:
            _aktifFiltre = 'hepsi';
          case 1:
            _aktifFiltre = 'bagis';
          case 2:
            _aktifFiltre = 'satis';
        }
      });
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  List<Note> _filtrele(List<Note> notlar) {
    if (_aramaMetni.isEmpty) return notlar;
    final ara = _aramaMetni.toLowerCase();
    return notlar.where((n) {
      return n.baslik.toLowerCase().contains(ara) ||
          n.ders.toLowerCase().contains(ara) ||
          n.universite.toLowerCase().contains(ara) ||
          n.bolum.toLowerCase().contains(ara) ||
          n.etiketler.any((e) => e.toLowerCase().contains(ara));
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final currentUid = FirebaseAuth.instance.currentUser?.uid;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: _buildAppBar(),
      body: Column(
        children: [
          // ── Arama Çubuğu ────────────────────────────
          _SearchBar(
            controller: _searchController,
            onChanged: (v) => setState(() => _aramaMetni = v),
          ),

          // ── Tab Bar ─────────────────────────────────
          _buildTabBar(),

          // ── Not Listesi ─────────────────────────────
          Expanded(
            child: StreamBuilder<List<Note>>(
              stream: _service.notlarStream(
                paylasimTuru: _aktifFiltre == 'hepsi' ? null : _aktifFiltre,
              ),
              builder: (context, snap) {
                if (snap.connectionState == ConnectionState.waiting) {
                  return const Center(
                    child: CircularProgressIndicator(color: AppColors.accent),
                  );
                }
                if (snap.hasError) {
                  return _ErrorView(hata: snap.error.toString());
                }

                final notlar = _filtrele(snap.data ?? []);

                if (notlar.isEmpty) {
                  return _EmptyView(
                    filtre: _aktifFiltre,
                    onPaylas: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const NoteUploadScreen()),
                    ),
                  );
                }

                return RefreshIndicator(
                  color: AppColors.accent,
                  onRefresh: () async {
                    setState(() {});
                  },
                  child: ListView.builder(
                    padding: const EdgeInsets.only(top: 8, bottom: 100),
                    itemCount: notlar.length,
                    itemBuilder: (context, i) {
                      final note = notlar[i];
                      return NoteCard(
                        note: note,
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => NoteDetailScreen(
                              note: note,
                              currentUserId: currentUid,
                            ),
                          ),
                        ),
                        onOptions: () => NoteOptionsBottomSheet.show(
                          context: context,
                          note: note,
                          currentUserId: currentUid,
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
      floatingActionButton: _buildFab(context),
    );
  }

  AppBar _buildAppBar() {
    return AppBar(
      backgroundColor: AppColors.surface,
      foregroundColor: AppColors.textPrimary,
      elevation: 0,
      centerTitle: false,
      title: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF312E81), Color(0xFF6366F1)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(10),
            ),
            child:
                const Icon(Icons.menu_book_rounded, size: 18, color: Colors.white),
          ),
          const SizedBox(width: 10),
          const Text(
            'Notlar',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ),
          ),
        ],
      ),
      actions: [
        IconButton(
          icon: Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: AppColors.accentSoft,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.help_outline_rounded,
                size: 18, color: AppColors.accent),
          ),
          tooltip: 'Nasıl Çalışır?',
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const NoteRehberiScreen()),
          ),
        ),
        const SizedBox(width: 4),
      ],
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(1),
        child: Container(height: 1, color: AppColors.border),
      ),
    );
  }

  Widget _buildTabBar() {
    return Container(
      color: AppColors.surface,
      child: TabBar(
        controller: _tabController,
        labelColor: AppColors.accent,
        unselectedLabelColor: AppColors.textSecondary,
        indicatorColor: AppColors.accent,
        indicatorWeight: 2.5,
        labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
        unselectedLabelStyle: const TextStyle(fontSize: 13),
        tabs: const [
          Tab(text: 'Tümü'),
          Tab(text: 'Ücretsiz'),
          Tab(text: 'Satışta'),
          Tab(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.help_outline_rounded, size: 13),
                SizedBox(width: 4),
                Text('Talepler'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFab(BuildContext context) {
    final isLoggedIn = FirebaseAuth.instance.currentUser != null;
    return FloatingActionButton.extended(
      onPressed: () {
        if (!isLoggedIn) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Not paylaşmak için giriş yapmalısınız.'),
              backgroundColor: AppColors.error,
            ),
          );
          return;
        }
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const NoteUploadScreen()),
        );
      },
      backgroundColor: AppColors.accent,
      foregroundColor: Colors.white,
      icon: const Icon(Icons.upload_file_rounded, size: 20),
      label: const Text(
        'Not Paylaş',
        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
      ),
    );
  }
}

// ── Arama Kutusu ──────────────────────────────────────────────────────────────

class _SearchBar extends StatelessWidget {
  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  const _SearchBar({required this.controller, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.surface,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        style:
            const TextStyle(fontSize: 14, color: AppColors.textPrimary),
        decoration: InputDecoration(
          hintText: 'Başlık, ders veya üniversite ara...',
          hintStyle: const TextStyle(
            fontSize: 13,
            color: AppColors.textMuted,
          ),
          prefixIcon: const Icon(Icons.search_rounded,
              color: AppColors.textMuted, size: 20),
          suffixIcon: controller.text.isNotEmpty
              ? IconButton(
                  icon: const Icon(Icons.close_rounded,
                      color: AppColors.textMuted, size: 18),
                  onPressed: () {
                    controller.clear();
                    onChanged('');
                  },
                )
              : null,
          filled: true,
          fillColor: AppColors.surfaceSecondary,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none,
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: AppColors.accent, width: 1.5),
          ),
        ),
      ),
    );
  }
}

// ── Boş Durum ─────────────────────────────────────────────────────────────────

class _EmptyView extends StatelessWidget {
  final String filtre;
  final VoidCallback onPaylas;
  const _EmptyView({required this.filtre, required this.onPaylas});

  @override
  Widget build(BuildContext context) {
    final String baslik = switch (filtre) {
      'bagis' => 'Henüz ücretsiz not yok',
      'satis' => 'Satışta not bulunamadı',
      _ => 'Henüz not paylaşılmamış',
    };
    final String mesaj = switch (filtre) {
      'bagis' => 'Ders notlarını ücretsiz bağışlayarak\nbir öğrencinin hayatını kolaylaştır!',
      'satis' => 'Notlarını satışa çıkararak\nkampüste kazanç elde et!',
      _ => 'Ders notlarını paylaş,\nbağışla veya sat!',
    };

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 90,
              height: 90,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(28),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF6366F1).withOpacity(0.3),
                    blurRadius: 20,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: const Icon(Icons.menu_book_rounded,
                  size: 44, color: Colors.white),
            ),
            const SizedBox(height: 24),
            Text(
              baslik,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              mesaj,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 14,
                color: AppColors.textSecondary,
                height: 1.6,
              ),
            ),
            const SizedBox(height: 28),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton.icon(
                onPressed: onPaylas,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.accent,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16)),
                  elevation: 0,
                ),
                icon: const Icon(Icons.upload_file_rounded, size: 20),
                label: const Text(
                  'Not Paylaş',
                  style: TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Hata Durumu ───────────────────────────────────────────────────────────────

class _ErrorView extends StatelessWidget {
  final String hata;
  const _ErrorView({required this.hata});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.error_outline_rounded,
              size: 48, color: AppColors.error),
          const SizedBox(height: 16),
          const Text(
            'Notlar yüklenirken bir hata oluştu.',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 14),
          ),
        ],
      ),
    );
  }
}
