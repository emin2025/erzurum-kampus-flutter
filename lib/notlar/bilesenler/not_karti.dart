import 'package:erzurum_kampus/theme/app_colors.dart';
import 'package:erzurum_kampus/widgets/kisi_avatari.dart';
import 'package:flutter/material.dart';

import '../ders_notu.dart';
import 'not_ortak.dart';

/// Listelerdeki not kartı: solda kapak, sağda başlık, ders, fiyat ve sayılar.
class NotKarti extends StatefulWidget {
  const NotKarti({
    super.key,
    required this.not,
    required this.onTap,
    this.benimUid,
    this.sahipGorunumu = false,
  });

  final DersNotu not;
  final VoidCallback onTap;
  final String? benimUid;

  /// "Paylaştıklarım" listesi: satıcı bilgisi yerine bekleyen talep ve satış.
  final bool sahipGorunumu;

  @override
  State<NotKarti> createState() => _NotKartiState();
}

class _NotKartiState extends State<NotKarti> {
  bool _basili = false;

  @override
  Widget build(BuildContext context) {
    final n = widget.not;
    final benim = n.sahibi(widget.benimUid);
    final sayfa = n.fotografli ? n.fotografSayisi : n.sayfaSayisi;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: AnimatedScale(
        scale: _basili ? 0.985 : 1,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        child: Material(
          color: context.kcSurf,
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            onTap: widget.onTap,
            onHighlightChanged: (b) => setState(() => _basili = b),
            borderRadius: BorderRadius.circular(18),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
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
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 84,
                      height: 112,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Hero(
                            tag: 'not-kapak-${n.id}',
                            child: NotKapagi(not: n, yaricap: 12, kucuk: true),
                          ),
                          Positioned(
                            left: 6,
                            bottom: 6,
                            child: _KapakEtiketi(
                              ikon: n.fotografli
                                  ? Icons.photo_library_rounded
                                  : Icons.picture_as_pdf_rounded,
                              metin: sayfa > 0 ? '$sayfa sf' : n.tur.etiket,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (benim && !widget.sahipGorunumu || !n.yayinda)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 4),
                              child: _UstEtiket(yayinda: n.yayinda),
                            ),
                          Text(
                            n.baslik.isEmpty ? 'Başlıksız not' : n.baslik,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                              color: context.kcText,
                              height: 1.3,
                              letterSpacing: -0.1,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            NotBicim.dersSatiri(n),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: context.kcSub,
                            ),
                          ),
                          const SizedBox(height: 6),
                          const Spacer(),
                          Row(
                            children: [
                              Expanded(
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: NotFiyatRozeti(not: n),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              if (n.degerlendirmeSayisi > 0) ...[
                                const Icon(
                                  Icons.star_rounded,
                                  size: 15,
                                  color: NotRenkleri.yildiz,
                                ),
                                const SizedBox(width: 2),
                                _Sayi(NotBicim.puan(n.degerlendirmeOrt)),
                                const SizedBox(width: 10),
                              ],
                              Icon(
                                Icons.favorite_rounded,
                                size: 14,
                                color: context.kcMuted,
                              ),
                              const SizedBox(width: 3),
                              _Sayi(NotBicim.sayi(n.begeniSayisi)),
                            ],
                          ),
                          const SizedBox(height: 8),
                          if (widget.sahipGorunumu)
                            _SahipSatiri(not: n)
                          else
                            Row(
                              children: [
                                KisiAvatari(
                                  ad: n.userAd,
                                  url: n.userPhotoUrl,
                                  boyut: 20,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    n.userAd.isEmpty
                                        ? 'Kampüs öğrencisi'
                                        : n.userAd,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: context.kcSub,
                                    ),
                                  ),
                                ),
                                Text(
                                  NotBicim.zaman(n.timestamp),
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: context.kcMuted,
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Sayi extends StatelessWidget {
  const _Sayi(this.metin);
  final String metin;

  @override
  Widget build(BuildContext context) => Text(
    metin,
    style: TextStyle(
      fontSize: 12.5,
      fontWeight: FontWeight.w600,
      color: context.kcSub,
      fontFeatures: const [FontFeature.tabularFigures()],
    ),
  );
}

class _KapakEtiketi extends StatelessWidget {
  const _KapakEtiketi({required this.ikon, required this.metin});
  final IconData ikon;
  final String metin;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(ikon, size: 11, color: Colors.white),
          const SizedBox(width: 3),
          Text(
            metin,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _UstEtiket extends StatelessWidget {
  const _UstEtiket({required this.yayinda});
  final bool yayinda;

  @override
  Widget build(BuildContext context) {
    return Text(
      yayinda ? 'SENİN NOTUN' : 'YAYINDA DEĞİL',
      style: TextStyle(
        fontSize: 10.5,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.6,
        color: yayinda ? context.kcVurgu : context.kcSub,
      ),
    );
  }
}

class _SahipSatiri extends StatelessWidget {
  const _SahipSatiri({required this.not});
  final DersNotu not;

  @override
  Widget build(BuildContext context) {
    final parcalar = <Widget>[];
    if (not.satilik && not.talepSayisi > 0) {
      parcalar.add(
        NotRozeti(
          metin: '${not.talepSayisi} bekleyen talep',
          renk: context.isDark
              ? const Color(0xFFFCD34D)
              : const Color(0xFFB45309),
          zemin: context.isDark
              ? const Color(0xFF3A2A0A)
              : AppColors.warningSoft,
          ikon: Icons.mark_email_unread_rounded,
        ),
      );
    }
    final ozet = not.satilik
        ? '${not.satisSayisi} satış'
        : '${NotBicim.sayi(not.indirmeSayisi)} açılma';
    return Row(
      children: [
        ...parcalar,
        if (parcalar.isNotEmpty) const SizedBox(width: 8),
        Expanded(
          child: Text(
            ozet,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: parcalar.isEmpty ? TextAlign.start : TextAlign.end,
            style: TextStyle(
              fontSize: 12,
              color: context.kcSub,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}
