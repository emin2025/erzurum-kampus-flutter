import 'dart:async';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:erzurum_kampus/screens/FullscreenVideoScreen.dart';
import 'package:erzurum_kampus/widgets/video_yuzeyi.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

/// İlanın videoları: kartın ya da detayın içinde oynar.
///
///  • Açılınca ilk video kendiliğinden başlar; diğerleri sırası gelince yüklenir.
///  • Kaydırılıp ekrandan çıkınca, üstüne başka bir sayfa açılınca ve uygulama
///    arka plana geçince durur.
///  • Tam ekran aynı oynatıcıyı kullanır: baştan yüklenmez, kaldığı saniyeden
///    sürer, dönünce de kaldığı yerden devam eder.
class VideoPager extends StatefulWidget {
  const VideoPager({
    super.key,
    required this.videoUrls,
    this.kapakUrls = const [],
    this.baslangic = 0,
    this.height = 360,
  });

  final List<String> videoUrls;

  /// Videoların ilk kareleri (aynı sırada); video hazırlanırken gösterilir.
  final List<String> kapakUrls;

  /// İlk açılacak video (kaydırıcıda dokunulan küçük resmin sırası).
  final int baslangic;
  final double height;

  @override
  State<VideoPager> createState() => VideoPagerState();
}

class _Video {
  _Video(this.denetleyici);
  final VideoPlayerController denetleyici;
  bool hazir = false;
  bool hata = false;
}

class VideoPagerState extends State<VideoPager> {
  // keepPage: false — akış kartının içinde listenin kaydırma kaydını okumasın
  // (bkz. ImageSlider).
  late final PageController _sayfalar =
      PageController(initialPage: _simdiki, keepPage: false);
  final Map<int, _Video> _videolar = {};

  late int _simdiki = widget.videoUrls.isEmpty
      ? 0
      : widget.baslangic.clamp(0, widget.videoUrls.length - 1);
  bool _tamEkranda = false;
  ScrollPosition? _kaydirma;
  bool _konumBakilacak = false;

  static const _hazirlamaSuresi = Duration(seconds: 25);

  VideoPlayerController? get _denetleyici {
    final v = _videolar[_simdiki];
    return v != null && v.hazir ? v.denetleyici : null;
  }

  @override
  void initState() {
    super.initState();
    if (widget.videoUrls.isNotEmpty) unawaited(_hazirla(_simdiki));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final yeni = Scrollable.maybeOf(context, axis: Axis.vertical)?.position;
    if (!identical(yeni, _kaydirma)) {
      _kaydirma?.removeListener(_kaydirildi);
      _kaydirma = yeni?..addListener(_kaydirildi);
    }
    // Üstüne bir sayfa ya da pencere açıldı (tam ekranı biz açtıysak durmaz).
    if (!(ModalRoute.of(context)?.isCurrent ?? true) && !_tamEkranda) pause();
  }

  @override
  void dispose() {
    _kaydirma?.removeListener(_kaydirildi);
    for (final v in _videolar.values) {
      unawaited(v.denetleyici.dispose());
    }
    _sayfalar.dispose();
    super.dispose();
  }

  /// Dışarıdan durdurma (başka bir ilanın videosu başladı).
  void pause() {
    final c = _denetleyici;
    if (c != null && c.value.isPlaying) unawaited(c.pause());
  }

  Future<void> _hazirla(int i) async {
    final eski = _videolar[i];
    if (eski != null && !eski.hata) return;
    if (eski != null) unawaited(eski.denetleyici.dispose());

    final adres = Uri.tryParse(widget.videoUrls[i]) ?? Uri();
    final video = _Video(VideoPlayerController.networkUrl(adres));
    _videolar[i] = video;
    if (eski != null) setState(() {}); // yeniden deneme: göstergeye dön

    final c = video.denetleyici;
    try {
      await c.initialize().timeout(_hazirlamaSuresi);
      if (!mounted || !identical(_videolar[i], video)) return;
      await c.setVolume(VideoYuzeyi.sessiz ? 0 : 1);
      if (!mounted || !identical(_videolar[i], video)) return;
      setState(() => video.hazir = true);
      if (i == _simdiki && _onde && _ekranda) await c.play();
    } catch (e) {
      debugPrint('Video açılamadı: $e');
      if (mounted && identical(_videolar[i], video)) setState(() => video.hata = true);
    }
  }

