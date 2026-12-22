import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/app_colors.dart';
import '../../widgets/durum_gorunumleri.dart';
import 'sohbet_renkleri.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  Sohbet ekranının küçük parçaları
// ─────────────────────────────────────────────────────────────────────────────

/// Mesajlar gelene kadar balon biçiminde yer tutucular.
class SohbetIskeleti extends StatelessWidget {
  const SohbetIskeleti({super.key});

  static const _balonlar = [
    (benden: true, en: 0.42, boy: 40.0),
    (benden: false, en: 0.58, boy: 58.0),
    (benden: false, en: 0.36, boy: 40.0),
    (benden: true, en: 0.62, boy: 58.0),
    (benden: false, en: 0.5, boy: 40.0),
    (benden: true, en: 0.34, boy: 40.0),
  ];

  @override
  Widget build(BuildContext context) => IskeletNabzi(
    child: ListView(
      reverse: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
      children: [
        for (final b in _balonlar)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Align(
              alignment: b.benden
                  ? Alignment.centerRight
                  : Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: b.en,
                child: IskeletKutu(boy: b.boy, yaricap: 18),
              ),
            ),
          ),
      ],
    ),
  );
}

class GunBasligi extends StatelessWidget {
  const GunBasligi({super.key, required this.metin});

  final String metin;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(0, 10, 0, 14),
    child: Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: context.isDark ? context.kcSurf2 : const Color(0xFFE8EBF4),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          metin,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: context.kcSub,
          ),
        ),
      ),
    ),
  );
}

/// Bağlantı bir süre gelmezse başlığın altında beliren ince şerit. Kısa
/// kopmalarda görünüp kaybolmasın diye biraz bekler.
class BaglantiSeridi extends StatefulWidget {
  const BaglantiSeridi({super.key, required this.kopuk});

  final bool kopuk;

  @override
  State<BaglantiSeridi> createState() => _BaglantiSeridiState();
}

class _BaglantiSeridiState extends State<BaglantiSeridi> {
  Timer? _bekleme;
  bool _goster = false;

  @override
  void initState() {
    super.initState();
    _ayarla();
  }

  @override
  void didUpdateWidget(BaglantiSeridi eski) {
    super.didUpdateWidget(eski);
    if (eski.kopuk != widget.kopuk) _ayarla();
  }

  void _ayarla() {
    _bekleme?.cancel();
    if (!widget.kopuk) {
      _goster = false;
      return;
    }
    _bekleme = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _goster = true);
    });
  }

  @override
  void dispose() {
    _bekleme?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedSize(
    duration: const Duration(milliseconds: 200),
    curve: Curves.easeOut,
    alignment: Alignment.topCenter,
    child: !_goster
        ? const SizedBox(width: double.infinity)
        : Container(
            width: double.infinity,
            color: context.isDark
                ? const Color(0xFF2A1F0A)
                : const Color(0xFFFFF7ED),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
            child: Row(
              children: [
                Icon(
                  Icons.wifi_off_rounded,
                  size: 17,
                  color: context.isDark
                      ? const Color(0xFFFBBF24)
                      : const Color(0xFF9A3412),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    'Bağlantı bekleniyor. Yazdıkların internet gelince gider.',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: context.isDark
                          ? const Color(0xFFFBBF24)
                          : const Color(0xFF9A3412),
                    ),
                  ),
                ),
              ],
            ),
          ),
  );
}

/// Yukarı kaydırınca beliren "en alta in" düğmesi. O sırada yeni mesaj
/// gelirse sayısını gösterir.
class AsagiDugmesi extends StatelessWidget {
  const AsagiDugmesi({
    super.key,
    required this.gorunur,
    required this.yeni,
    required this.onTap,
  });

