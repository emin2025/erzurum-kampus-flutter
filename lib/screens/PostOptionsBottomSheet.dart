import 'dart:async';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:erzurum_kampus/core/ilan_metinleri.dart';
import 'package:erzurum_kampus/screens/FilterOptions.dart';
import 'package:erzurum_kampus/screens/NewPostScreenState.dart';
import 'package:erzurum_kampus/screens/PostCacheService.dart';
import 'package:erzurum_kampus/screens/PostUploadService.dart';
import 'package:erzurum_kampus/services/ilan_olaylari.dart';
import 'package:erzurum_kampus/theme/app_colors.dart';
import 'package:erzurum_kampus/widgets/ilan_durum_akisi.dart';
import 'package:erzurum_kampus/widgets/kampus_bildirim.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';


const _kWebFallback = 'https://etucampusapp.web.app/post';

/// Seçenekler menüsünün, onu açan ekrana bildirdiği sonuç.
enum PostSecenekSonucu {
  /// İlan düzenlenip kaydedildi: ilanı gösteren ekran yeniden yüklemeli.
  duzenlendi,

  /// İlan silindi: ilanı gösteren ekran kapanmalı.
  silindi,

  /// İlan sahibi engellendi: onun ilanında kalmanın anlamı yok.
  engellendi,

  /// İlan "tamamlandı" yapıldı ya da yeniden yayına alındı.
  durumDegisti,
}

/// Menünün kendi içinde döndürdüğü seçim. Düzenleme ekranı [show]dan açılır
/// ki kaydedilip kaydedilmediği çağırana iletilebilsin.
enum _Secim { duzenle, silindi, engellendi, durumDegisti }

class PostOptionsBottomSheet extends StatefulWidget {
  const PostOptionsBottomSheet({
    super.key,
    required this.postId,

    required this.isOwner,
    required this.ownerId,
    required this.kategori,
    this.postTitle,
    this.paylasimTuru,
    this.kayipTuru,
    this.durum,
  });

  final String  postId;
  final bool    isOwner;
  final String  ownerId;
  final String? kategori;
  final String? postTitle;
  final String? paylasimTuru;
  final String? kayipTuru;

  /// İlanın durumu (bkz. IlanDurumu); sahibine "Satıldı" / "Yeniden Yayına
  /// Al" seçeneğini doğru göstermek için.
  final String? durum;

  /// Menüyü açar. Düzenleme seçilirse düzenleme ekranını da açar; ilan
  /// kaydedilirse [PostSecenekSonucu.duzenlendi] döner.
  static Future<PostSecenekSonucu?> show({
    required BuildContext context,
    required String postId,
    required bool isOwner,
    required String ownerId,
    required String? kategori,
    String? postTitle,
    String? paylasimTuru,
    String? kayipTuru,
    String? durum,
  }) async {
    final secim = await showModalBottomSheet<_Secim>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => PostOptionsBottomSheet(
        postId:       postId,
        isOwner:      isOwner,
        ownerId:      ownerId,
        kategori:     kategori,
        postTitle:    postTitle,
        paylasimTuru: paylasimTuru,
        kayipTuru:    kayipTuru,
        durum:        durum,
      ),
    );
    // Sayfalanan listeler canlı dinlenmez: değişikliği olay olarak duyur.
    switch (secim) {
      case _Secim.duzenle:
        if (!context.mounted) return null;
        final kaydedildi = await Navigator.of(context).push<bool>(
          MaterialPageRoute(builder: (_) => NewPostScreen(editPostId: postId)),
        );
        if (kaydedildi != true) return null;
        IlanOlaylari.yayinla(IlanDegisti(postId));
        return PostSecenekSonucu.duzenlendi;
      case _Secim.silindi:
        IlanOlaylari.yayinla(IlanSilindi(postId));
        return PostSecenekSonucu.silindi;
      case _Secim.engellendi:
        return PostSecenekSonucu.engellendi;
      case _Secim.durumDegisti:
        return PostSecenekSonucu.durumDegisti; // olayı servis yayınladı
      case null:
        return null;
    }
  }

  @override
  State<PostOptionsBottomSheet> createState() => _PostOptionsBottomSheetState();
}