  void _sayfaDegisti(int i) {
    pause();
    setState(() => _simdiki = i);
    final c = _denetleyici;
    if (c != null) {
      unawaited(c.play());
    } else {
      unawaited(_hazirla(i));
    }
  }

  // ── Görünürlük ───────────────────────────────────────────────────────────

  /// Bu sayfa en üstte mi?
  bool get _onde => _tamEkranda || (ModalRoute.of(context)?.isCurrent ?? true);

  /// Videonun en az yarısına yakını görünüyor mu?
  bool get _ekranda {
    final kutu = context.findRenderObject();
    final cerceve =
        Scrollable.maybeOf(context, axis: Axis.vertical)?.context.findRenderObject();
    if (kutu is! RenderBox || cerceve is! RenderBox) return true;
    if (!kutu.attached || !kutu.hasSize || !cerceve.hasSize) return true;
    final ust = kutu.localToGlobal(Offset.zero, ancestor: cerceve).dy;
    final gorunen =
        math.min(ust + kutu.size.height, cerceve.size.height) - math.max(ust, 0.0);
    return gorunen >= kutu.size.height * 0.4;
  }

  bool get _oynuyor => _denetleyici?.value.isPlaying ?? false;

  /// Kaydırma haberi geldiğinde ekran henüz eski yerindedir; konuma kare
  /// çizildikten sonra bakılır. (Yoksa hızlı bir sıçramada video görünmeden
  /// sesli çalmayı sürdürüyordu.)
  void _kaydirildi() {
    if (_konumBakilacak || _tamEkranda || !_oynuyor) return;
    _konumBakilacak = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _konumBakilacak = false;
      if (mounted && !_tamEkranda && _oynuyor && !_ekranda) pause();
    });
  }

  Future<void> _tamEkranaGec() async {
    final c = _denetleyici;
    if (c == null) return;
    _tamEkranda = true;
    await Navigator.of(context, rootNavigator: true).push(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 240),
        reverseTransitionDuration: const Duration(milliseconds: 180),
        pageBuilder: (_, _, _) => FullscreenVideoScreen(
          videoUrl: widget.videoUrls[_simdiki],
          denetleyici: c,
        ),
        transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
      ),
    );
    _tamEkranda = false;
  }

  // ── Arayüz ───────────────────────────────────────────────────────────────

  Widget? _kapak(int i) {
    if (i >= widget.kapakUrls.length) return null;
    final url = widget.kapakUrls[i];
    if (!url.startsWith('http')) return null;
    return CachedNetworkImage(
      imageUrl: url,
      fit: BoxFit.contain,
      memCacheWidth: 800,
      fadeInDuration: const Duration(milliseconds: 150),
      errorWidget: (_, _, _) => const SizedBox.shrink(),
    );
  }

  Widget _sayfa(int i) {
    final v = _videolar[i];
    if (v != null && v.hazir) {
      return ColoredBox(
        color: Colors.black,
        child: VideoYuzeyi(
          key: ObjectKey(v.denetleyici),
          denetleyici: v.denetleyici,
          onTamEkran: _tamEkranaGec,
        ),
      );
    }
    return VideoBekleme(
      key: ValueKey('bekleme_${i}_${v?.hata ?? false}'),
      kapak: _kapak(i),
      hata: v?.hata ?? false,
      onTekrar: () => unawaited(_hazirla(i)),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.videoUrls.isEmpty) return const SizedBox.shrink();
    final adet = widget.videoUrls.length;
    return SizedBox(
      height: widget.height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (adet == 1)
            _sayfa(0)
          else
            PageView.builder(
              controller: _sayfalar,
              itemCount: adet,
              onPageChanged: _sayfaDegisti,
              itemBuilder: (_, i) => _sayfa(i),
            ),
          if (adet > 1)
            Positioned(
              top: 10,
              right: 10,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Text(
                  '${_simdiki + 1}/$adet',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
