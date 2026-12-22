import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/app_colors.dart';
import 'mesaj_balonu.dart';
import 'sohbet_modeli.dart';
import 'sohbet_renkleri.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  Yazma alanı: fotoğraf, metin, gönder; üstünde yanıt ve ilan şeritleri
// ─────────────────────────────────────────────────────────────────────────────

class SohbetGirisi extends StatelessWidget {
  const SohbetGirisi({
    super.key,
    required this.metin,
    required this.odak,
    required this.gonderilebilir,
    required this.onGonder,
    required this.onFotograf,
  });

  final TextEditingController metin;
  final FocusNode odak;

  /// Yalnızca gönder düğmesi bunu dinler: her harfte bütün ekran yenilenmez.
  final ValueListenable<bool> gonderilebilir;
  final VoidCallback onGonder;
  final VoidCallback onFotograf;

  /// Firestore belgesine rahatça sığan, uzun bir mesaj için fazlasıyla yeten sınır.
  static const enUzunMesaj = 4000;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        IconButton(
          onPressed: onFotograf,
          tooltip: 'Fotoğraf gönder',
          style: IconButton.styleFrom(
            minimumSize: const Size(46, 46),
            foregroundColor: context.kcSub,
            backgroundColor: context.kcAlan,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          icon: const Icon(Icons.photo_camera_outlined, size: 22),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: TextField(
            controller: metin,
            focusNode: odak,
            minLines: 1,
            maxLines: 5,
            keyboardType: TextInputType.multiline,
            textInputAction: TextInputAction.newline,
            textCapitalization: TextCapitalization.sentences,
            inputFormatters: [LengthLimitingTextInputFormatter(enUzunMesaj)],
            style: TextStyle(fontSize: 15, height: 1.35, color: context.kcText),
            decoration: InputDecoration(
              hintText: 'Mesaj yaz…',
              hintStyle: TextStyle(color: context.kcMuted, fontSize: 15),
              isDense: true,
              filled: true,
              fillColor: context.kcAlan,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 13,
              ),
              border: _kenar(Colors.transparent),
              enabledBorder: _kenar(Colors.transparent),
              focusedBorder: _kenar(context.sohbetVurgu.withValues(alpha: 0.5)),
            ),
          ),
        ),
        const SizedBox(width: 8),
        ValueListenableBuilder<bool>(
          valueListenable: gonderilebilir,
          builder: (context, etkin, _) =>
              _GonderDugmesi(etkin: etkin, onTap: onGonder),
        ),
      ],
    );
  }

  static OutlineInputBorder _kenar(Color renk) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(23),
    borderSide: BorderSide(color: renk),
  );
}

class _GonderDugmesi extends StatefulWidget {
  const _GonderDugmesi({required this.etkin, required this.onTap});

  final bool etkin;
  final VoidCallback onTap;

  @override
  State<_GonderDugmesi> createState() => _GonderDugmesiState();
}

class _GonderDugmesiState extends State<_GonderDugmesi> {
  bool _basili = false;

  void _bas(bool b) {
    if (_basili != b) setState(() => _basili = b);
  }

