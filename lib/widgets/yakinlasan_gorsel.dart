import 'package:flutter/material.dart';

/// İki parmakla ya da çift dokunuşla yakınlaşan içerik.
///
/// Parmaklar yakınlaştırırken ve içerik yakınlaşmışken [yakinlik] `true`
/// bildirir: sayfalı galeriler bu sırada yana kaydırmayı kapatır. (Eskiden
/// yakınlaşmış bir not sayfasında gezinmeye çalışınca sayfa değişiyordu.)
class YakinlasanGorsel extends StatefulWidget {
  const YakinlasanGorsel({
    super.key,
    required this.child,
    this.yakinlik,
    this.enFazla = 4,
  });

  final Widget child;
  final ValueChanged<bool>? yakinlik;
  final double enFazla;

  @override
  State<YakinlasanGorsel> createState() => _YakinlasanGorselState();
}

class _YakinlasanGorselState extends State<YakinlasanGorsel>
    with SingleTickerProviderStateMixin {
  static const _ciftDokunusOlcegi = 2.6;

  final _donusum = TransformationController();
  late final AnimationController _gecis = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 240),
  );
  Animation<Matrix4>? _hareket;
  Offset _dokunulan = Offset.zero;
  int _parmak = 0;
  bool _bildirilen = false;

  bool get _yakin => _donusum.value.getMaxScaleOnAxis() > 1.02;

  @override
  void initState() {
    super.initState();
    _donusum.addListener(_bildir);
    _gecis.addListener(() {
      final h = _hareket;
      if (h != null) _donusum.value = h.value;
    });
  }

  @override
  void dispose() {
    _gecis.dispose();
    _donusum.dispose();
    super.dispose();
  }

  void _bildir() {
    final durum = _yakin || _parmak > 1;
    if (durum == _bildirilen) return;
    _bildirilen = durum;
    widget.yakinlik?.call(durum);
  }

  void _parmakDegisti(int fark) {
    _parmak = (_parmak + fark).clamp(0, 10);
    _bildir();
  }

  void _ciftDokunus() {
    const s = _ciftDokunusOlcegi;
    // Dokunulan nokta yerinde kalacak biçimde yakınlaş; yakınsa eski boya dön.
    final hedef = _yakin
        ? Matrix4.identity()
        : (Matrix4.diagonal3Values(s, s, 1)
          ..setTranslationRaw(
              _dokunulan.dx * (1 - s), _dokunulan.dy * (1 - s), 0));
    _hareket = Matrix4Tween(begin: _donusum.value, end: hedef)
        .animate(CurvedAnimation(parent: _gecis, curve: Curves.easeOutCubic));
    _gecis.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => _parmakDegisti(1),
      onPointerUp: (_) => _parmakDegisti(-1),
      onPointerCancel: (_) => _parmakDegisti(-1),
      child: GestureDetector(
        onDoubleTapDown: (d) => _dokunulan = d.localPosition,
        onDoubleTap: _ciftDokunus,
        child: InteractiveViewer(
          transformationController: _donusum,
          minScale: 1,
          maxScale: widget.enFazla,
          onInteractionStart: (_) => _gecis.stop(),
          child: SizedBox.expand(child: widget.child),
        ),
      ),
    );
  }
}
