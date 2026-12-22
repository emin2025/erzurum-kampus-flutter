import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  VideoYuzeyi — videonun görüntüsü ve kontrolleri
//
//  Kartın içindeki oynatıcı ile tam ekran aynı kontrolleri kullanır:
//   • videoya dokun → duraklat / devam et (bittiyse baştan)
//   • alttaki çubuk → istenen saniyeye atla
//   • ses ve tam ekran düğmeleri
//  Oynarken kontroller birkaç saniye sonra çekilir; duraklayınca geri gelir.
//
//  [denetleyici] dışarıdan verilir ve burada kapatılmaz: karttan tam ekrana
//  geçerken aynı denetleyici kullanılır, video baştan yüklenmez.
// ─────────────────────────────────────────────────────────────────────────────

class VideoYuzeyi extends StatefulWidget {
  const VideoYuzeyi({
    super.key,
    required this.denetleyici,
    this.onTamEkran,
    this.tamEkranda = false,
    this.kenar = EdgeInsets.zero,
  });

  final VideoPlayerController denetleyici;

  /// Tam ekran düğmesi (tam ekrandayken küçültme düğmesi).
  final VoidCallback? onTamEkran;
  final bool tamEkranda;

  /// Kontrollerin çevresindeki güvenli boşluk (çentik, hareket çubuğu).
  final EdgeInsets kenar;

  /// Ses tercihi oturum boyunca hatırlanır: bir videoda sesi kapatan,
  /// sonrakinde yeniden kapatmak zorunda kalmasın.
  static bool sessiz = false;

  @override
  State<VideoYuzeyi> createState() => _VideoYuzeyiState();
}

class _VideoYuzeyiState extends State<VideoYuzeyi> {
  static const _gizlemeSuresi = Duration(milliseconds: 2200);

  Timer? _gizleme;
  bool _kontroller = true;

  // Yalnızca bunlar değişince yeniden çizilir; saniye sayacı ve çubuk
  // kendi içinde güncellenir.
  bool _oynuyor = false;
  bool _bitti = false;
  bool _bekliyor = false;

  VideoPlayerController get _c => widget.denetleyici;

  @override
  void initState() {
    super.initState();
    _durumuAl();
    _c.addListener(_degisti);
    if (_oynuyor) _gizlemeyiKur();
  }

  @override
  void didUpdateWidget(VideoYuzeyi eski) {
    super.didUpdateWidget(eski);
    if (!identical(eski.denetleyici, widget.denetleyici)) {
      eski.denetleyici.removeListener(_degisti);
      _c.addListener(_degisti);
      _durumuAl();
    }
  }

  @override
  void dispose() {
    _gizleme?.cancel();
    _c.removeListener(_degisti);
    super.dispose();
  }

  void _durumuAl() {
    final v = _c.value;
    _oynuyor = v.isPlaying;
    _bitti = v.isCompleted;
    _bekliyor = v.isBuffering && v.isPlaying;
  }

  void _degisti() {
    if (!mounted) return;
    final v = _c.value;
    final bekliyor = v.isBuffering && v.isPlaying;
    if (v.isPlaying == _oynuyor && v.isCompleted == _bitti && bekliyor == _bekliyor) {
      return;
    }
    final basladi = v.isPlaying && !_oynuyor;
    setState(() {
      _durumuAl();
      if (!_oynuyor) _kontroller = true;
    });
    basladi ? _gizlemeyiKur() : (_oynuyor ? null : _gizleme?.cancel());
  }

  void _gizlemeyiKur() {
    _gizleme?.cancel();
    _gizleme = Timer(_gizlemeSuresi, () {
      if (mounted && _oynuyor) setState(() => _kontroller = false);
    });
  }

  Future<void> _oynatDuraklat() async {
    HapticFeedback.selectionClick();
    if (_oynuyor) {
      await _c.pause();
      return;
    }
    if (_c.value.isCompleted) await _c.seekTo(Duration.zero);
    await _c.play();
  }

  void _sesiDegistir() {
    HapticFeedback.selectionClick();
    setState(() => VideoYuzeyi.sessiz = !VideoYuzeyi.sessiz);
    unawaited(_c.setVolume(VideoYuzeyi.sessiz ? 0 : 1));
    if (_oynuyor) _gizlemeyiKur();
  }