class _PostOptionsBottomSheetState extends State<PostOptionsBottomSheet> {
  final _db   = FirebaseFirestore.instance;
  final _auth = FirebaseAuth.instance;

  static const _zamanAsimi      = Duration(seconds: 12);
  static const _baglantiMesaji  = 'İnternet bağlantını kontrol edip tekrar dener misin?';

  bool    _isLoading     = false;
  String? _loadingAction;

  String? get _myUid    => _auth.currentUser?.uid;
  String  get _deepLink => '$_kWebFallback?postId=${widget.postId}';

  void _setLoading(String? action) {
    if (mounted) setState(() { _isLoading = action != null; _loadingAction = action; });
  }

  void _girisGerekli() => KampusToast.bilgi(
        'Önce giriş yapman gerekiyor',
        mesaj: 'Giriş yaptıktan sonra ilanları bildirebilir, kullanıcıları engelleyebilirsin.',
      );

  /// Teknik hatayı kullanıcıya gösterilecek nazik bir cümleye çevirir.
  static String _dostcaHata(Object e) {
    if (e is SocketException || e is TimeoutException) return _baglantiMesaji;
    if (e is FirebaseException) {
      switch (e.code) {
        case 'unavailable':
        case 'network-request-failed':
        case 'deadline-exceeded':
          return _baglantiMesaji;
        case 'permission-denied':
        case 'unauthenticated':
          return 'Bu işlem için yetkin görünmüyor. Çıkış yapıp tekrar giriş yapmayı dener misin?';
      }
    }
    return 'Birazdan tekrar dener misin?';
  }

