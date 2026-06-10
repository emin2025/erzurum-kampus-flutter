import 'package:erzurum_kampus/theme/app_colors.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'Note.dart';
import 'NoteCard.dart';
import 'NoteDetailScreen.dart';
import 'NoteService.dart';

class ErisilebilirNotlarScreen extends StatelessWidget {
  const ErisilebilirNotlarScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final currentUid = FirebaseAuth.instance.currentUser?.uid;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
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
                  colors: [Color(0xFF059669), Color(0xFF10B981)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.lock_open_rounded,
                  size: 18, color: Colors.white),
            ),
            const SizedBox(width: 10),
            const Text(
              'Notlarım',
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
      ),
      body: _ErisilebilirBody(currentUid: currentUid),
    );
  }
}

class _ErisilebilirBody extends StatelessWidget {
  final String? currentUid;
  const _ErisilebilirBody({required this.currentUid});

  @override
  Widget build(BuildContext context) {
    if (currentUid == null) {
      return const _GirisYapView();
    }

    final service = NoteService.instance;

    return CustomScrollView(
      slivers: [
        // ── Benim Notlarım ──────────────────────────────────────
        _SectionHeader(
          icon: Icons.upload_file_rounded,
          title: 'Yüklediğim Notlar',
          color: AppColors.accent,
        ),
        StreamBuilder<List<Note>>(
          stream: service.benimNotlarim(),
          builder: (context, snap) {
            if (snap.connectionState == ConnectionState.waiting) {
              return const SliverToBoxAdapter(
                child: _Yuklen(),
              );
            }
            final notlar = snap.data ?? [];
            if (notlar.isEmpty) {
              return const SliverToBoxAdapter(
                child: _BosAlani(mesaj: 'Henüz not yüklemediniz.'),
              );
            }
            return SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, i) => NoteCard(
                  note: notlar[i],
                  onTap: () => _detaya(context, notlar[i], currentUid),
                ),
                childCount: notlar.length,
              ),
            );
          },
        ),

        const SliverToBoxAdapter(child: SizedBox(height: 8)),

        // ── Erişim Kazandığım Notlar ─────────────────────────────
        _SectionHeader(
          icon: Icons.lock_open_rounded,
          title: 'Erişim Kazandığım Notlar',
          color: const Color(0xFF059669),
        ),
        StreamBuilder<List<Note>>(
          stream: service.erisilebilirNotlarStream(),
          builder: (context, snap) {
            if (snap.connectionState == ConnectionState.waiting) {
              return const SliverToBoxAdapter(child: _Yuklen());
            }
            final notlar = snap.data ?? [];
            if (notlar.isEmpty) {
              return const SliverToBoxAdapter(
                child: _BosAlani(
                  mesaj:
                      'Henüz erişim kazandığınız ücretli not yok.\nSatıcı talebinizi onayladıktan sonra burada görünür.',
                ),
              );
            }
            return SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, i) => NoteCard(
                  note: notlar[i],
                  onTap: () => _detaya(context, notlar[i], currentUid),
                ),
                childCount: notlar.length,
              ),
            );
          },
        ),

        const SliverToBoxAdapter(child: SizedBox(height: 32)),
      ],
    );
  }

  void _detaya(BuildContext context, Note note, String? uid) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => NoteDetailScreen(note: note, currentUserId: uid),
      ),
    );
  }
}

// ── Yardımcı Widget'lar ───────────────────────────────────────────────────────

class _SectionHeader extends StatelessWidget {
  final IconData icon;
  final String title;
  final Color color;
  const _SectionHeader(
      {required this.icon, required this.title, required this.color});

  @override
  Widget build(BuildContext context) {
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
        child: Row(
          children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(width: 8),
            Text(
              title,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Yuklen extends StatelessWidget {
  const _Yuklen();

  @override
  Widget build(BuildContext context) => const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(
            child: CircularProgressIndicator(color: AppColors.accent)),
      );
}

class _BosAlani extends StatelessWidget {
  final String mesaj;
  const _BosAlani({required this.mesaj});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.border),
          ),
          child: Text(
            mesaj,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 13,
              color: AppColors.textSecondary,
              height: 1.6,
            ),
          ),
        ),
      );
}

class _GirisYapView extends StatelessWidget {
  const _GirisYapView();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: AppColors.accentSoft,
                borderRadius: BorderRadius.circular(24),
              ),
              child:
                  const Icon(Icons.lock_rounded, size: 40, color: AppColors.accent),
            ),
            const SizedBox(height: 20),
            const Text(
              'Giriş Yapmalısınız',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Erişilebilir notlarınızı görmek için\ngiriş yapmanız gerekiyor.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary,
                height: 1.6,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
