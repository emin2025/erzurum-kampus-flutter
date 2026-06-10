import 'package:erzurum_kampus/theme/app_colors.dart';
import 'package:flutter/material.dart';

import 'package:erzurum_kampus/screens/ChatScreen.dart';
import 'Note.dart';
import 'NoteService.dart';

class NoteRequestsScreen extends StatelessWidget {
  final Note note;
  const NoteRequestsScreen({super.key, required this.note});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Talepler',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
            Text(
              note.baslik,
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
                fontWeight: FontWeight.w400,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: AppColors.border),
        ),
      ),
      body: StreamBuilder<List<NoteTalep>>(
        stream: NoteService.instance.taleplerStream(note.id),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(color: AppColors.accent),
            );
          }

          final talepler = snap.data ?? [];

          if (talepler.isEmpty) {
            return _EmptyView();
          }

          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: talepler.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (context, i) => _TalepKarti(
              talep: talepler[i],
              noteId: note.id,
            ),
          );
        },
      ),
    );
  }
}

// ── Talep Kartı ───────────────────────────────────────────────────────────────

class _TalepKarti extends StatefulWidget {
  final NoteTalep talep;
  final String noteId;
  const _TalepKarti({required this.talep, required this.noteId});

  @override
  State<_TalepKarti> createState() => _TalepKartiState();
}

class _TalepKartiState extends State<_TalepKarti> {
  bool _yukleniyor = false;

  Future<void> _onayla() async {
    setState(() => _yukleniyor = true);
    try {
      await NoteService.instance.talepOnayla(widget.noteId, widget.talep.id);
    } finally {
      if (mounted) setState(() => _yukleniyor = false);
    }
  }

  Future<void> _reddet() async {
    setState(() => _yukleniyor = true);
    try {
      await NoteService.instance.talepReddet(widget.noteId, widget.talep.id);
    } finally {
      if (mounted) setState(() => _yukleniyor = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final talep = widget.talep;
    final isPending = talep.durum == 'bekliyor';
    final isApproved = talep.durum == 'onaylandi';
    final isRejected = talep.durum == 'reddedildi';

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isApproved
              ? const Color(0xFF22C55E).withOpacity(0.4)
              : isRejected
                  ? AppColors.error.withOpacity(0.3)
                  : AppColors.border,
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Kullanıcı Başlığı ──────────────────────
            Row(
              children: [
                _UserAvatar(photoUrl: talep.userPhotoUrl, name: talep.userAd),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        talep.userAd,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      if (talep.timestamp != null)
                        Text(
                          _tarihFormat(talep.timestamp!),
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.textMuted,
                          ),
                        ),
                    ],
                  ),
                ),
                _DurumBadge(durum: talep.durum),
              ],
            ),

            // ── Mesaj ─────────────────────────────────
            if (talep.mesaj.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.surfaceSecondary,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '"${talep.mesaj}"',
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                    fontStyle: FontStyle.italic,
                    height: 1.5,
                  ),
                ),
              ),
            ],

            const SizedBox(height: 14),
            const Divider(color: AppColors.border, height: 1),
            const SizedBox(height: 14),

            // ── Aksiyon Butonları ──────────────────────
            if (_yukleniyor)
              const Center(
                child: SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    color: AppColors.accent,
                    strokeWidth: 2.5,
                  ),
                ),
              )
            else
              Row(
                children: [
                  // Mesaj Gönder
                  Expanded(
                    child: _OutlineButton(
                      label: 'Mesajlaş',
                      icon: Icons.chat_bubble_outline_rounded,
                      renk: AppColors.accent,
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => ChatScreen(hedefUserId: talep.id),
                        ),
                      ),
                    ),
                  ),
                  if (isPending) ...[
                    const SizedBox(width: 8),
                    Expanded(
                      child: _OutlineButton(
                        label: 'Reddet',
                        icon: Icons.close_rounded,
                        renk: AppColors.error,
                        onTap: _reddet,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _FilledButton(
                        label: 'Onayla',
                        icon: Icons.check_rounded,
                        renk: const Color(0xFF22C55E),
                        onTap: _onayla,
                      ),
                    ),
                  ],
                  if (isApproved) ...[
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 2,
                      child: _FilledButton(
                        label: 'Onaylandı',
                        icon: Icons.check_circle_rounded,
                        renk: const Color(0xFF22C55E),
                        onTap: null,
                      ),
                    ),
                  ],
                  if (isRejected) ...[
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 2,
                      child: _OutlineButton(
                        label: 'Reddedildi',
                        icon: Icons.cancel_outlined,
                        renk: AppColors.error,
                        onTap: null,
                      ),
                    ),
                  ],
                ],
              ),
          ],
        ),
      ),
    );
  }

  String _tarihFormat(DateTime dt) {
    final now = DateTime.now();
    final diff = now.difference(dt);
    if (diff.inMinutes < 1) return 'Az önce';
    if (diff.inHours < 1) return '${diff.inMinutes} dk önce';
    if (diff.inDays < 1) return '${diff.inHours} sa önce';
    if (diff.inDays < 7) return '${diff.inDays} gün önce';
    return '${dt.day}.${dt.month}.${dt.year}';
  }
}

// ── Yardımcı Widget'lar ───────────────────────────────────────────────────────

class _UserAvatar extends StatelessWidget {
  final String photoUrl;
  final String name;
  const _UserAvatar({required this.photoUrl, required this.name});

  @override
  Widget build(BuildContext context) {
    if (photoUrl.isNotEmpty) {
      return CircleAvatar(
        radius: 22,
        backgroundImage: NetworkImage(photoUrl),
        backgroundColor: AppColors.surfaceSecondary,
      );
    }
    return CircleAvatar(
      radius: 22,
      backgroundColor: AppColors.accent.withOpacity(0.15),
      child: Text(
        name.isNotEmpty ? name[0].toUpperCase() : '?',
        style: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: AppColors.accent,
        ),
      ),
    );
  }
}

class _DurumBadge extends StatelessWidget {
  final String durum;
  const _DurumBadge({required this.durum});

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (durum) {
      'onaylandi' => ('Onaylandı', const Color(0xFF22C55E)),
      'reddedildi' => ('Reddedildi', AppColors.error),
      _ => ('Bekliyor', const Color(0xFFF59E0B)),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withOpacity(0.4)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

class _FilledButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color renk;
  final VoidCallback? onTap;
  const _FilledButton(
      {required this.label,
      required this.icon,
      required this.renk,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 40,
      child: ElevatedButton.icon(
        onPressed: onTap,
        style: ElevatedButton.styleFrom(
          backgroundColor: onTap == null ? renk.withOpacity(0.6) : renk,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          elevation: 0,
        ),
        icon: Icon(icon, size: 16),
        label: Text(label,
            style:
                const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
      ),
    );
  }
}

class _OutlineButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color renk;
  final VoidCallback? onTap;
  const _OutlineButton(
      {required this.label,
      required this.icon,
      required this.renk,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 40,
      child: OutlinedButton.icon(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          foregroundColor: renk,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          side: BorderSide(color: renk.withOpacity(0.6)),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
        icon: Icon(icon, size: 16),
        label: Text(label,
            style:
                const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
      ),
    );
  }
}

class _EmptyView extends StatelessWidget {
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
                color: AppColors.accent.withOpacity(0.1),
                borderRadius: BorderRadius.circular(24),
              ),
              child: const Icon(
                Icons.inbox_rounded,
                size: 40,
                color: AppColors.accent,
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              'Henüz talep yok',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Bu nota gelen talepler burada görünecek.\nTalep geldiğinde onaylayıp PDF erişimini açabilirsin.',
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