  /// Firestore yazmaları çevrimdışıyken sıraya alınır ve bağlantı gelince
  /// kendiliğinden gönderilir. Bu yüzden zaman aşımı bir hata değil,
  /// "sırada" demektir: true → sunucuya ulaştı, false → sırada bekliyor.
  static Future<bool> _yaz(Future<void> islem) async {
    try {
      await islem.timeout(_zamanAsimi);
      return true;
    } on TimeoutException {
      return false;
    }
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  PAYLAŞ
  // ══════════════════════════════════════════════════════════════════════════

  /// Paylaşım metni ilanın türüne göre konuşur: kayıp eşyada yardım ister,
  /// bağışta ihtiyacı olana ulaşmayı, ikinci elde göz atmayı önerir.
  String get _paylasimMetni {
    final baslik = (widget.postTitle ?? '').trim().replaceAll(RegExp(r'\s+'), ' ');
    final ozet = baslik.characters.length > 90
        ? '${baslik.characters.take(89).toString().trimRight()}…'
        : baslik;
    final cagri = switch ((widget.paylasimTuru, widget.kayipTuru)) {
      ('Kayıp Eşya', 'buldum') =>
        '🔎 Bu eşya bulundu, sahibini arıyor. Sahibini tanıyor olabilirsin, paylaşır mısın?',
      ('Kayıp Eşya', 'kaybettim') =>
        '📢 Bu eşya kayıp. Gördüysen ya da bulduysan Erzurum Kampüs\'te ilan sahibine yazabilirsin.',
      ('Kayıp Eşya', _) =>
        '🔎 Bu kayıp eşyanın sahibine ulaşmasına yardım eder misin?',
      ('Bağış', _) =>
        '🎁 Bu eşya ücretsiz bağışlanıyor. İhtiyacı olan birine ulaşsın!',
      _ => '🛍️ Erzurum Kampüs uygulamasında bu ilana göz at!',
    };
    final kategori = widget.kategori != null ? '\nKategori: ${widget.kategori}' : '';
    return '${ozet.isEmpty ? '' : '$ozet\n\n'}$cagri$kategori\n\n$_deepLink';
  }

  Future<void> _sharePost() async {
    // iPad'de paylaşım penceresi ekrandaki bir kaynağa bağlanmak zorunda:
    // menü kapanmadan konumunu al.
    final kutu   = context.findRenderObject() as RenderBox?;
    final kaynak = (kutu != null && kutu.hasSize)
        ? kutu.localToGlobal(Offset.zero) & kutu.size
        : null;
    final metin = _paylasimMetni;
    Navigator.pop(context);
    try {
      await SharePlus.instance.share(ShareParams(
        text: metin,
        subject: 'Erzurum Kampüs · ${widget.paylasimTuru ?? 'İlan'}',
        sharePositionOrigin: kaynak,
      ));
    } catch (e) {
      debugPrint('Paylaşım açılamadı: $e');
      KampusToast.hata(
        'Paylaşım açılamadı',
        mesaj: 'İstersen "Linki Kopyala" ile bağlantıyı alıp kendin gönderebilirsin.',
      );
    }
  }

  Future<void> _copyLink() async {
    await Clipboard.setData(ClipboardData(text: _deepLink));
    HapticFeedback.selectionClick();
    KampusToast.basari(
      'Bağlantı kopyalandı',
      mesaj: 'İstediğin yere yapıştırıp paylaşabilirsin.',
      ikon: Icons.link_rounded,
    );
    if (mounted) Navigator.pop(context);
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  DÜZENLE — ekranı [PostOptionsBottomSheet.show] açar
  // ══════════════════════════════════════════════════════════════════════════

  void _editPost() => Navigator.pop(context, _Secim.duzenle);

  // ══════════════════════════════════════════════════════════════════════════
  //  DURUM — Satıldı / Teslim Edildi / Sahibine Ulaştı ⇄ Yeniden Yayına Al
  // ══════════════════════════════════════════════════════════════════════════

  bool get _tamamlandi => IlanDurumu.tamamlandiMi(widget.durum);

  Future<void> _durumuDegistir() async {
    final bool degisti;
    if (_tamamlandi) {
      _setLoading('durum');
      degisti = await IlanDurumAkisi.yenidenAc(widget.postId);
    } else {
      degisti = await IlanDurumAkisi.tamamla(
        context,
        postId: widget.postId,
        paylasimTuru: widget.paylasimTuru,
        kayipTuru: widget.kayipTuru,
        onaylandi: () => _setLoading('durum'),
      );
    }
    _setLoading(null);
    if (degisti && mounted) Navigator.pop(context, _Secim.durumDegisti);
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  SİL
  // ══════════════════════════════════════════════════════════════════════════

  Future<void> _deletePost() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => _DeleteConfirmDialog(postId: widget.postId),
    );
    if (confirmed != true || !mounted) return;

    _setLoading('delete');
    try {
      final ref  = _db.collection('Posts').doc(widget.postId);
      final snap = await ref.get().timeout(_zamanAsimi);
      final data = snap.data();

      if (data == null) {
        KampusToast.bilgi('Bu ilan zaten kaldırılmış', ikon: Icons.delete_outline_rounded);
        if (mounted) Navigator.pop(context, _Secim.silindi);
        return;
      }
      if (data['userId'] != _myUid) {
        KampusToast.uyari('Bu ilan sana ait değil', mesaj: 'Yalnızca kendi ilanlarını silebilirsin.');
        return;
      }

      // Önce kayıt silinir, medya ondan sonra temizlenir: silme yarıda
      // kalırsa ilan kırık fotoğraflarla akışta kalmasın.
      final silme = ref.delete();
      PostCacheService.instance.ilanDegisti(widget.postId);
      unawaited(silme.then(
        (_) => PostUploadService.instance.ilanMedyasiniSil(data),
        onError: (Object _) {},
      ));
      final ulasti = await _yaz(silme);

      HapticFeedback.mediumImpact();
      KampusToast.basari(
        'İlanın silindi',
        mesaj: ulasti
            ? 'Fotoğraf ve videolarıyla birlikte kaldırıldı.'
            : 'Bağlantın yavaş; silme işlemi internet gelince tamamlanacak.',
        ikon: Icons.delete_outline_rounded,
      );
      if (mounted) Navigator.pop(context, _Secim.silindi);
    } catch (e) {
      debugPrint('İlan silinemedi: $e');
      KampusToast.hata('İlan silinemedi', mesaj: _dostcaHata(e));
    } finally {
      _setLoading(null);
    }
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  ŞİKÂYET
  // ══════════════════════════════════════════════════════════════════════════

  Future<void> _reportPost() async {
    final uid = _myUid;
    if (uid == null) { _girisGerekli(); return; }

    final reportData = await showDialog<SikayetVerisi>(
      context: context,
      builder: (_) => const SikayetPenceresi(targetType: 'İlan'),
    );
    if (reportData == null || !mounted) return;

    _setLoading('report');
    try {
      if (await _dahaOnceBildirildi(uid)) {
        KampusToast.bilgi(
          'Bu ilanı zaten bildirmişsin',
          mesaj: 'Ekibimiz inceliyor; tekrar bildirmene gerek yok.',
          ikon: Icons.flag_rounded,
        );
      } else {
        final ulasti = await _yaz(_db.collection('Reports').add({
          'reportedPostId':  widget.postId,
          'reportedUserId':  widget.ownerId,
          'reporterUserId':  uid,
          'kategori':        widget.kategori ?? 'Bilinmiyor',
          'reason':          reportData.fullReason,
          'mainCategory':    reportData.mainCategory,
          'subCategory':     reportData.subCategory,
          'detail':          reportData.detail,
          'targetType':      'post',
          'timestamp':       FieldValue.serverTimestamp(),
          'status':          'Bekliyor',
        }));
        KampusToast.basari(
          'Bildirimin bize ulaştı',
          mesaj: ulasti
              ? 'Ekibimiz en kısa sürede inceleyecek. Kampüsü güvenli tuttuğun için teşekkürler.'
              : 'Bağlantın yavaş; bildirimin internet gelince otomatik iletilecek.',
          ikon: Icons.flag_rounded,
        );
      }
      if (mounted) Navigator.pop(context);
    } catch (e) {
      debugPrint('Şikâyet gönderilemedi: $e');
      KampusToast.hata('Bildirimin gönderilemedi', mesaj: _dostcaHata(e));
    } finally {
      _setLoading(null);
    }
  }

  /// Aynı kişinin aynı ilanı ikinci kez bildirmesini önler. Okuma izni yoksa
  /// ya da sorgu başarısız olursa bildirim yine de gönderilir: tekrar eden
  /// bir bildirim, hiç ulaşmayan bir bildirimden iyidir.
  Future<bool> _dahaOnceBildirildi(String uid) async {
    try {
      final onceki = await _db.collection('Reports')
          .where('reportedPostId', isEqualTo: widget.postId)
          .where('reporterUserId', isEqualTo: uid)
          .limit(1)
          .get()
          .timeout(const Duration(seconds: 6));
      return onceki.docs.isNotEmpty;
    } catch (e) {
      debugPrint('Önceki şikâyet kontrol edilemedi: $e');
      return false;
    }
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  ENGELLE
  // ══════════════════════════════════════════════════════════════════════════

  Future<void> _blockUser() async {
    final uid = _myUid;
    if (uid == null) { _girisGerekli(); return; }
    if (widget.ownerId.isEmpty) return;
    if (uid == widget.ownerId) {
      KampusToast.bilgi('Kendini engelleyemezsin');
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => const _BlockConfirmDialog(),
    );
    if (confirmed != true || !mounted) return;

    _setLoading('block');
    try {
      final ulasti = await _yaz(_db.collection('users').doc(uid)
          .collection('blockedUsers').doc(widget.ownerId)
          .set({
            'blockedUserId': widget.ownerId,
            'blockedAt':     FieldValue.serverTimestamp(),
            'source':        'post',
          }));

      HapticFeedback.mediumImpact();
      KampusToast.goster(
        baslik: 'Kullanıcı engellendi',
        mesaj: ulasti
            ? 'Artık ilanlarını ve mesajlarını görmeyeceksin. Engeli istediğin zaman ayarlardan kaldırabilirsin.'
            : 'Bağlantın yavaş; engel internet gelince tamamlanacak.',
        ikon: Icons.person_off_rounded,
      );
      if (mounted) Navigator.pop(context, _Secim.engellendi);
    } catch (e) {
      debugPrint('Engelleme başarısız: $e');
      KampusToast.hata('Kullanıcı engellenemedi', mesaj: _dostcaHata(e));
    } finally {
      _setLoading(null);
    }
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  BUILD
  // ══════════════════════════════════════════════════════════════════════════

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(0, 12, 0, MediaQuery.of(context).padding.bottom + 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Handle
          Center(child: Container(width: 40, height: 4,
            decoration: BoxDecoration(color: const Color(0xFFE2E8F0), borderRadius: BorderRadius.circular(2)))),
          const SizedBox(height: 16),

          // Başlık
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(children: [
              Container(width: 40, height: 40,
                decoration: BoxDecoration(color: AppColors.accentSoft, borderRadius: BorderRadius.circular(12)),
                child: const Icon(Icons.more_horiz_rounded, color: AppColors.accent, size: 22)),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Seçenekler', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Color(0xFF1E1B4B))),
                Text(widget.kategori ?? 'İlan', style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8))),
              ])),
            ]),
          ),
          const SizedBox(height: 12),
          const Divider(height: 1, color: Color(0xFFF1F5F9)),
          const SizedBox(height: 4),

          // İlan sahibi seçenekleri
          if (widget.isOwner) ...[
            if (_tamamlandi)
              _tile(icon: Icons.replay_rounded, label: 'Yeniden Yayına Al', sub: 'İlan tekrar akışta görünür',
                iconBg: AppColors.accentSoft, iconColor: AppColors.accent, onTap: _durumuDegistir, action: 'durum')
            else
              _tile(icon: Icons.check_circle_rounded,
                label: IlanMetinleri.tamamlaEylemi(widget.paylasimTuru, widget.kayipTuru),
                sub: 'Akıştan kalkar, profilinde rozetiyle kalır',
                iconBg: AppColors.successSoft, iconColor: const Color(0xFF047857), onTap: _durumuDegistir, action: 'durum'),
            _tile(icon: Icons.edit_rounded,   label: 'İlanı Düzenle', sub: 'Bilgileri güncelle',
              iconBg: AppColors.accentSoft, iconColor: AppColors.accent, onTap: _editPost, action: 'edit'),
            _tile(icon: Icons.delete_rounded, label: 'İlanı Sil',     sub: 'Bu işlem geri alınamaz',
              iconBg: AppColors.errorSoft, iconColor: AppColors.error, onTap: _deletePost, action: 'delete', destructive: true),
          ] else ...[
            _tile(icon: Icons.flag_rounded,       label: 'İlanı Şikâyet Et',     sub: 'Uygunsuz içerik bildir',
              iconBg: AppColors.errorSoft, iconColor: AppColors.error, onTap: _reportPost, action: 'report', destructive: true),
            _tile(icon: Icons.person_off_rounded, label: 'Kullanıcıyı Engelle', sub: 'Bir daha görmemek için',
              iconBg: const Color(0xFFFFF7ED), iconColor: AppColors.warning, onTap: _blockUser, action: 'block'),
          ],

          Padding(padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Divider(height: 20, color: Colors.grey.shade100)),

          _tile(icon: Icons.share_rounded, label: 'Paylaş',        sub: 'Arkadaşlarınla paylaş',
            iconBg: const Color(0xFFEFF6FF), iconColor: const Color(0xFF3B82F6), onTap: _sharePost, action: 'share'),
          _tile(icon: Icons.link_rounded,  label: 'Linki Kopyala', sub: 'Panoya kopyala',
            iconBg: const Color(0xFFF0FDF4), iconColor: AppColors.success, onTap: _copyLink, action: 'copy'),

          Padding(padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Divider(height: 20, color: Colors.grey.shade100)),

          _tile(icon: Icons.close_rounded, label: 'Kapat', sub: '',
            iconBg: AppColors.surfaceSecondary, iconColor: AppColors.textMuted,
            onTap: () => Navigator.pop(context), action: 'close'),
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
          Container(width: 44, height: 44,
            decoration: BoxDecoration(color: iconBg, borderRadius: BorderRadius.circular(13)),
            child: loading
                ? Padding(padding: const EdgeInsets.all(12), child: CircularProgressIndicator(strokeWidth: 2, color: iconColor))
                : Icon(icon, size: 22, color: iconColor)),
          const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700,
              color: destructive ? AppColors.error : const Color(0xFF1E1B4B))),
            if (sub.isNotEmpty)
              Text(sub, style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8))),
          ])),
          if (!loading)
            const Icon(Icons.chevron_right_rounded, size: 18, color: Color(0xFFCBD5E1)),
        ]),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  Onay ve Seçim Dialogları
