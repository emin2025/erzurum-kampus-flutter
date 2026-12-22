import 'dart:async';
import 'dart:io';

import 'package:erzurum_kampus/widgets/video_yuzeyi.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

/// Videoyu tam ekranda gösterir.
///
/// Karttan ya da detaydan geçilirken [denetleyici] verilir: aynı video, aynı
/// saniyeden kesintisiz sürer ve burada kapatılmaz. Verilmezse video
/// [videoUrl]'den yüklenir; bu bir internet adresi ya da (ilan verirken
/// seçilen) telefondaki dosyanın yolu olabilir.
class FullscreenVideoScreen extends StatefulWidget {
  const FullscreenVideoScreen({
    super.key,
    required this.videoUrl,
    this.denetleyici,
  });

  final String videoUrl;
  final VideoPlayerController? denetleyici;

  @override
  State<FullscreenVideoScreen> createState() => _FullscreenVideoScreenState();
}

class _FullscreenVideoScreenState extends State<FullscreenVideoScreen> {
  VideoPlayerController? _kendi;
  bool _hazir = false;
  bool _hata = false;

  /// Yatay çekilmiş video, telefonu çevirmeden yan gösterilir.
  bool _yan = false;

  VideoPlayerController? get _c => widget.denetleyici ?? (_hazir ? _kendi : null);

  @override
  void initState() {
    super.initState();
    if (widget.denetleyici == null) unawaited(_hazirla());
  }

  @override
  void dispose() {
    if (_yan) _cubuklariGoster(true);
    unawaited(_kendi?.dispose());
    super.dispose();
  }

  void _yanCevir() {
    setState(() => _yan = !_yan);
    _cubuklariGoster(!_yan);
  }

  /// Saat ve gezinme çubuğu: yan dururken dikey kaldıkları için gizlenir.
  static void _cubuklariGoster(bool goster) => SystemChrome.setEnabledSystemUIMode(
        goster ? SystemUiMode.manual : SystemUiMode.immersiveSticky,
        overlays: goster ? SystemUiOverlay.values : null,
      );

  Future<void> _hazirla() async {
    unawaited(_kendi?.dispose());
    final adres = widget.videoUrl;
    final c = _kendi = adres.startsWith('http')
        ? VideoPlayerController.networkUrl(Uri.tryParse(adres) ?? Uri())
        : VideoPlayerController.file(File(adres));
    if (_hata) setState(() => _hata = false);
    try {
      await c.initialize().timeout(const Duration(seconds: 25));
      if (!mounted || !identical(c, _kendi)) return;
      await c.setVolume(VideoYuzeyi.sessiz ? 0 : 1);
      if (!mounted) return;
      setState(() => _hazir = true);
      await c.play();
    } catch (e) {
      debugPrint('Tam ekran video açılamadı: $e');
      if (mounted && identical(c, _kendi)) setState(() => _hata = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    final kenar = MediaQuery.viewPaddingOf(context);
    final yatay = (c?.value.aspectRatio ?? 0) > 1.2;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: RotatedBox(
          quarterTurns: _yan ? 1 : 0,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (c == null)
                VideoBekleme(
                  key: ValueKey(_hata),
                  hata: _hata,
                  onTekrar: () => unawaited(_hazirla()),
                )
              else
                VideoYuzeyi(
                  denetleyici: c,
                  tamEkranda: true,
                  onTamEkran: () => Navigator.pop(context),
                  // Yan dururken çentik solda, hareket çubuğu sağda kalır.
                  kenar: _yan
                      ? EdgeInsets.only(left: kenar.top, right: kenar.bottom, bottom: 8)
                      : EdgeInsets.only(bottom: kenar.bottom + 8),
                ),
              Positioned(
                top: (_yan ? 0 : kenar.top) + 6,
                left: (_yan ? kenar.top : 0) + 6,
                child: _UstDugme(
                  ikon: Icons.close_rounded,
                  ipucu: 'Kapat',
                  onTap: () => Navigator.pop(context),
                ),
              ),
              if (yatay)
                Positioned(
                  top: (_yan ? 0 : kenar.top) + 6,
                  right: (_yan ? kenar.bottom : 0) + 6,
                  child: _UstDugme(
                    ikon: Icons.screen_rotation_rounded,
                    ipucu: _yan ? 'Dik göster' : 'Yan çevir',
                    onTap: _yanCevir,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _UstDugme extends StatelessWidget {
  const _UstDugme({required this.ikon, required this.ipucu, required this.onTap});
  final IconData ikon;
  final String ipucu;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => IconButton(
        onPressed: onTap,
        tooltip: ipucu,
        constraints: const BoxConstraints.tightFor(width: 46, height: 46),
        style: IconButton.styleFrom(backgroundColor: Colors.black38),
        icon: Icon(ikon, color: Colors.white, size: 24),
      );
}
