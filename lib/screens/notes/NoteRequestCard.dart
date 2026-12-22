import 'package:erzurum_kampus/core/zaman.dart';
import 'package:erzurum_kampus/notlar/bilesenler/not_ortak.dart';
import 'package:erzurum_kampus/theme/app_colors.dart';
import 'package:erzurum_kampus/widgets/kisi_avatari.dart';
import 'package:flutter/material.dart';

import 'NoteRequestModel.dart';

/// Sınav tipinin rengi; isteğin rozetinde ve formdaki seçimde aynı.
Color sinavRengi(String tip) => switch (tip) {
      'Vize' => const Color(0xFF4F46E5),
      'Final' => const Color(0xFFDC2626),
      'Büt' => const Color(0xFFB45309),
      'Quiz' => const Color(0xFF047857),
      _ => const Color(0xFF475569),
    };

/// Not isteği kartı: ders, ayrıntılar, isteyen kişi ve yapılabilecek işlem.
class NoteRequestCard extends StatelessWidget {
  const NoteRequestCard({
    super.key,
    required this.request,
    this.benim = false,
    this.onKarsila,
    this.onMesaj,
    this.onSil,
    this.onNotuAc,
    this.onProfil,
  });

  final NoteRequest request;

  /// Kendi isteğim: "Bende var" yerine silme düğmesi görünür.
  final bool benim;
  final VoidCallback? onKarsila;
  final VoidCallback? onMesaj;
  final VoidCallback? onSil;
  final VoidCallback? onNotuAc;
  final VoidCallback? onProfil;

  @override
  Widget build(BuildContext context) {
    final r = request;
    final ayrintilar = [
      if (r.bolum.isNotEmpty) (Icons.school_rounded, r.bolum),
      if (r.fakulte.isNotEmpty) (Icons.account_balance_rounded, r.fakulte),
      if (r.donem.isNotEmpty) (Icons.event_note_rounded, r.donem),
    ];

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.kcSurf,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: context.isDark
              ? Colors.white.withValues(alpha: 0.06)
              : AppColors.border,
        ),
        boxShadow: [
          BoxShadow(
            color: context.kcShadow,
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  r.dersAdi.isEmpty ? 'Ders notu' : r.dersAdi,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
                    height: 1.3,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.2,
                    color: context.kcText,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              _SinavRozeti(r.sinavTipi),
            ],
          ),
          if (ayrintilar.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final (ikon, metin) in ayrintilar) _Ayrinti(ikon, metin),
              ],
            ),
          ],
          if (r.aciklama.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              r.aciklama,
              maxLines: 5,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 14, height: 1.5, color: context.kcSub),
            ),
          ],
          if (r.isKarsilandi) ...[
            const SizedBox(height: 12),
            _KarsilayanNot(istek: r, onTap: onNotuAc),
          ],
          const SizedBox(height: 12),
          Divider(height: 1, color: context.kcBord.withValues(alpha: 0.6)),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(child: _isteyen(context)),
              if (benim && onSil != null)
                IconButton(
                  tooltip: 'İsteği sil',
                  onPressed: onSil,
                  icon: Icon(Icons.delete_outline_rounded,
                      size: 21, color: context.kcHata),
                )
              else if (!benim && !r.isKarsilandi) ...[
                if (onMesaj != null)
                  IconButton(
                    tooltip: 'Mesaj yaz',
                    onPressed: onMesaj,
                    icon: Icon(Icons.chat_bubble_outline_rounded,
                        size: 20, color: context.kcSub),
                  ),
                if (onKarsila != null)
                  FilledButton.icon(
                    onPressed: onKarsila,
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF4F46E5),
                      foregroundColor: Colors.white,
                      minimumSize: const Size(0, 42),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const Icon(Icons.upload_rounded, size: 18),
                    label: const Text(
                      'Bende var',
                      style: TextStyle(
                          fontSize: 13.5, fontWeight: FontWeight.w700),
                    ),
                  ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _isteyen(BuildContext context) {
    final r = request;
    final ad = r.userAd.isEmpty ? 'Kampüs öğrencisi' : r.userAd;
    return InkWell(
      onTap: benim ? null : onProfil,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            KisiAvatari(url: r.userPhotoUrl, ad: ad, boyut: 32),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    benim ? 'Senin isteğin' : ad,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: context.kcText,
                    ),
                  ),
                  Text(
                    benim && !r.isKarsilandi
                        ? '${Zaman.once(r.timestamp)} · bekliyor'
                        : Zaman.once(r.timestamp),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: context.kcMuted),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SinavRozeti extends StatelessWidget {
  const _SinavRozeti(this.tip);
  final String tip;

  @override
  Widget build(BuildContext context) {
    final renk = sinavRengi(tip);
    return NotRozeti(
      metin: tip,
      // Karanlıkta koyu renkli yazı okunmaz: aynı rengin açığı kullanılır.
      renk: context.isDark ? Color.lerp(renk, Colors.white, 0.6)! : renk,
      zemin: renk.withValues(alpha: context.isDark ? 0.3 : 0.1),
      buyuk: true,
    );
  }
}

class _Ayrinti extends StatelessWidget {
  const _Ayrinti(this.ikon, this.metin);
  final IconData ikon;
  final String metin;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: context.kcAlan,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(ikon, size: 13, color: context.kcMuted),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                metin,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: context.kcSub,
                ),
              ),
            ),
          ],
        ),
      );
}

/// Karşılanan istekte: gelen notun adı, fiyatı ve "Notu aç".
class _KarsilayanNot extends StatelessWidget {
  const _KarsilayanNot({required this.istek, required this.onTap});
  final NoteRequest istek;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final satilik = istek.karsilayanPaylasimTuru == 'satis';
    final renk = satilik
        ? NotRenkleri.satilikYazi(context)
        : NotRenkleri.ucretsizYazi(context);
    final zemin = satilik
        ? NotRenkleri.satilikZemin(context)
        : NotRenkleri.ucretsizZemin(context);
    final ucret = !satilik
        ? 'Ücretsiz'
        : istek.karsilayanFiyat == null
            ? 'Satılık'
            : NotBicim.fiyat(istek.karsilayanFiyat);

    return Material(
      color: zemin,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 11, 8, 11),
          child: Row(
            children: [
              Icon(Icons.check_circle_rounded, size: 21, color: renk),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      istek.karsilayanBaslik ?? 'Not paylaşıldı',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        height: 1.3,
                        fontWeight: FontWeight.w700,
                        color: context.kcText,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$ucret · Notu aç',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: renk,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: renk),
            ],
          ),
        ),
      ),
    );
  }
}