// ─────────────────────────────────────────────────────────────────────────────

class _DeleteConfirmDialog extends StatelessWidget {
  const _DeleteConfirmDialog({required this.postId});
  final String postId;

  @override
  Widget build(BuildContext context) => _ConfirmDialog(
    icon: Icons.delete_rounded,
    iconBg: AppColors.errorSoft,
    iconColor: AppColors.error,
    title: 'İlanı Sil',
    message: 'Bu ilanı silmek istediğine emin misin?\nTüm fotoğraf ve videolar kalıcı olarak silinecek.',
    confirmLabel: 'Evet, Sil',
    confirmColor: AppColors.error,
  );
}

class _BlockConfirmDialog extends StatelessWidget {
  const _BlockConfirmDialog();

  @override
  Widget build(BuildContext context) => _ConfirmDialog(
    icon: Icons.person_off_rounded,
    iconBg: const Color(0xFFFFF7ED),
    iconColor: AppColors.warning,
    title: 'Kullanıcıyı Engelle',
    message: 'Bu kullanıcıyı engellersen ilanlarını ve mesajlarını göremezsin. Engeli istediğin zaman ayarlardan kaldırabilirsin.',
    confirmLabel: 'Engelle',
    confirmColor: AppColors.warning,
  );
}

class _ConfirmDialog extends StatelessWidget {
  const _ConfirmDialog({
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.title,
    required this.message,
    required this.confirmLabel,
    required this.confirmColor,
  });