  @override
  Widget build(BuildContext context) {
    final etkin = widget.etkin;
    return Semantics(
      button: true,
      enabled: etkin,
      label: 'Gönder',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: etkin ? widget.onTap : null,
        onTapDown: etkin ? (_) => _bas(true) : null,
        onTapUp: (_) => _bas(false),
        onTapCancel: () => _bas(false),
        child: AnimatedScale(
          scale: _basili ? 0.94 : 1,
          duration: const Duration(milliseconds: 100),
          curve: Curves.easeOut,
          child: SizedBox.square(
            dimension: 46,
            child: Stack(
              fit: StackFit.expand,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: context.kcAlan,
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                AnimatedOpacity(
                  opacity: etkin ? 1 : 0,
                  duration: const Duration(milliseconds: 150),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: sohbetGecisi,
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                ),
                Icon(
                  Icons.send_rounded,
                  size: 20,
                  color: etkin ? Colors.white : context.kcMuted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Yazma alanının üstündeki şerit: solda içerik, sağda kapatma düğmesi.
class _Serit extends StatelessWidget {
  const _Serit({
    required this.kapatIpucu,
    required this.onKapat,
    required this.child,
  });

  final String kapatIpucu;
  final VoidCallback onKapat;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 10, 4, 0),
    child: Row(
      children: [
        Expanded(child: child),
        IconButton(
          onPressed: onKapat,
          tooltip: kapatIpucu,
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          color: context.kcSub,
          icon: const Icon(Icons.close_rounded, size: 20),
        ),
      ],
    ),
  );
}

class YanitSeridi extends StatelessWidget {
  const YanitSeridi({
    super.key,
    required this.yanit,
    required this.benimUid,
    required this.karsiAd,
    required this.onKapat,
  });

  final YanitBilgisi yanit;
  final String benimUid;
  final String karsiAd;
  final VoidCallback onKapat;

  @override
  Widget build(BuildContext context) => _Serit(
    kapatIpucu: 'Yanıttan vazgeç',
    onKapat: onKapat,
    child: AlintiKutusu(yanit: yanit, benimUid: benimUid, karsiAd: karsiAd),
  );
}

/// Gönderilecek mesaja eklenecek ilan.
class IlanSeridi extends StatelessWidget {
  const IlanSeridi({super.key, required this.ilan, required this.onKapat});

  final PostTeklif ilan;
  final VoidCallback onKapat;

  @override
  Widget build(BuildContext context) {
    final fiyat = teklifFiyatYazisi(ilan.fiyat);
    final resim = ilan.resimUrl;
    final yedek = Icon(ilan.rozetIkonu, color: context.sohbetVurgu, size: 22);
    return _Serit(
      kapatIpucu: 'İlanı ekleme',
      onKapat: onKapat,
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            clipBehavior: Clip.antiAlias,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: context.sohbetVurguZemin,
              borderRadius: BorderRadius.circular(12),
            ),
            child: resim == null || !resim.startsWith('http')
                ? yedek
                : CachedNetworkImage(
                    imageUrl: resim,
                    width: 48,
                    height: 48,
                    memCacheWidth: 144,
                    fit: BoxFit.cover,
                    placeholder: (_, _) => yedek,
                    errorWidget: (_, _, _) => yedek,
                  ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Bu ilan mesajına eklenecek',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: context.sohbetVurgu,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  fiyat == null ? ilan.baslik : '$fiyat · ${ilan.baslik}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: context.kcText,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Boş sohbette ilk mesajı kolaylaştıran hazır sorular. Dokununca yazma
/// alanına gelir; kendiliğinden gönderilmez.
class HizliSorular extends StatelessWidget {
  const HizliSorular({super.key, required this.tur, required this.onSec});

  /// İlanın paylaşım türü.
  final String? tur;
  final ValueChanged<String> onSec;

  static List<String> sorular(String? tur) => switch (tur) {
    'Bağış' => const [
      'Merhaba, hâlâ duruyor mu?',
      'Ne zaman alabilirim?',
      'Nerede buluşabiliriz?',
    ],
    'Kayıp Eşya' => const [
      'Merhaba, ilanın için yazıyorum.',
      'Eşya hâlâ sende mi?',
      'Nerede buluşabiliriz?',
    ],
    _ => const [
      'Merhaba, hâlâ satılık mı?',
      'Son fiyatın ne olur?',
      'Nerede buluşabiliriz?',
    ],
  };

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 52,
    child: ListView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      children: [
        for (final s in sorular(tur))
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ActionChip(
              label: Text(s),
              onPressed: () => onSec(s),
              labelStyle: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: context.sohbetVurgu,
              ),
              backgroundColor: context.sohbetVurguZemin,
              side: BorderSide.none,
              shape: const StadiumBorder(),
              padding: const EdgeInsets.symmetric(horizontal: 6),
            ),
          ),
      ],
    ),
  );
}

/// Mesaj yazılamayan durumlar (engel, kapatılmış hesap) için sakin bir şerit.
class KapaliGiris extends StatelessWidget {
  const KapaliGiris({
    super.key,
    required this.ikon,
    required this.metin,
    this.aksiyonEtiketi,
    this.aksiyon,
  });

  final IconData ikon;
  final String metin;
  final String? aksiyonEtiketi;
  final VoidCallback? aksiyon;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 50),
    padding: EdgeInsets.fromLTRB(14, 4, aksiyon == null ? 14 : 4, 4),
    decoration: BoxDecoration(
      color: context.kcAlan,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Row(
      children: [
        Icon(ikon, size: 19, color: context.kcSub),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            metin,
            style: TextStyle(
              color: context.kcSub,
              fontWeight: FontWeight.w600,
              fontSize: 13.5,
              height: 1.35,
            ),
          ),
        ),
        if (aksiyon != null)
          TextButton(
            onPressed: aksiyon,
            style: TextButton.styleFrom(
              foregroundColor: context.sohbetVurgu,
              minimumSize: const Size(44, 44),
              padding: const EdgeInsets.symmetric(horizontal: 12),
            ),
            child: Text(
              aksiyonEtiketi ?? '',
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
            ),
          ),
      ],
    ),
  );
}