  @override
  Widget build(BuildContext context) {
    final v = _c.value;
    final gorunur = _kontroller || !_oynuyor;
    return Stack(
      fit: StackFit.expand,
      children: [
        // ── Görüntü (dokununca duraklat / oynat) ──
        Semantics(
          button: true,
          label: _oynuyor ? 'Videoyu duraklat' : 'Videoyu oynat',
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _oynatDuraklat,
            child: Center(
              child: AspectRatio(
                aspectRatio: v.aspectRatio > 0 ? v.aspectRatio : 16 / 9,
                child: VideoPlayer(_c),
              ),
            ),
          ),
        ),

        // ── Ortadaki simge ──
        IgnorePointer(
          child: Center(
            child: _bekliyor
                ? const SizedBox.square(
                    dimension: 34,
                    child: CircularProgressIndicator(strokeWidth: 2.6, color: Colors.white),
                  )
                : AnimatedOpacity(
                    opacity: _oynuyor ? 0 : 1,
                    duration: Duration(milliseconds: _oynuyor ? 140 : 180),
                    child: AnimatedScale(
                      scale: _oynuyor ? 1.12 : 1,
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOut,
                      child: Container(
                        width: 60,
                        height: 60,
                        decoration: const BoxDecoration(
                          color: Color(0x99000000),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          _bitti ? Icons.replay_rounded : Icons.play_arrow_rounded,
                          color: Colors.white,
                          size: _bitti ? 30 : 38,
                        ),
                      ),
                    ),
                  ),
          ),
        ),

        // ── Alttaki kontroller ──
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: IgnorePointer(
            ignoring: !gorunur,
            child: AnimatedOpacity(
              opacity: gorunur ? 1 : 0,
              duration: Duration(milliseconds: gorunur ? 160 : 240),
              child: Container(
                padding: EdgeInsets.fromLTRB(
                  14 + widget.kenar.left,
                  22,
                  4 + widget.kenar.right,
                  2 + widget.kenar.bottom,
                ),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x00000000), Color(0x99000000)],
                  ),
                ),
                child: Row(
                  children: [
                    _Sure(denetleyici: _c),
                    const SizedBox(width: 10),
                    Expanded(
                      // Dokunma alanı çubuktan geniş: parmakla kolay tutulsun.
                      child: VideoProgressIndicator(
                        _c,
                        allowScrubbing: true,
                        padding: const EdgeInsets.symmetric(vertical: 18),
                        colors: const VideoProgressColors(
                          playedColor: Colors.white,
                          bufferedColor: Color(0x66FFFFFF),
                          backgroundColor: Color(0x33FFFFFF),
                        ),
                      ),
                    ),
                    _Dugme(
                      ikon: VideoYuzeyi.sessiz
                          ? Icons.volume_off_rounded
                          : Icons.volume_up_rounded,
                      ipucu: VideoYuzeyi.sessiz ? 'Sesi aç' : 'Sesi kapat',
                      onTap: _sesiDegistir,
                    ),
                    if (widget.onTamEkran != null)
                      _Dugme(
                        ikon: widget.tamEkranda
                            ? Icons.fullscreen_exit_rounded
                            : Icons.fullscreen_rounded,
                        ipucu: widget.tamEkranda ? 'Tam ekrandan çık' : 'Tam ekran',
                        onTap: widget.onTamEkran!,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// "0:07 / 0:24"
class _Sure extends StatelessWidget {
  const _Sure({required this.denetleyici});
  final VideoPlayerController denetleyici;

  static String _yaz(Duration d) {
    final sn = d.inSeconds;
    return '${sn ~/ 60}:${(sn % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<VideoPlayerValue>(
      valueListenable: denetleyici,
      builder: (_, v, _) => Text(
        '${_yaz(v.position)} / ${_yaz(v.duration)}',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          fontFeatures: [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

class _Dugme extends StatelessWidget {
  const _Dugme({required this.ikon, required this.ipucu, required this.onTap});
  final IconData ikon;
  final String ipucu;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => IconButton(
        onPressed: onTap,
        tooltip: ipucu,
        constraints: const BoxConstraints.tightFor(width: 44, height: 44),
        padding: EdgeInsets.zero,
        icon: Icon(ikon, color: Colors.white, size: 23),
      );
}

/// Video hazırlanırken ya da açılamadığında gösterilen zemin.
class VideoBekleme extends StatefulWidget {
  const VideoBekleme({super.key, this.kapak, this.hata = false, required this.onTekrar});

  /// Videonun ilk karesi (varsa) arkada durur; siyah ekran görünmez.
  final Widget? kapak;
  final bool hata;
  final VoidCallback onTekrar;

  @override
  State<VideoBekleme> createState() => _VideoBeklemeState();
}

class _VideoBeklemeState extends State<VideoBekleme> {
  Timer? _yavasZamanlayici;
  bool _yavas = false;

  @override
  void initState() {
    super.initState();
    _yavasZamanlayici = Timer(const Duration(seconds: 6), () {
      if (mounted) setState(() => _yavas = true);
    });
  }

  @override
  void dispose() {
    _yavasZamanlayici?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: Colors.black),
        ?widget.kapak,
        ColoredBox(color: Colors.black.withValues(alpha: widget.hata ? 0.66 : 0.35)),
        Center(
          child: widget.hata
              // Küçük kutuda büyük yazıyla da sığsın.
              ? Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 8),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 300),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.videocam_off_rounded, color: Colors.white, size: 36),
                          const SizedBox(height: 12),
                          const Text(
                            'Video açılamadı',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'Bağlantını kontrol edip tekrar dener misin?',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.white70, fontSize: 13, height: 1.4),
                          ),
                          const SizedBox(height: 14),
                          FilledButton.icon(
                            onPressed: widget.onTekrar,
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(0, 44),
                              padding: const EdgeInsets.symmetric(horizontal: 18),
                              backgroundColor: Colors.white,
                              foregroundColor: Colors.black87,
                            ),
                            icon: const Icon(Icons.refresh_rounded, size: 18),
                            label: const Text('Tekrar Dene',
                                style: TextStyle(fontWeight: FontWeight.w700)),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox.square(
                      dimension: 34,
                      child: CircularProgressIndicator(strokeWidth: 2.6, color: Colors.white),
                    ),
                    if (_yavas) ...[
                      const SizedBox(height: 14),
                      const Text(
                        'Bağlantın yavaş, video hazırlanıyor…',
                        style: TextStyle(color: Colors.white, fontSize: 12.5),
                      ),
                    ],
                  ],
                ),
        ),
      ],
    );
  }
}
