import 'package:cached_network_image/cached_network_image.dart';
import 'package:erzurum_kampus/theme/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'NoteRequestModel.dart';

class NoteRequestCard extends StatelessWidget {
  final NoteRequest request;
  final String? currentUserId;
  final VoidCallback? onKarsilaTap;     // null → "Bende Var / Yükle" gizli
  final VoidCallback? onSilTap;         // null → silme gizli
  final VoidCallback? onNotGoruntuleTap; // null → not görüntüleme gizli

  const NoteRequestCard({
    super.key,
    required this.request,
    this.currentUserId,
    this.onKarsilaTap,
    this.onSilTap,
    this.onNotGoruntuleTap,
  });

  static const _sinavRenkleri = {
    'Vize':  Color(0xFF6366F1),
    'Final': Color(0xFFEF4444),
    'Büt':   Color(0xFFF59E0B),
    'Quiz':  Color(0xFF10B981),
    'Genel': Color(0xFF64748B),
  };

  @override
  Widget build(BuildContext context) {
    final isOwner = currentUserId != null && currentUserId == request.userId;
    final tarih = request.timestamp != null
        ? DateFormat('d MMM y', 'tr_TR').format(request.timestamp!)
        : '';
    final sinavRenk =
        _sinavRenkleri[request.sinavTipi] ?? AppColors.textSecondary;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: AppColors.shadowMedium,
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Üst Renkli Şerit ────────────────────────────────────────────
          Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: sinavRenk.withValues(alpha: 0.08),
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(18)),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: sinavRenk,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    request.sinavTipi,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    request.dersAdi,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                _DurumBadge(isKarsilandi: request.isKarsilandi),
              ],
            ),
          ),

          // ── İçerik ──────────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Bölüm / Fakülte / Dönem
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    if (request.bolum.isNotEmpty)
                      _InfoChip(
                          icon: Icons.school_rounded,
                          text: request.bolum),
                    if (request.fakulte.isNotEmpty)
                      _InfoChip(
                          icon: Icons.account_balance_rounded,
                          text: request.fakulte),
                    _InfoChip(
                        icon: Icons.calendar_today_rounded,
                        text: request.donem),
                  ],
                ),

                // Açıklama
                if (request.aciklama.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    request.aciklama,
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.textSecondary,
                      height: 1.45,
                    ),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),

          // ── Karşılanan Not Bölümü ────────────────────────────────────────
          if (request.isKarsilandi && request.karsilayanNoteId != null)
            _KarsilananNotBolumu(
              baslik: request.karsilayanBaslik,
              paylasimTuru: request.karsilayanPaylasimTuru,
              fiyat: request.karsilayanFiyat,
              onGoruntuleTap: onNotGoruntuleTap,
            ),

          // ── Alt Satır ────────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Divider(height: 1, color: AppColors.border),
                const SizedBox(height: 10),
                Row(
                  children: [
                    _UserAvatar(
                        photoUrl: request.userPhotoUrl, size: 28),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            request.userAd,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (tarih.isNotEmpty)
                            Text(
                              tarih,
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppColors.textMuted,
                              ),
                            ),
                        ],
                      ),
                    ),

                    // Sahibi → Sil butonu
                    if (isOwner && onSilTap != null)
                      IconButton(
                        onPressed: onSilTap,
                        icon: const Icon(Icons.delete_outline_rounded,
                            size: 18, color: AppColors.error),
                        tooltip: 'Talebi Sil',
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                      ),

                    // Diğer kullanıcı + bekliyor → "Bende Var / Yükle"
                    if (!isOwner &&
                        !request.isKarsilandi &&
                        onKarsilaTap != null) ...[
                      const SizedBox(width: 8),
                      _KarislaButton(onTap: onKarsilaTap!),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Karşılanan Not Bölümü ─────────────────────────────────────────────────────

class _KarsilananNotBolumu extends StatelessWidget {
  final String? baslik;
  final String? paylasimTuru;
  final double? fiyat;
  final VoidCallback? onGoruntuleTap;

  const _KarsilananNotBolumu({
    this.baslik,
    this.paylasimTuru,
    this.fiyat,
    this.onGoruntuleTap,
  });

  bool get _isUcretsiz => paylasimTuru == null || paylasimTuru == 'bagis';

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 8, 14, 0),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _isUcretsiz
            ? const Color(0xFFECFDF5)
            : const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: _isUcretsiz
              ? const Color(0xFF10B981).withValues(alpha: 0.35)
              : const Color(0xFFF59E0B).withValues(alpha: 0.35),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Başlık satırı
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: _isUcretsiz
                      ? const Color(0xFF10B981)
                      : const Color(0xFFF59E0B),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  _isUcretsiz
                      ? Icons.check_rounded
                      : Icons.sell_rounded,
                  color: Colors.white,
                  size: 12,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Not Paylaşıldı!',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: _isUcretsiz
                        ? const Color(0xFF065F46)
                        : const Color(0xFF92400E),
                  ),
                ),
              ),
              // Ücretsiz / Ücretli rozeti
              _PaylasimRozeti(isUcretsiz: _isUcretsiz, fiyat: fiyat),
            ],
          ),

          // Not başlığı
          if (baslik != null && baslik!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              baslik!,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: _isUcretsiz
                    ? const Color(0xFF065F46)
                    : const Color(0xFF92400E),
                height: 1.3,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],

          const SizedBox(height: 10),

          // Görüntüle butonu
          SizedBox(
            width: double.infinity,
            height: 38,
            child: ElevatedButton.icon(
              onPressed: onGoruntuleTap,
              style: ElevatedButton.styleFrom(
                backgroundColor: _isUcretsiz
                    ? const Color(0xFF10B981)
                    : const Color(0xFFF59E0B),
                foregroundColor: Colors.white,
                disabledBackgroundColor: AppColors.border,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 12),
              ),
              icon: Icon(
                _isUcretsiz
                    ? Icons.open_in_new_rounded
                    : Icons.visibility_rounded,
                size: 16,
              ),
              label: Text(
                _isUcretsiz
                    ? 'Notu Görüntüle (Ücretsiz)'
                    : 'Notu İncele${fiyat != null ? ' • ${fiyat!.toStringAsFixed(0)} ₺' : ''}',
                style: const TextStyle(
                    fontSize: 12, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Paylaşım Rozeti ───────────────────────────────────────────────────────────

class _PaylasimRozeti extends StatelessWidget {
  final bool isUcretsiz;
  final double? fiyat;
  const _PaylasimRozeti({required this.isUcretsiz, this.fiyat});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: isUcretsiz
            ? const Color(0xFF10B981)
            : const Color(0xFFF59E0B),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isUcretsiz
                ? Icons.volunteer_activism_rounded
                : Icons.sell_rounded,
            size: 10,
            color: Colors.white,
          ),
          const SizedBox(width: 3),
          Text(
            isUcretsiz
                ? 'Ücretsiz'
                : (fiyat != null
                    ? '${fiyat!.toStringAsFixed(0)} ₺'
                    : 'Ücretli'),
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Durum Badge ───────────────────────────────────────────────────────────────

class _DurumBadge extends StatelessWidget {
  final bool isKarsilandi;
  const _DurumBadge({required this.isKarsilandi});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: isKarsilandi
            ? AppColors.success.withValues(alpha: 0.12)
            : AppColors.warning.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isKarsilandi
                ? Icons.check_circle_rounded
                : Icons.hourglass_empty_rounded,
            size: 12,
            color: isKarsilandi ? AppColors.success : AppColors.warning,
          ),
          const SizedBox(width: 4),
          Text(
            isKarsilandi ? 'Karşılandı' : 'Bekliyor',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: isKarsilandi ? AppColors.success : AppColors.warning,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Info Chip ─────────────────────────────────────────────────────────────────

class _InfoChip extends StatelessWidget {
  final IconData icon;
  final String text;
  const _InfoChip({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.surfaceSecondary,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: AppColors.textMuted),
          const SizedBox(width: 4),
          Text(
            text,
            style: const TextStyle(
              fontSize: 11,
              color: AppColors.textSecondary,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Karşıla Butonu ────────────────────────────────────────────────────────────

class _KarislaButton extends StatelessWidget {
  final VoidCallback onTap;
  const _KarislaButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: AppColors.accent,
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.upload_rounded, size: 14, color: Colors.white),
            SizedBox(width: 5),
            Text(
              'Bende Var / Yükle',
              style: TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── User Avatar ───────────────────────────────────────────────────────────────

class _UserAvatar extends StatelessWidget {
  final String photoUrl;
  final double size;
  const _UserAvatar({required this.photoUrl, required this.size});

  @override
  Widget build(BuildContext context) {
    return CircleAvatar(
      radius: size / 2,
      backgroundColor: AppColors.accentSoft,
      backgroundImage: photoUrl.isNotEmpty
          ? CachedNetworkImageProvider(photoUrl)
          : null,
      child: photoUrl.isEmpty
          ? Icon(Icons.person_rounded,
              size: size * 0.6, color: AppColors.accent)
          : null,
    );
  }
}
