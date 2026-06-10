import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../../theme/app_colors.dart';
import 'Note.dart';
import 'NoteEditScreen.dart';
import 'NoteService.dart';

const _kNoteWebFallback = 'https://etucampusapp.web.app/note';

class NoteOptionsBottomSheet extends StatefulWidget {
  const NoteOptionsBottomSheet({
    super.key,
    required this.note,
    required this.isOwner,
  });

  final Note note;
  final bool isOwner;

  static Future<void> show({
    required BuildContext context,
    required Note note,
    required String? currentUserId,
  }) {
    final isOwner = currentUserId != null && currentUserId == note.userId;
    return showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => NoteOptionsBottomSheet(note: note, isOwner: isOwner),
    );
  }

  @override
  State<NoteOptionsBottomSheet> createState() => _NoteOptionsBottomSheetState();
}

class _NoteOptionsBottomSheetState extends State<NoteOptionsBottomSheet> {
  final _db   = FirebaseFirestore.instance;
  final _auth = FirebaseAuth.instance;

  bool    _isLoading     = false;
  String? _loadingAction;

  String? get _myUid => _auth.currentUser?.uid;

  void _setLoading(String? action) {
    if (mounted) setState(() { _isLoading = action != null; _loadingAction = action; });
  }

  // ── Paylaş ────────────────────────────────────────────────────────────────

  String get _deepLink => '$_kNoteWebFallback?noteId=${widget.note.id}';

  Future<void> _shareNote() async {
    Navigator.pop(context);
    final dersStr  = widget.note.ders.isNotEmpty ? '\nDers: ${widget.note.ders}' : '';
    final bolumStr = widget.note.bolum.isNotEmpty ? '\nBölüm: ${widget.note.bolum}' : '';
    final turStr   = widget.note.isFree ? ' (Ücretsiz)' : '';
    await Share.share(
      '${widget.note.baslik}$turStr\nErzurum Kampüs uygulamasında paylaşılan not!$dersStr$bolumStr\n\n$_deepLink',
      subject: widget.note.baslik,
    );
  }

  Future<void> _copyLink() async {
    await Clipboard.setData(ClipboardData(text: _deepLink));
    if (mounted) {
      Navigator.pop(context);
      _snack('Not linki panoya kopyalandı!', AppColors.success);
    }
  }

  // ── Düzenle ───────────────────────────────────────────────────────────────

