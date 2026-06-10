import 'package:cached_network_image/cached_network_image.dart';
import 'package:erzurum_kampus/theme/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'Note.dart';

/// Not listesinde her notu temsil eden kart widget'ı.
class NoteCard extends StatelessWidget {
  final Note note;
  final VoidCallback onTap;
  final VoidCallback? onOptions;

  const NoteCard(
      {super.key,
      required this.note,
      required this.onTap,
      this.onOptions});

  // Ders adına göre deterministik gradient seçimi
  static const _gradients = [
    [Color(0xFF6366F1), Color(0xFF8B5CF6)],
    [Color(0xFF0EA5E9), Color(0xFF3B82F6)],
    [Color(0xFF10B981), Color(0xFF059669)],
    [Color(0xFFF59E0B), Color(0xFFEF4444)],
    [Color(0xFF8B5CF6), Color(0xFFEC4899)],
    [Color(0xFF06B6D4), Color(0xFF0EA5E9)],
    [Color(0xFFEF4444), Color(0xFFF97316)],
    [Color(0xFF64748B), Color(0xFF334155)],
    [Color(0xFF7C3AED), Color(0xFF2563EB)],
    [Color(0xFF059669), Color(0xFF0EA5E9)],
  ];

  List<Color> _gradientRenk(String ders) {
    final hash = ders.codeUnits.fold(0, (s, c) => s + c);
    return _gradients[hash % _gradients.length];
  }

