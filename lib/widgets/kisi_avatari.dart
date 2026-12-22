import 'package:cached_network_image/cached_network_image.dart';
import 'package:erzurum_kampus/core/turkce.dart';
import 'package:erzurum_kampus/theme/app_colors.dart';
import 'package:flutter/material.dart';

/// Yuvarlak profil fotoğrafı. Akış kartı, ilan detayı, mesajlar, sohbet ve
/// profil aynı görünümü kullanır.
///
/// Fotoğraf yoksa, inerken ya da açılamazsa adın baş harfi; ad da
/// bilinmiyorsa kişi simgesi görünür. Fotoğraf göründüğü boyuta göre
/// çözülür: 3000 piksellik bir fotoğraf 40 piksellik daire için belleğe
/// olduğu gibi alınmaz.
class KisiAvatari extends StatelessWidget {
  const KisiAvatari({super.key, this.url, this.ad, required this.boyut});

  final String? url;
  final String? ad;
  final double boyut;

  @override
  Widget build(BuildContext context) {
    final yedek = _yedek(context);
    final adres = url;
    return Container(
      width: boyut,
      height: boyut,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: context.kcVurguZemin,
      ),
      alignment: Alignment.center,
      child: adres == null || !adres.startsWith('http')
          ? yedek
          : CachedNetworkImage(
              imageUrl: adres,
              width: boyut,
              height: boyut,
              fit: BoxFit.cover,
              memCacheWidth:
                  (boyut * MediaQuery.devicePixelRatioOf(context)).round(),
              fadeInDuration: const Duration(milliseconds: 160),
              placeholder: (_, _) => Center(child: yedek),
              errorWidget: (_, _, _) => Center(child: yedek),
            ),
    );
  }

  Widget _yedek(BuildContext context) {
    final harf = Turkce.sadelestir(ad ?? '').characters.firstOrNull;
    if (harf == null) {
      return Icon(Icons.person_rounded, size: boyut * 0.54, color: context.kcVurgu);
    }
    return Text(
      Turkce.buyuk(harf),
      textScaler: TextScaler.noScaling,
      style: TextStyle(
        fontSize: boyut * 0.4,
        height: 1,
        fontWeight: FontWeight.w800,
        color: context.kcVurgu,
      ),
    );
  }
}