  final IconData icon;
  final Color    iconBg, iconColor;
  final String   title, message, confirmLabel;
  final Color    confirmColor;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 60, height: 60,
            decoration: BoxDecoration(color: iconBg, shape: BoxShape.circle),
            child: Icon(icon, color: iconColor, size: 28)),
          const SizedBox(height: 16),
          Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Color(0xFF1E1B4B))),
          const SizedBox(height: 8),
          Text(message, textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, color: Color(0xFF64748B), height: 1.5)),
          const SizedBox(height: 24),
          Row(children: [
            Expanded(child: OutlinedButton(
              onPressed: () => Navigator.pop(context, false),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                side: const BorderSide(color: Color(0xFFE2E8F0)),
              ),
              child: const Text('Vazgeç', style: TextStyle(color: Color(0xFF64748B), fontWeight: FontWeight.w700)),
            )),
            const SizedBox(width: 12),
            Expanded(child: ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              style: ElevatedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                backgroundColor: confirmColor,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              child: Text(confirmLabel, style: const TextStyle(fontWeight: FontWeight.w800)),
            )),
          ]),
        ]),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  Çok Adımlı Şikayet Verisi
// ─────────────────────────────────────────────────────────────────────────────

class SikayetVerisi {
  const SikayetVerisi(this.mainCategory, this.subCategory, this.detail);
  final String mainCategory;
  final String subCategory;
  final String detail;
  String get fullReason => detail.isNotEmpty
      ? '$mainCategory › $subCategory: $detail'
      : '$mainCategory › $subCategory';
}

