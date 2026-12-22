import 'dart:io';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../services/sohbet_fotograflari.dart';
import '../../theme/app_colors.dart';
import 'sohbet_modeli.dart';
import 'sohbet_renkleri.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  Mesaj balonları: yazı, fotoğraf, ilan kartı, kayıp eşya kartı, geri alınan
// ─────────────────────────────────────────────────────────────────────────────

String _saat(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:'
    '${t.minute.toString().padLeft(2, '0')}';

/// Balonun en fazla genişliği: karşı kenarda boşluk kalır, tablette satır
/// okunmayacak kadar uzamaz.
double _enFazlaEn(BuildContext context) =>
    math.min(MediaQuery.sizeOf(context).width * 0.78, 420);

BorderRadius _kose({required bool benden, required bool kuyruk}) =>
    BorderRadius.only(
      topLeft: const Radius.circular(18),
      topRight: const Radius.circular(18),
      bottomLeft: Radius.circular(!benden && kuyruk ? 5 : 18),
      bottomRight: Radius.circular(benden && kuyruk ? 5 : 18),
    );

List<BoxShadow> _golge(BuildContext context) => context.isDark
    ? const []
    : const [
        BoxShadow(
          color: Color(0x0D0F172A),
          blurRadius: 2,
          offset: Offset(0, 1),
        ),
        BoxShadow(
          color: Color(0x0F0F172A),
          blurRadius: 10,
          offset: Offset(0, 3),
        ),
      ];

class MesajBalonu extends StatelessWidget {
  const MesajBalonu({
    super.key,
    required this.mesaj,
    required this.benimUid,
    required this.karsiAd,
    required this.grupSonu,
    required this.onSecenekler,
    required this.onFotograf,
    required this.onIlan,
    required this.onTepki,
  });

  final SohbetMesaji mesaj;
  final String benimUid;
  final String karsiAd;

  /// Art arda gelen mesajların sonuncusu: saat yalnızca burada yazar.
  final bool grupSonu;
  final VoidCallback onSecenekler;
  final VoidCallback onFotograf;
  final ValueChanged<String> onIlan;
  final ValueChanged<String> onTepki;

  @override
  Widget build(BuildContext context) {
    final benden = mesaj.benden;
    final tepkiler = mesaj.geriAlindi
        ? const <String, String>{}
        : mesaj.tepkiler;
    final yaziBalonu = mesaj.tur == MesajTuru.metin;

    final Widget govde;
    if (mesaj.geriAlindi) {
      govde = _GeriAlindi(benden: benden, kuyruk: grupSonu);
    } else {
      govde = switch (mesaj.tur) {
        MesajTuru.fotograf => _FotografBalonu(
          mesaj: mesaj,
          kuyruk: grupSonu,
          onTap: onFotograf,
        ),
        MesajTuru.ilan => _IlanKarti(
          mesaj: mesaj,
          kuyruk: grupSonu,
          onIlan: onIlan,
        ),
        MesajTuru.kayipKarti => _KayipKarti(
          mesaj: mesaj,
          kuyruk: grupSonu,
          onIlan: onIlan,
        ),
        MesajTuru.metin => _YaziBalonu(
          mesaj: mesaj,
          benimUid: benimUid,
          karsiAd: karsiAd,
          kuyruk: grupSonu,
        ),
      };
    }

    return Padding(
      padding: EdgeInsets.only(bottom: grupSonu ? 10 : 3),
      child: Align(
        alignment: benden ? Alignment.centerRight : Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: _enFazlaEn(context)),
          child: Column(
            crossAxisAlignment: benden
                ? CrossAxisAlignment.end
                : CrossAxisAlignment.start,
            children: [
              if (mesaj.yanit case final yanit?
                  when !yaziBalonu && !mesaj.geriAlindi)
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: AlintiKutusu(
                    yanit: yanit,
                    benimUid: benimUid,
                    karsiAd: karsiAd,
                  ),
                ),
              Semantics(
                onLongPressHint: 'Mesaj seçenekleri',
                child: GestureDetector(onLongPress: onSecenekler, child: govde),
              ),
              if (tepkiler.isNotEmpty)
                // Rozet balonun alt kenarına biner.
                Transform.translate(
                  offset: const Offset(0, -7),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: _Tepkiler(
                      tepkiler: tepkiler,
                      benimki: mesaj.tepkim,
                      onTepki: onTepki,
                    ),
                  ),
                ),
              if (grupSonu || (benden && mesaj.gonderiliyor))
                _Saat(mesaj: mesaj),
            ],
          ),
        ),
      ),
    );
  }
}