  @override
  Widget build(BuildContext context) {
    final renkler = _gradientRenk(note.ders);
    final tarih = note.timestamp != null
        ? DateFormat('d MMM y', 'tr_TR').format(note.timestamp!)
        : '';

    return GestureDetector(
      onTap: onTap,
      child: Container(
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
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Üst Alan ──────────────────────────────────────────────────
              if (note.isMetin)
                _MetinBand(note: note, renkler: renkler)
              else
                _GradientBand(note: note, renkler: renkler),

              // ── İçerik ────────────────────────────────────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      note.baslik,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                        height: 1.3,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (note.universite.isNotEmpty ||
                        note.bolum.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        [
                          if (note.universite.isNotEmpty) note.universite,
                          if (note.bolum.isNotEmpty) note.bolum,
                        ].join(' • '),
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                    // Metin içerik önizlemesi
                    if (note.isMetin &&
                        note.icerik != null &&
                        note.icerik!.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        note.icerik!,
                        style: TextStyle(
                          // Görsel yoksa metin asıl içerik — büyük ve belirgin
                          fontSize: note.resimler.isEmpty ? 15 : 13,
                          color: note.resimler.isEmpty
                              ? AppColors.textPrimary
                              : AppColors.textSecondary,
                          height: 1.55,
                          fontWeight: note.resimler.isEmpty
                              ? FontWeight.w400
                              : FontWeight.w400,
                        ),
                        maxLines: note.resimler.isEmpty ? 7 : 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                    const SizedBox(height: 12),

                    // ── Alt Bilgi Satırı ──────────────────────────────────
                    Row(
                      children: [
                        _UserAvatar(photoUrl: note.userPhotoUrl, size: 22),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            note.userAd,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textSecondary,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (tarih.isNotEmpty)
                          Text(
                            tarih,
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.textMuted,
                            ),
                          ),
                        const SizedBox(width: 12),
                        // Değerlendirme puanı (varsa)
                        if (!note.isFree && note.degerlendirmeSayisi > 0) ...[
                          const Icon(Icons.star_rounded,
                              size: 13, color: Color(0xFFF59E0B)),
                          const SizedBox(width: 2),
                          Text(
                            note.degerlendirmeOrt.toStringAsFixed(1),
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF92400E),
                            ),
                          ),
                          const SizedBox(width: 10),
                        ],
                        // İndirme sayısı — sadece PDF notlarda
                        if (!note.isMetin) ...[
                          const Icon(Icons.download_rounded,
                              size: 14, color: AppColors.textMuted),
                          const SizedBox(width: 3),
                          Text(
                            '${note.indirmeSayisi}',
                            style: const TextStyle(
                                fontSize: 12, color: AppColors.textMuted),
                          ),
                          const SizedBox(width: 10),
                        ],
                        const Icon(Icons.favorite_rounded,
                            size: 14, color: AppColors.textMuted),
                        const SizedBox(width: 3),
                        Text(
                          '${note.begeniSayisi}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textMuted,
                          ),
                        ),
                        if (onOptions != null) ...[
                          const SizedBox(width: 6),
                          GestureDetector(
                            onTap: onOptions,
                            behavior: HitTestBehavior.opaque,
                            child: const Padding(
                              padding: EdgeInsets.all(4),
                              child: Icon(
                                Icons.more_vert_rounded,
                                size: 18,
                                color: AppColors.textMuted,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Metin Notu Üst Bandı (Instagram stili) ────────────────────────────────────

class _MetinBand extends StatelessWidget {
  final Note note;
  final List<Color> renkler;
  const _MetinBand({required this.note, required this.renkler});

  @override
  Widget build(BuildContext context) {
    final resimler = note.resimler;

    if (resimler.isEmpty) {
      // Görsel yok → ağır gradient band olmadan sadece ince ders chip + badge
      return Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
        child: Row(
          children: [
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: renkler[0].withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.edit_note_rounded,
                      size: 12, color: renkler[0]),
                  const SizedBox(width: 4),
                  Text(
                    note.ders,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: renkler[0],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const Spacer(),
            _TurBadge(isFree: note.isFree, fiyat: note.fiyat),
          ],
        ),
      );
    }

    // Ücretli not + birden fazla görsel → sadece ilk görsel + kilit rozeti
    if (!note.isFree && resimler.length > 1) {
      return Stack(
        children: [
          CachedNetworkImage(
            imageUrl     : resimler[0],
            memCacheWidth: 800,
            height: 200,
            width: double.infinity,
            fit: BoxFit.cover,
            placeholder: (_, __) => Container(
              height: 200,
              color: AppColors.surfaceSecondary,
            ),
            errorWidget: (_, __, ___) => _GradientBox(renkler: renkler),
          ),
          // Kilit rozeti
          Positioned(
            top: 10,
            right: 10,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.72),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.lock_rounded,
                      color: Colors.white, size: 11),
                  const SizedBox(width: 4),
                  Text(
                    '+${resimler.length - 1} kilitli',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Alt gradient + ders + fiyat
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.6),
                  ],
                ),
              ),
              child: Row(
                children: [
                  const Icon(Icons.edit_note_rounded,
                      size: 13, color: Colors.white70),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      note.ders,
                      style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Colors.white),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  _TurBadge(isFree: note.isFree, fiyat: note.fiyat),
                ],
              ),
            ),
          ),
        ],
      );
    }

    if (resimler.length == 1) {
      // Tek görsel → tam genişlik
      return Stack(
        children: [
          CachedNetworkImage(
            imageUrl     : resimler[0],
            memCacheWidth: 800,
            height: 200,
            width: double.infinity,
            fit: BoxFit.cover,
            placeholder: (_, __) => Container(
              height: 200,
              color: AppColors.surfaceSecondary,
              child: const Center(
                child: CircularProgressIndicator(
                    color: AppColors.accent, strokeWidth: 2),
              ),
            ),
            errorWidget: (_, __, ___) => _GradientBox(renkler: renkler),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.55)
                  ],
                ),
              ),
              child: Row(
                children: [
                  const Icon(Icons.edit_note_rounded,
                      size: 13, color: Colors.white70),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      note.ders,
                      style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Colors.white),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  _TurBadge(isFree: note.isFree, fiyat: note.fiyat),
                ],
              ),
            ),
          ),
        ],
      );
    }

    // 2-4 görsel → grid
    return _ImageGrid(resimler: resimler, renkler: renkler, note: note);
  }
}

// ── Görsel Grid (2-4 görsel) ──────────────────────────────────────────────────

class _ImageGrid extends StatelessWidget {
  final List<String> resimler;
  final List<Color> renkler;
  final Note note;
  const _ImageGrid(
      {required this.resimler, required this.renkler, required this.note});