  final ValueNotifier<bool> gorunur;
  final ValueNotifier<int> yeni;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([gorunur, yeni]),
    builder: (context, _) {
      final acik = gorunur.value;
      final adet = yeni.value;
      return IgnorePointer(
        ignoring: !acik,
        child: AnimatedScale(
          scale: acik ? 1 : 0.8,
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutCubic,
          child: AnimatedOpacity(
            opacity: acik ? 1 : 0,
            duration: const Duration(milliseconds: 160),
            child: ExcludeSemantics(
              excluding: !acik,
              child: Badge(
                isLabelVisible: adet > 0,
                label: Text(adet > 9 ? '9+' : '$adet'),
                backgroundColor: const Color(0xFFDC2626),
                child: Material(
                  color: context.sohbetGelen,
                  elevation: 3,
                  shadowColor: Colors.black38,
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: onTap,
                    child: Tooltip(
                      message: 'Son mesaja git',
                      child: SizedBox.square(
                        dimension: 44,
                        child: Icon(
                          Icons.keyboard_arrow_down_rounded,
                          color: context.sohbetVurgu,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

/// Karşı taraf yazarken listenin altında beliren üç noktalı balon.
class YaziyorBalonu extends StatelessWidget {
  const YaziyorBalonu({super.key});

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: Semantics(
      label: 'Yazıyor',
      child: Container(
        margin: const EdgeInsets.fromLTRB(14, 2, 14, 8),
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
        decoration: BoxDecoration(
          color: context.sohbetGelen,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(18),
            topRight: Radius.circular(18),
            bottomRight: Radius.circular(18),
            bottomLeft: Radius.circular(5),
          ),
        ),
        child: const _Noktalar(),
      ),
    ),
  );
}

class _Noktalar extends StatefulWidget {
  const _Noktalar();

  @override
  State<_Noktalar> createState() => _NoktalarState();
}

class _NoktalarState extends State<_Noktalar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (context, _) => Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 4,
      children: [
        for (var i = 0; i < 3; i++)
          Transform.translate(
            // Her nokta sırayla bir kez yükselip iner.
            offset: Offset(
              0,
              -4 * math.max(0, math.sin((_c.value - i * 0.14) * 2 * math.pi)),
            ),
            child: Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: context.kcMuted,
                shape: BoxShape.circle,
              ),
            ),
          ),
      ],
    ),
  );
}

/// Mesajı sağa kaydırınca yanıtlar. Geri itilirse vazgeçilmiş sayılır.
class KaydirarakYanitla extends StatefulWidget {
  const KaydirarakYanitla({
    super.key,
    required this.etkin,
    required this.onYanit,
    required this.child,
  });

  final bool etkin;
  final VoidCallback onYanit;
  final Widget child;

  @override
  State<KaydirarakYanitla> createState() => _KaydirarakYanitlaState();
}

class _KaydirarakYanitlaState extends State<KaydirarakYanitla>
    with SingleTickerProviderStateMixin {
  static const _esik = 0.6;
  static const _mesafe = 84.0;

  // İlk kaydırmada kurulur: çoğu mesaj hiç kaydırılmaz.
  AnimationController? _c;
  bool _hazir = false;

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  void _basla(DragStartDetails _) {
    if (_c == null) setState(() => _c = AnimationController(vsync: this));
    _c!.stop();
    _hazir = false;
  }

  void _surukle(DragUpdateDetails d) {
    final c = _c;
    if (c == null) return;
    c.value = (c.value + d.delta.dx / _mesafe).clamp(0.0, 1.0);
    final hazir = c.value >= _esik;
    if (hazir && !_hazir) HapticFeedback.selectionClick();
    _hazir = hazir;
  }

  void _bitir({required bool birakildi}) {
    if (birakildi && _hazir) widget.onYanit();
    _hazir = false;
    _c?.animateTo(
      0,
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    return GestureDetector(
      onHorizontalDragStart: widget.etkin ? _basla : null,
      onHorizontalDragUpdate: widget.etkin ? _surukle : null,
      onHorizontalDragEnd: widget.etkin ? (_) => _bitir(birakildi: true) : null,
      onHorizontalDragCancel: widget.etkin
          ? () => _bitir(birakildi: false)
          : null,
      child: c == null
          ? widget.child
          : AnimatedBuilder(
              animation: c,
              child: widget.child,
              builder: (context, child) => Stack(
                children: [
                  if (c.value > 0.02)
                    Positioned.fill(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Opacity(
                          opacity: (c.value / _esik).clamp(0.0, 1.0),
                          child: CircleAvatar(
                            radius: 15,
                            backgroundColor: context.sohbetVurguZemin,
                            child: Icon(
                              Icons.reply_rounded,
                              size: 17,
                              color: context.sohbetVurgu,
                            ),
                          ),
                        ),
                      ),
                    ),
                  Transform.translate(
                    offset: Offset(c.value * 52, 0),
                    child: child,
                  ),
                ],
              ),
            ),
    );
  }
}