/// Saat ve (kendi mesajımda) gönderildi / görüldü bilgisi.
class _Saat extends StatelessWidget {
  const _Saat({required this.mesaj});

  final SohbetMesaji mesaj;

  @override
  Widget build(BuildContext context) {
    final (ikon, anlam) = switch (mesaj) {
      SohbetMesaji(gonderiliyor: true) => (
        Icons.schedule_rounded,
        'Gönderiliyor',
      ),
      SohbetMesaji(goruldu: true) => (Icons.done_all_rounded, 'Görüldü'),
      _ => (Icons.done_rounded, 'Gönderildi'),
    };
    return Padding(
      padding: const EdgeInsets.only(top: 3, left: 5, right: 5),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            _saat(mesaj.tarih),
            style: TextStyle(
              fontSize: 10.5,
              color: context.kcSub,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          if (mesaj.benden) ...[
            const SizedBox(width: 3),
            Icon(
              ikon,
              size: 14,
              semanticLabel: anlam,
              color: mesaj.goruldu && !mesaj.gonderiliyor
                  ? context.sohbetVurgu
                  : context.kcSub,
            ),
          ],
        ],
      ),
    );
  }
}

// ── Yazı ─────────────────────────────────────────────────────────────────────

class _YaziBalonu extends StatelessWidget {
  const _YaziBalonu({
    required this.mesaj,
    required this.benimUid,
    required this.karsiAd,
    required this.kuyruk,
  });

  final SohbetMesaji mesaj;
  final String benimUid;
  final String karsiAd;
  final bool kuyruk;

  @override
  Widget build(BuildContext context) {
    final benden = mesaj.benden;
    final yazi = Text(
      mesaj.metin,
      style: TextStyle(
        color: benden ? Colors.white : context.kcText,
        fontSize: 15,
        height: 1.38,
      ),
    );
    final yanit = mesaj.yanit;
    return Container(
      padding: yanit == null
          ? const EdgeInsets.symmetric(horizontal: 14, vertical: 9)
          : const EdgeInsets.fromLTRB(6, 6, 6, 9),
      decoration: BoxDecoration(
        color: benden ? context.sohbetBalon : context.sohbetGelen,
        borderRadius: _kose(benden: benden, kuyruk: kuyruk),
        boxShadow: _golge(context),
      ),
      child: yanit == null
          ? yazi
          : IntrinsicWidth(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  AlintiKutusu(
                    yanit: yanit,
                    benimUid: benimUid,
                    karsiAd: karsiAd,
                    koyuZeminde: benden,
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 7, 8, 0),
                    child: yazi,
                  ),
                ],
              ),
            ),
    );
  }
}

/// Yanıtlanan mesajın alıntısı: balonun içinde ve yazma alanının üstünde.
class AlintiKutusu extends StatelessWidget {
  const AlintiKutusu({
    super.key,
    required this.yanit,
    required this.benimUid,
    required this.karsiAd,
    this.koyuZeminde = false,
  });

  final YanitBilgisi yanit;
  final String benimUid;
  final String karsiAd;

  /// Kendi (turkuaz) balonumun içinde.
  final bool koyuZeminde;

