import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:erzurum_kampus/theme/app_colors.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'Note.dart';
import 'NoteDetailScreen.dart';
import 'NoteRequestCard.dart';
import 'NoteRequestModel.dart';
import 'NoteRequestScreen.dart';
import 'NoteRequestService.dart';
import 'NoteUploadScreen.dart';

class NoteRequestFeedScreen extends StatefulWidget {
  const NoteRequestFeedScreen({super.key});

  @override
  State<NoteRequestFeedScreen> createState() => _NoteRequestFeedScreenState();
}

class _NoteRequestFeedScreenState extends State<NoteRequestFeedScreen>
    with SingleTickerProviderStateMixin {
  final _service          = NoteRequestService.instance;
  final _searchController = TextEditingController();

  late final TabController _tabController;
  String _aramaMetni   = '';
  String? _durumFiltre;  // null=Tümü, 'bekliyor', 'karsilandi'

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(() {
      if (_tabController.indexIsChanging) return;
      setState(() {
        switch (_tabController.index) {
          case 1:
            _durumFiltre = 'bekliyor';
          case 2:
            _durumFiltre = 'karsilandi';
          default:
            _durumFiltre = null;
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

  List<NoteRequest> _filtrele(List<NoteRequest> talepler) {
    if (_aramaMetni.isEmpty) return talepler;
    final ara = _aramaMetni.toLowerCase();
    return talepler.where((t) {
      return t.dersAdi.toLowerCase().contains(ara) ||
          t.bolum.toLowerCase().contains(ara) ||
          t.fakulte.toLowerCase().contains(ara) ||
          t.aciklama.toLowerCase().contains(ara);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final currentUid = FirebaseAuth.instance.currentUser?.uid;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: _buildAppBar(),
      floatingActionButton: _buildFab(context),
      body: Column(
        children: [
          // ── Arama ──────────────────────────────
          _SearchBar(
            controller: _searchController,
            onChanged: (v) => setState(() => _aramaMetni = v),
          ),

          // ── Tab Bar ────────────────────────────
          _buildTabBar(),

          // ── Liste ──────────────────────────────
          Expanded(
            child: StreamBuilder<List<NoteRequest>>(
              stream: _service.talepleriDinle(durumFiltre: _durumFiltre),
              builder: (context, snap) {
                if (snap.connectionState == ConnectionState.waiting) {
                  return const Center(
                    child: CircularProgressIndicator(color: AppColors.accent),
                  );
                }
                if (snap.hasError) {
                  return Center(
                    child: Text('Hata: ${snap.error}',
                        style: const TextStyle(color: AppColors.error)),
                  );
                }

                final talepler = _filtrele(snap.data ?? []);

                if (talepler.isEmpty) {
                  return _EmptyView(
                    filtre: _durumFiltre,
                    onTalepEt: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const NoteRequestScreen()),
                    ),
                  );
                }

                return RefreshIndicator(
                  color: AppColors.accent,
                  onRefresh: () async => setState(() {}),
                  child: ListView.builder(
                    padding: const EdgeInsets.only(top: 8, bottom: 100),
                    itemCount: talepler.length,
                    itemBuilder: (context, i) {
                      final talep = talepler[i];
                      return NoteRequestCard(
                        request: talep,
                        currentUserId: currentUid,
                        onKarsilaTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => NoteUploadScreen(
                              talepId: talep.id,
                              talepRequesterId: talep.userId,
                              talepDersAdi: talep.dersAdi,
                            ),
                          ),
                        ),
                        onSilTap: currentUid == talep.userId
                            ? () => _talepSil(talep)
                            : null,
                        onNotGoruntuleTap: talep.karsilayanNoteId != null
                            ? () => _notaGit(talep.karsilayanNoteId!)
                            : null,
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _notaGit(String noteId) async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection('notes')
          .doc(noteId)
          .get();
      if (!doc.exists) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Not bulunamadı veya silinmiş.'),
              backgroundColor: AppColors.error,
            ),
          );
        }
        return;
      }
      if (!mounted) return;
      final note = Note.fromMap(doc.data()!, doc.id);
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => NoteDetailScreen(
            note: note,
            currentUserId: FirebaseAuth.instance.currentUser?.uid,
          ),
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Not yüklenemedi. Lütfen tekrar deneyin.'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  Future<void> _talepSil(NoteRequest talep) async {
    final onay = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Talebi Sil',
            style: TextStyle(fontWeight: FontWeight.w800)),
        content: const Text('Bu talebi silmek istiyor musunuz?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Vazgeç',
                style: TextStyle(color: AppColors.textSecondary)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
            child: const Text('Sil'),
          ),
        ],
      ),
    );
    if (onay != true) return;
    await _service.talepSil(talep.id);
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
                colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.help_outline_rounded,
                size: 18, color: Colors.white),
          ),
          const SizedBox(width: 10),
          const Text(
            'Not Talepleri',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ),
          ),
        ],
      ),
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
        labelStyle:
            const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
        unselectedLabelStyle: const TextStyle(fontSize: 13),
        tabs: const [
          Tab(text: 'Tümü'),
          Tab(text: 'Bekleyen'),
          Tab(text: 'Karşılanan'),
        ],
      ),
    );
  }

  Widget _buildFab(BuildContext context) {
    final isLoggedIn = FirebaseAuth.instance.currentUser != null;
    return FloatingActionButton.extended(
      onPressed: () {
        if (!isLoggedIn) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Not istemek için giriş yapmalısınız.'),
            backgroundColor: AppColors.error,
          ));
          return;
        }
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const NoteRequestScreen()),
        );
      },
      backgroundColor: const Color(0xFF6366F1),
      foregroundColor: Colors.white,
      icon: const Icon(Icons.add_rounded, size: 20),
      label: const Text(
        'Not İste',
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
          hintText: 'Ders adı, bölüm ara...',
          hintStyle:
              const TextStyle(fontSize: 13, color: AppColors.textMuted),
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
              const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide.none,
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide:
                const BorderSide(color: AppColors.accent, width: 1.5),
          ),
        ),
      ),
    );
  }
}

// ── Boş Durum ─────────────────────────────────────────────────────────────────

class _EmptyView extends StatelessWidget {
  final String? filtre;
  final VoidCallback onTalepEt;
  const _EmptyView({this.filtre, required this.onTalepEt});

  @override
  Widget build(BuildContext context) {
    final mesaj = filtre == 'karsilandi'
        ? 'Henüz karşılanan talep yok.'
        : filtre == 'bekliyor'
            ? 'Şu an bekleyen talep yok.'
            : 'Henüz hiç not talebi yok.\nİlk talebi sen oluştur!';

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.help_outline_rounded,
                size: 72, color: AppColors.textMuted),
            const SizedBox(height: 16),
            Text(
              mesaj,
              textAlign: TextAlign.center,
              style: const TextStyle(
                  fontSize: 15, color: AppColors.textSecondary, height: 1.5),
            ),
            if (filtre == null) ...[
              const SizedBox(height: 20),
              ElevatedButton.icon(
                onPressed: onTalepEt,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF6366F1),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(
                      horizontal: 20, vertical: 12),
                ),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Not İste',
                    style: TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 14)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