// ─────────────────────────────────────────────────────────────────────────────
//  Çok Adımlı Şikayet Dialog'u
// ─────────────────────────────────────────────────────────────────────────────

/// Çok adımlı şikâyet penceresi: sebep → ayrıntı → not. İlan menüsü ve
/// sohbet (kullanıcı şikâyeti) aynı pencereyi kullanır.
class SikayetPenceresi extends StatefulWidget {
  const SikayetPenceresi({super.key, this.targetType = 'İlan', this.kullanici = false});
  final String targetType;

  /// Kullanıcı şikâyeti mi (taciz, dolandırıcılık…), ilan şikâyeti mi?
  final bool kullanici;

  @override
  State<SikayetPenceresi> createState() => _SikayetPenceresiState();
}

class _SikayetPenceresiState extends State<SikayetPenceresi> {
  int     _step    = 0;
  String? _mainCat;
  String? _subCat;
  final   _detailCtrl = TextEditingController();

  List<({String label, IconData icon, List<String> subs})> get _categories =>
      widget.kullanici ? _kullaniciKategorileri : _ilanKategorileri;

  static const _kullaniciKategorileri = [
    (
      label: 'Taciz / Rahatsız Etme',
      icon : Icons.report_gmailerrorred_rounded,
      subs : ['Israrla mesaj atıyor', 'Tehdit ediyor', 'Cinsel içerikli mesaj'],
    ),
    (
      label: 'Dolandırıcılık',
      icon : Icons.gpp_bad_outlined,
      subs : ['Ön ödeme / kapora istedi', 'Para alıp iletişimi kesti', 'Sahte dekont / ödeme'],
    ),
    (
      label: 'Hakaret / Uygunsuz İçerik',
      icon : Icons.sentiment_very_dissatisfied_outlined,
      subs : ['Küfür veya hakaret', 'Nefret söylemi', 'Uygunsuz fotoğraf'],
    ),
    (
      label: 'Sahte Hesap',
      icon : Icons.person_off_outlined,
      subs : ['Başkası gibi davranıyor', 'Öğrenci değil', 'Bot / otomatik hesap'],
    ),
    (
      label: 'Spam / Reklam',
      icon : Icons.mark_email_unread_outlined,
      subs : ['İstenmeyen reklam', 'Aynı mesajı tekrar tekrar atıyor'],
    ),
    (
      label: 'Diğer',
      icon : Icons.more_horiz_rounded,
      subs : ['Yukarıdakilerden farklı bir sebep'],
    ),
  ];