  void _editNote() {
    Navigator.pop(context);
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => NoteEditScreen(note: widget.note)),
    );
  }

  // ── Sil ───────────────────────────────────────────────────────────────────

  Future<void> _deleteNote() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Notu Sil',
            style: TextStyle(fontWeight: FontWeight.w800)),
        content: const Text(
          'Bu notu silmek istediğinize emin misiniz?\nBu işlem geri alınamaz.',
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
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
            child: const Text('Sil',
                style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    _setLoading('delete');
    try {
      await NoteService.instance.notSil(widget.note.id);
      if (mounted) {
        _snack('Not başarıyla silindi.', AppColors.success);
        if (Navigator.canPop(context)) Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) _snack('Silme başarısız: $e', AppColors.error);
    } finally {
      _setLoading(null);
    }
  }

  // ── Şikayet ───────────────────────────────────────────────────────────────

  Future<void> _reportNote() async {
    if (_myUid == null) {
      _snack('Giriş yapmalısınız.', AppColors.error);
      return;
    }

    const sebepler = [
      'Uygunsuz içerik',
      'Telif hakkı ihlali',
      'Yanıltıcı bilgi',
      'Spam / reklam',
      'Diğer',
    ];
    String? secilenSebep;

    final onay = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          backgroundColor: AppColors.surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Row(children: [
            Icon(Icons.flag_rounded, color: AppColors.error, size: 22),
            SizedBox(width: 8),
            Text('Şikayet Et',
                style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary)),
          ]),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Şikayet sebebini seçin:',
                  style: TextStyle(
                      fontSize: 13, color: AppColors.textSecondary)),
              const SizedBox(height: 12),
              ...sebepler.map((s) => RadioListTile<String>(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(s,
                        style: const TextStyle(
                            fontSize: 13, color: AppColors.textPrimary)),
                    value: s,
                    groupValue: secilenSebep,
                    activeColor: AppColors.error,
                    onChanged: (v) => setS(() => secilenSebep = v),
                  )),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('İptal',
                  style: TextStyle(color: AppColors.textSecondary)),
            ),
            ElevatedButton(
              onPressed: secilenSebep == null
                  ? null
                  : () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.error,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
                elevation: 0,
              ),
              child: const Text('Gönder'),
            ),
          ],
        ),
      ),
    );

    if (onay != true || secilenSebep == null || !mounted) return;

    _setLoading('report');
    try {
      final basarili =
          await NoteService.instance.sikayetEt(widget.note.id, secilenSebep!);
      if (mounted) {
        _snack(
          basarili
              ? 'Şikayetiniz iletildi. Teşekkürler.'
              : 'Bu notu zaten şikayet ettiniz.',
          basarili ? AppColors.success : AppColors.warning,
        );
        if (Navigator.canPop(context)) Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) _snack('Şikayet iletilemedi: $e', AppColors.error);
    } finally {
      _setLoading(null);
    }
  }

  // ── Kullanıcıyı Engelle ───────────────────────────────────────────────────

  Future<void> _blockUser() async {
    if (_myUid == null) {
      _snack('Giriş yapmalısınız.', AppColors.error);
      return;
    }
    if (_myUid == widget.note.userId) {
      _snack('Kendinizi engelleyemezsiniz.', AppColors.error);
      return;
    }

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

    _setLoading('block');
    try {
      await _db
          .collection('users')
          .doc(_myUid)
          .collection('blockedUsers')
          .doc(widget.note.userId)
          .set({
        'blockedUserId': widget.note.userId,
        'blockedAt': FieldValue.serverTimestamp(),
        'source': 'note',
      });
      if (mounted) {
        _snack('Kullanıcı engellendi.', AppColors.error);
        if (Navigator.canPop(context)) Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) _snack('Engelleme başarısız: $e', AppColors.error);
    } finally {
      _setLoading(null);
    }
  }

  void _snack(String msg, Color color) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(msg,
            style: const TextStyle(
                color: Colors.white, fontWeight: FontWeight.w600)),
        backgroundColor: color,
        behavior: SnackBarBehavior.floating,
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.all(16),
      ));
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(
          0, 12, 0, MediaQuery.of(context).padding.bottom + 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Handle
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                  color: const Color(0xFFE2E8F0),
                  borderRadius: BorderRadius.circular(2)),
            ),
          ),
          const SizedBox(height: 16),

          // Başlık
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                    color: AppColors.accentSoft,
                    borderRadius: BorderRadius.circular(12)),
                child: const Icon(Icons.menu_book_rounded,
                    color: AppColors.accent, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  const Text('Seçenekler',
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF1E1B4B))),
                  Text(
                    widget.note.baslik,
                    style: const TextStyle(
                        fontSize: 12, color: Color(0xFF94A3B8)),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ]),
              ),
            ]),
          ),
          const SizedBox(height: 12),
          const Divider(height: 1, color: Color(0xFFF1F5F9)),
          const SizedBox(height: 4),

          // İlan sahibi seçenekleri
          if (widget.isOwner) ...[
            _tile(
              icon: Icons.edit_rounded,
              label: 'Notu Düzenle',
              sub: 'Bilgileri güncelle',
              iconBg: AppColors.accentSoft,
              iconColor: AppColors.accent,
              onTap: _editNote,
              action: 'edit',
            ),
            _tile(
              icon: Icons.delete_rounded,
              label: 'Notu Sil',
              sub: 'Bu işlem geri alınamaz',
              iconBg: AppColors.errorSoft,
              iconColor: AppColors.error,
              onTap: _deleteNote,
              action: 'delete',
              destructive: true,
            ),
          ] else ...[
            _tile(
              icon: Icons.flag_rounded,
              label: 'Notu Şikâyet Et',
              sub: 'Uygunsuz içerik bildir',
              iconBg: AppColors.errorSoft,
              iconColor: AppColors.error,
              onTap: _reportNote,
              action: 'report',
              destructive: true,
            ),
            _tile(
              icon: Icons.person_off_rounded,
              label: 'Kullanıcıyı Engelle',
              sub: 'Bir daha görmemek için',
              iconBg: const Color(0xFFFFF7ED),
              iconColor: AppColors.warning,
              onTap: _blockUser,
              action: 'block',
            ),
          ],

          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Divider(height: 20, color: Colors.grey.shade100),
          ),

          _tile(
            icon: Icons.share_rounded,
            label: 'Paylaş',
            sub: 'WhatsApp, Telegram ve diğerleri',
            iconBg: const Color(0xFFEFF6FF),
            iconColor: const Color(0xFF3B82F6),
            onTap: _shareNote,
            action: 'share',
          ),
          _tile(
            icon: Icons.link_rounded,
            label: 'Linki Kopyala',
            sub: 'Not linkini panoya kopyala',
            iconBg: const Color(0xFFF0FDF4),
            iconColor: const Color(0xFF16A34A),
            onTap: _copyLink,
            action: 'copyLink',
          ),

          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Divider(height: 20, color: Colors.grey.shade100),
          ),

          _tile(
            icon: Icons.close_rounded,
            label: 'Kapat',
            sub: '',
            iconBg: AppColors.surfaceSecondary,
            iconColor: AppColors.textMuted,
            onTap: () => Navigator.pop(context),
            action: 'close',
          ),
        ],
      ),
    );
  }

  Widget _tile({
    required IconData icon,
    required String label,
    required String sub,
    required Color iconBg,
    required Color iconColor,
    required VoidCallback onTap,
    required String action,
    bool destructive = false,
  }) {
    final loading = _isLoading && _loadingAction == action;
    return InkWell(
      onTap: _isLoading ? null : onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        child: Row(children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
                color: iconBg, borderRadius: BorderRadius.circular(13)),
            child: loading
                ? Padding(
                    padding: const EdgeInsets.all(12),
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: iconColor))
                : Icon(icon, size: 22, color: iconColor),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
              Text(label,
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: destructive
                          ? AppColors.error
                          : const Color(0xFF1E1B4B))),
              if (sub.isNotEmpty)
                Text(sub,
                    style: const TextStyle(
                        fontSize: 11, color: Color(0xFF94A3B8))),
            ]),
          ),
          if (!loading)
            const Icon(Icons.chevron_right_rounded,
                size: 18, color: Color(0xFFCBD5E1)),
        ]),
      ),
    );
  }
}