  @override
  Widget build(BuildContext context) {
    final count = resimler.length.clamp(1, 4);
    const h = 180.0;

    Widget imgTile(int i) => CachedNetworkImage(
          imageUrl     : resimler[i],
          memCacheWidth: 400, // grid tile yarım ekran genişliği
          fit: BoxFit.cover,
          placeholder: (_, __) =>
              Container(color: AppColors.surfaceSecondary),
          errorWidget: (_, __, ___) => _GradientBox(renkler: renkler),
        );

    if (count == 2) {
      return SizedBox(
        height: h,
        child: Row(children: [
          Expanded(child: imgTile(0)),
          const SizedBox(width: 2),
          Expanded(child: imgTile(1)),
        ]),
      );
    }

    if (count == 3) {
      return SizedBox(
        height: h,
        child: Row(children: [
          Expanded(flex: 2, child: imgTile(0)),
          const SizedBox(width: 2),
          Expanded(
            child: Column(children: [
              Expanded(child: imgTile(1)),
              const SizedBox(height: 2),
              Expanded(child: imgTile(2)),
            ]),
          ),
        ]),
      );
    }

    // 4 görsel → 2×2 grid
    return SizedBox(
      height: h,
      child: Column(children: [
        Expanded(
          child: Row(children: [
            Expanded(child: imgTile(0)),
            const SizedBox(width: 2),
            Expanded(child: imgTile(1)),
          ]),
        ),
        const SizedBox(height: 2),
        Expanded(
          child: Row(children: [
            Expanded(child: imgTile(2)),
            const SizedBox(width: 2),
            Expanded(
              child: Stack(fit: StackFit.expand, children: [
                imgTile(3),
                if (resimler.length > 4)
                  Container(
                    color: Colors.black45,
                    child: Center(
                      child: Text(
                        '+${resimler.length - 4}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
              ]),
            ),
          ]),
        ),
      ]),
    );
  }
}

// ── PDF Notu Üst Bandı (mevcut) ───────────────────────────────────────────────

class _GradientBand extends StatelessWidget {
  final Note note;
  final List<Color> renkler;

  const _GradientBand({required this.note, required this.renkler});

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        if (note.kapakResmiUrl != null)
          SizedBox(
            height: 80,
            width: double.infinity,
            child: CachedNetworkImage(
              imageUrl     : note.kapakResmiUrl!,
              memCacheWidth: 800,
              fit: BoxFit.cover,
              errorWidget: (_, __, ___) => _GradientBox(renkler: renkler),
              placeholder: (_, __) => _GradientBox(renkler: renkler),
            ),
          )
        else
          _GradientBox(renkler: renkler),
        Positioned.fill(
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.transparent,
                  Colors.black.withValues(alpha: 0.45),
                ],
              ),
            ),
          ),
        ),
        Positioned(
          left: 12,
          bottom: 10,
          right: 12,
          child: Row(
            children: [
              const Icon(Icons.menu_book_rounded,
                  size: 14, color: Colors.white70),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  note.ders,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                    shadows: [
                      Shadow(color: Colors.black45, blurRadius: 4)
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              _TurBadge(isFree: note.isFree, fiyat: note.fiyat),
            ],
          ),
        ),
      ],
    );
  }
}

class _GradientBox extends StatelessWidget {
  final List<Color> renkler;
  const _GradientBox({required this.renkler});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 80,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: renkler,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: const Center(
        child: Icon(Icons.description_rounded,
            size: 36, color: Colors.white24),
      ),
    );
  }
}

class _TurBadge extends StatelessWidget {
  final bool isFree;
  final double? fiyat;
  const _TurBadge({required this.isFree, this.fiyat});

  @override
  Widget build(BuildContext context) {
    if (isFree) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: const Color(0xFF10B981),
          borderRadius: BorderRadius.circular(20),
        ),
        child: const Text(
          'Ücretsiz',
          style: TextStyle(
            color: Colors.white,
            fontSize: 10,
            fontWeight: FontWeight.w700,
          ),
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xFFF59E0B),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        fiyat != null ? '${fiyat!.toStringAsFixed(0)} ₺' : 'Satışta',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 10,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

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