  static const _ilanKategorileri = [
    (
      label: 'Spam / Reklam',
      icon : Icons.mark_email_unread_outlined,
      subs : ['Aynı ilan tekrarı', 'İzinsiz ticari reklam', 'Konu dışı içerik'],
    ),
    (
      label: 'Yanıltıcı Bilgi',
      icon : Icons.info_outline_rounded,
      subs : ['Yanlış ürün bilgisi', 'Sahte fotoğraf kullanımı', 'Fiyat yanıltması'],
    ),
    (
      label: 'Dolandırıcılık',
      icon : Icons.gpp_bad_outlined,
      subs : ['Ürün teslim edilmedi', 'Para alıp iletişim kesildi', 'Sahte / kötü ürün'],
    ),
    (
      label: 'Hakaret / Uygunsuz İçerik',
      icon : Icons.sentiment_very_dissatisfied_outlined,
      subs : ['Küfür veya hakaret', 'Nefret söylemi', 'Uygunsuz / cinsel içerik'],
    ),
    (
      label: 'Telif Hakkı İhlali',
      icon : Icons.copyright_outlined,
      subs : ['İzinsiz fotoğraf kullanımı', 'Marka ihlali', 'İçerik kopyalama'],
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
  void dispose() {
    _detailCtrl.dispose();
    super.dispose();
  }

  void _selectMain(String label) =>
      setState(() { _mainCat = label; _subCat = null; _step = 1; });

  void _selectSub(String label) =>
      setState(() { _subCat = label; _step = 2; });

  void _goBack() => setState(() => _step--);

  void _submit() => Navigator.pop(
    context,
    SikayetVerisi(_mainCat!, _subCat!, _detailCtrl.text.trim()),
  );

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.white,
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
    final subs   = [
      widget.kullanici ? 'Bu kullanıcı hakkında ne sorun var?' : 'Ne tür bir sorun var?',
      _mainCat ?? '',
      _subCat ?? '',
    ];
    return Row(children: [
      Container(
        width: 44, height: 44,
        decoration: BoxDecoration(
            color: AppColors.errorSoft,
            borderRadius: BorderRadius.circular(12)),
        child: const Icon(Icons.flag_rounded, color: AppColors.error, size: 22),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(titles[_step],
              style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF1E1B4B))),
          if (subs[_step].isNotEmpty)
            Text(subs[_step],
                style: const TextStyle(
                    fontSize: 11, color: Color(0xFF94A3B8)),
                maxLines: 1,
                overflow: TextOverflow.ellipsis),
        ]),
      ),
      if (_step > 0)
        IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 15),
          onPressed: _goBack,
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
          color: i <= _step ? AppColors.error : const Color(0xFFE2E8F0),
          borderRadius: BorderRadius.circular(3),
        ),
      );
    }));
  }

  Widget _buildStepContent() {
    switch (_step) {
      // ── Adım 1: Ana kategori ──────────────────────────────────────────────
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
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Row(children: [
                  Icon(cat.icon, size: 18, color: const Color(0xFF64748B)),
                  const SizedBox(width: 12),
                  Expanded(child: Text(cat.label,
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600,
                          color: Color(0xFF1E1B4B)))),
                  const Icon(Icons.chevron_right_rounded,
                      size: 17, color: Color(0xFFCBD5E1)),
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

      // ── Adım 2: Alt kategori ──────────────────────────────────────────────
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
                  color: sel ? AppColors.accentSoft : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                      color: sel ? AppColors.accent : const Color(0xFFE2E8F0),
                      width: sel ? 2 : 1),
                ),
                child: Row(children: [
                  Expanded(
                    child: Text(sub,
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: sel
                                ? AppColors.accent
                                : const Color(0xFF1E1B4B))),
                  ),
                  if (sel)
                    const Icon(Icons.check_circle_rounded,
                        size: 18, color: AppColors.accent),
                ]),
              ),
            );
          }).toList(),
        );

      // ── Adım 3: Açıklama + Gönder ─────────────────────────────────────────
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
                hintText:
                    'Durumu daha ayrıntılı anlatabilirsiniz... (isteğe bağlı)',
                hintStyle:
                    const TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
                filled: true,
                fillColor: const Color(0xFFF8FAFC),
                contentPadding: const EdgeInsets.all(14),
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide:
                        const BorderSide(color: AppColors.error, width: 2)),
              ),
            ),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(context, null),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                    side: const BorderSide(color: Color(0xFFE2E8F0)),
                  ),
                  child: const Text('İptal',
                      style: TextStyle(
                          color: Color(0xFF64748B),
                          fontWeight: FontWeight.w700)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton(
                  onPressed: _submit,
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    backgroundColor: AppColors.error,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                  ),
                  child: const Text('Şikâyet Et',
                      style: TextStyle(fontWeight: FontWeight.w800)),
                ),
              ),
            ]),
          ],
        );
    }
  }
}