  @override
  Widget build(BuildContext context) {
    final vurgu = koyuZeminde ? Colors.white : context.sohbetVurgu;
    final ad = yanit.gonderen == benimUid
        ? 'Sen'
        : (karsiAd.isNotEmpty ? karsiAd : yanit.ad);
    final resim = yanit.fotograf;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: koyuZeminde
            ? Colors.white.withValues(alpha: 0.16)
            : context.sohbetVurguZemin,
        borderRadius: BorderRadius.circular(12),
      ),
      child: IntrinsicHeight(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 3.5, color: vurgu),
            Flexible(
              fit: FlexFit.tight,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(9, 6, 10, 7),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (ad.isNotEmpty)
                      Text(
                        ad,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: vurgu,
                        ),
                      ),
                    const SizedBox(height: 1),
                    Text(
                      yanit.ozet,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.35,
                        color: koyuZeminde
                            ? Colors.white.withValues(alpha: 0.88)
                            : context.kcSub,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (resim != null)
              SizedBox(
                width: 46,
                height: 46,
                child: CachedNetworkImage(
                  imageUrl: resim,
                  memCacheWidth: 140,
                  fit: BoxFit.cover,
                  errorWidget: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _GeriAlindi extends StatelessWidget {
  const _GeriAlindi({required this.benden, required this.kuyruk});

  final bool benden;
  final bool kuyruk;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
      decoration: BoxDecoration(
        borderRadius: _kose(benden: benden, kuyruk: kuyruk),
        border: Border.all(color: context.kcBord),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.undo_rounded, size: 15, color: context.kcSub),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              benden ? 'Bu mesajı geri aldın' : 'Bu mesaj geri alındı',
              style: TextStyle(
                fontSize: 13.5,
                fontStyle: FontStyle.italic,
                color: context.kcSub,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Tepkiler ─────────────────────────────────────────────────────────────────

class _Tepkiler extends StatelessWidget {
  const _Tepkiler({
    required this.tepkiler,
    required this.benimki,
    required this.onTepki,
  });

  final Map<String, String> tepkiler;
  final String? benimki;
  final ValueChanged<String> onTepki;

  @override
  Widget build(BuildContext context) {
    final sayilar = <String, int>{};
    for (final t in tepkiler.values) {
      sayilar.update(t, (n) => n + 1, ifAbsent: () => 1);
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 4,
      children: [
        for (final MapEntry(key: tepki, value: adet) in sayilar.entries)
          Semantics(
            button: true,
            label: 'Tepki $tepki',
            selected: tepki == benimki,
            excludeSemantics: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onTepki(tepki),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: tepki == benimki
                      ? context.sohbetVurguZemin
                      : context.kcSurf,
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(
                    color: tepki == benimki
                        ? context.sohbetVurgu
                        : context.kcBord,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(tepki, style: const TextStyle(fontSize: 13)),
                    if (adet > 1) ...[
                      const SizedBox(width: 3),
                      Text(
                        '$adet',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: tepki == benimki
                              ? context.sohbetVurgu
                              : context.kcSub,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

// ── Fotoğraf ─────────────────────────────────────────────────────────────────

/// Fotoğraf kendi oranıyla görünür; çok uzun ya da çok geniş olanlar kırpılır.
Size _fotografBoyutu(BuildContext context, double? oran) {
  final en = math.min(_enFazlaEn(context) - 6, 240.0);
  const enUzun = 310.0;
  if (oran == null) return Size(math.min(en, 220), 270); // eski mesajlar
  final o = oran.clamp(0.6, 2.2);
  final boy = en / o;
  return boy <= enUzun ? Size(en, boy) : Size(enUzun * o, enUzun);
}

class _FotografBalonu extends StatelessWidget {
  const _FotografBalonu({
    required this.mesaj,
    required this.kuyruk,
    required this.onTap,
  });

  final SohbetMesaji mesaj;
  final bool kuyruk;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final url = mesaj.fotograf!;
    final boyut = _fotografBoyutu(context, mesaj.fotografOrani);
    final cozunurluk = (boyut.width * MediaQuery.devicePixelRatioOf(context))
        .round();
    Widget agdan() => CachedNetworkImage(
      imageUrl: url,
      width: boyut.width,
      height: boyut.height,
      fit: BoxFit.cover,
      memCacheWidth: cozunurluk,
      fadeInDuration: const Duration(milliseconds: 180),
      placeholder: (_, _) => _FotografZemini(boyut: boyut),
      errorWidget: (_, _, _) => _FotografZemini(
        boyut: boyut,
        child: Icon(
          Icons.broken_image_outlined,
          color: context.kcMuted,
          size: 34,
        ),
      ),
    );
    final yerel = SohbetFotograflari.yerel(url);
    return _FotografCercevesi(
      benden: mesaj.benden,
      kuyruk: kuyruk,
      child: Semantics(
        button: true,
        label: 'Fotoğraf, büyütmek için dokun',
        child: GestureDetector(
          onTap: onTap,
          child: yerel == null
              ? agdan()
              : Image.file(
                  yerel,
                  width: boyut.width,
                  height: boyut.height,
                  fit: BoxFit.cover,
                  cacheWidth: cozunurluk,
                  errorBuilder: (_, _, _) => agdan(),
                ),
        ),
      ),
    );
  }
}

class _FotografCercevesi extends StatelessWidget {
  const _FotografCercevesi({
    required this.benden,
    required this.kuyruk,
    required this.child,
  });

  final bool benden;
  final bool kuyruk;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(3),
    decoration: BoxDecoration(
      color: benden ? context.sohbetBalon : context.sohbetGelen,
      borderRadius: _kose(benden: benden, kuyruk: kuyruk),
      boxShadow: _golge(context),
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.only(
        topLeft: const Radius.circular(15),
        topRight: const Radius.circular(15),
        bottomLeft: Radius.circular(!benden && kuyruk ? 3 : 15),
        bottomRight: Radius.circular(benden && kuyruk ? 3 : 15),
      ),
      child: child,
    ),
  );
}

class _FotografZemini extends StatelessWidget {
  const _FotografZemini({required this.boyut, this.child});

  final Size boyut;
  final Widget? child;

  @override
  Widget build(BuildContext context) => Container(
    width: boyut.width,
    height: boyut.height,
    color: context.isDark ? const Color(0xFF262626) : const Color(0xFFE8EBF4),
    alignment: Alignment.center,
    child: child,
  );
}

/// Yüklenmekte olan ya da yüklenemeyen fotoğraf.
class GonderilenFotograf extends StatelessWidget {
  const GonderilenFotograf({
    super.key,
    required this.gonderim,
    required this.onTekrar,
    required this.onVazgec,
  });

  final FotografGonderimi gonderim;
  final VoidCallback onTekrar;
  final VoidCallback onVazgec;

  @override
  Widget build(BuildContext context) {
    final boyut = _fotografBoyutu(context, gonderim.oran ?? 0.8);
    final hatali = gonderim.hata != null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Align(
        alignment: Alignment.centerRight,
        child: _FotografCercevesi(
          benden: true,
          kuyruk: true,
          child: SizedBox.fromSize(
            size: boyut,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.file(
                  File(gonderim.dosya.path),
                  fit: BoxFit.cover,
                  cacheWidth:
                      (boyut.width * MediaQuery.devicePixelRatioOf(context))
                          .round(),
                  errorBuilder: (_, _, _) => _FotografZemini(boyut: boyut),
                ),
                ColoredBox(
                  color: Colors.black.withValues(alpha: hatali ? 0.55 : 0.28),
                ),
                if (hatali) _hata() else _ilerleme(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _ilerleme() => Center(
    child: Semantics(
      label: 'Fotoğraf gönderiliyor',
      child: Container(
        width: 46,
        height: 46,
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.45),
          shape: BoxShape.circle,
        ),
        child: ValueListenableBuilder<double>(
          valueListenable: gonderim.ilerleme,
          builder: (_, oran, _) => CircularProgressIndicator(
            strokeWidth: 2.6,
            color: Colors.white,
            backgroundColor: Colors.white24,
            // Yükleme başlayana ve son onay gelene kadar döner.
            value: oran > 0 && oran < 1 ? oran : null,
          ),
        ),
      ),
    ),
  );

  Widget _hata() => Column(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      const Icon(Icons.error_outline_rounded, color: Colors.white, size: 28),
      const SizedBox(height: 6),
      const Text(
        'Gönderilemedi',
        style: TextStyle(
          color: Colors.white,
          fontSize: 13.5,
          fontWeight: FontWeight.w700,
        ),
      ),
      const SizedBox(height: 6),
      TextButton.icon(
        onPressed: onTekrar,
        style: TextButton.styleFrom(
          foregroundColor: Colors.white,
          backgroundColor: Colors.white.withValues(alpha: 0.18),
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 14),
        ),
        icon: const Icon(Icons.refresh_rounded, size: 18),
        label: const Text('Tekrar dene'),
      ),
      TextButton(
        onPressed: onVazgec,
        style: TextButton.styleFrom(
          foregroundColor: Colors.white,
          minimumSize: const Size(0, 44),
        ),
        child: const Text('Vazgeç'),
      ),
    ],
  );
}

// ── İlan kartı ───────────────────────────────────────────────────────────────

class _IlanKarti extends StatelessWidget {
  const _IlanKarti({
    required this.mesaj,
    required this.kuyruk,
    required this.onIlan,
  });

  final SohbetMesaji mesaj;
  final bool kuyruk;
  final ValueChanged<String> onIlan;

  @override
  Widget build(BuildContext context) {
    final ilan = mesaj.ilan!;
    final benden = mesaj.benden;
    final yazi = benden ? Colors.white : context.kcText;
    final vurgu = benden ? Colors.white : context.sohbetVurgu;
    final resimZemini = benden ? const Color(0xFF0A6F63) : context.kcAlan;
    final fiyat = teklifFiyatYazisi(ilan.fiyat);

    return _Kart(
      benden: benden,
      kuyruk: kuyruk,
      onTap: ilan.postId.isEmpty ? null : () => onIlan(ilan.postId),
      children: [
        _KartResmi(
          url: ilan.resimUrl,
          zemin: resimZemini,
          yedekIkon: ilan.rozetIkonu,
          ikonRengi: vurgu,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 11),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: benden
                      ? Colors.white.withValues(alpha: 0.18)
                      : context.sohbetVurguZemin,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(ilan.rozetIkonu, size: 12, color: vurgu),
                    const SizedBox(width: 4),
                    Text(
                      ilan.rozet,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: vurgu,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 7),
              Text(
                ilan.baslik,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: yazi,
                  height: 1.3,
                ),
              ),
              if (fiyat != null) ...[
                const SizedBox(height: 4),
                Text(
                  fiyat,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: vurgu,
                  ),
                ),
              ],
              if (mesaj.metin.isNotEmpty) ...[
                Divider(
                  height: 17,
                  color: benden ? Colors.white30 : context.kcBord,
                ),
                Text(
                  mesaj.metin,
                  style: TextStyle(fontSize: 14.5, height: 1.4, color: yazi),
                ),
              ],
              if (ilan.postId.isNotEmpty) ...[
                const SizedBox(height: 9),
                Row(
                  children: [
                    Text(
                      'İlana git',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: vurgu,
                      ),
                    ),
                    const SizedBox(width: 3),
                    Icon(Icons.arrow_forward_rounded, size: 14, color: vurgu),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Kampüs destek hesabından: üzerinde kullanıcının adı yazan bir eşya bulundu.
class _KayipKarti extends StatelessWidget {
  const _KayipKarti({
    required this.mesaj,
    required this.kuyruk,
    required this.onIlan,
  });

  final SohbetMesaji mesaj;
  final bool kuyruk;
  final ValueChanged<String> onIlan;

  static const _gecis = LinearGradient(
    colors: [Color(0xFFF59E0B), Color(0xFFEF4444)],
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
  );

  @override
  Widget build(BuildContext context) {
    final koyu = context.isDark;
    final zemin = koyu ? const Color(0xFF2A1A05) : const Color(0xFFFFF7ED);
    final kehribar = koyu ? const Color(0xFFFBBF24) : const Color(0xFFB45309);
    final aciklama = mesaj.kartAciklamasi;
    return _Kart(
      benden: false,
      kuyruk: kuyruk,
      onTap: mesaj.kartIlani.isEmpty ? null : () => onIlan(mesaj.kartIlani),
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
          decoration: const BoxDecoration(gradient: _gecis),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.24),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: const Icon(
                  Icons.campaign_rounded,
                  color: Colors.white,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Kayıp eşya bildirimi',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
        _KartResmi(
          url: mesaj.kartResmi,
          zemin: zemin,
          yedekIkon: Icons.search_rounded,
          ikonRengi: kehribar,
        ),
        Padding(
          padding: const EdgeInsets.all(13),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Eşyan bulunmuş olabilir',
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                  color: context.kcText,
                  height: 1.3,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                'Biri, üzerinde senin adın yazan bir eşya buldu. İlana bak; '
                'eşya seninse bulan kişiye oradan mesaj atabilirsin.',
                style: TextStyle(
                  fontSize: 13.5,
                  color: context.kcSub,
                  height: 1.45,
                ),
              ),
              if (aciklama.isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: zemin,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    aciklama,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: kehribar,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
              if (mesaj.kartIlani.isNotEmpty) ...[
                const SizedBox(height: 11),
                Container(
                  height: 42,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: const Color(0xFFC2410C),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Text(
                    'İlana bak',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _Kart extends StatelessWidget {
  const _Kart({
    required this.benden,
    required this.kuyruk,
    required this.onTap,
    required this.children,
  });

  final bool benden;
  final bool kuyruk;
  final VoidCallback? onTap;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final kose = _kose(benden: benden, kuyruk: kuyruk);
    return Semantics(
      button: onTap != null,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 270,
          decoration: BoxDecoration(
            color: benden ? context.sohbetBalon : context.sohbetGelen,
            borderRadius: kose,
            boxShadow: _golge(context),
          ),
          child: ClipRRect(
            borderRadius: kose,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: children,
            ),
          ),
        ),
      ),
    );
  }
}

class _KartResmi extends StatelessWidget {
  const _KartResmi({
    required this.url,
    required this.zemin,
    required this.yedekIkon,
    required this.ikonRengi,
  });

  final String? url;
  final Color zemin;
  final IconData yedekIkon;
  final Color ikonRengi;

  @override
  Widget build(BuildContext context) {
    Widget yedek() => Container(
      height: 72,
      color: zemin,
      alignment: Alignment.center,
      child: Icon(yedekIkon, color: ikonRengi, size: 30),
    );
    final adres = url;
    if (adres == null || !adres.startsWith('http')) return yedek();
    return CachedNetworkImage(
      imageUrl: adres,
      height: 136,
      fit: BoxFit.cover,
      memCacheWidth: (270 * MediaQuery.devicePixelRatioOf(context)).round(),
      fadeInDuration: const Duration(milliseconds: 180),
      placeholder: (_, _) => Container(height: 136, color: zemin),
      errorWidget: (_, _, _) => yedek(),
    );
  }
}
