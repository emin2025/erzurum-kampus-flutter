import 'dart:async';
import 'dart:ui' as ui;

import 'package:erzurum_kampus/theme/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

// Harita seçici ile harita görünümünün ortak parçaları.

/// Haritanın açılış yeri: Erzurum merkez.
const erzurumMerkez = LatLng(39.9057, 41.2665);

/// Kayıp eşyada kehribar, diğer ilanlarda uygulamanın moru.
List<Color> haritaGecisi({required bool kayipEsya}) => kayipEsya
    ? const [Color(0xFFF59E0B), Color(0xFFEF4444)]
    : const [Color(0xFF4F46E5), Color(0xFF7C3AED)];

/// OpenStreetMap döşemeleri. Koyu temada açıklık ters çevrilir; suyun mavisi,
/// parkın yeşili kendi renginde kalır.
class HaritaKatmani extends StatelessWidget {
  const HaritaKatmani({super.key});

  /// Testler internete çıkmasın diye.
  @visibleForTesting
  static TileProvider? testSaglayici;

  static const _gece = ColorFilter.matrix(<double>[
    0.52, -1.29, -0.13, 0, 238, //
    -0.38, -0.39, -0.13, 0, 238, //
    -0.38, -1.29, 0.77, 0, 238, //
    0, 0, 0, 1, 0,
  ]);

  @override
  Widget build(BuildContext context) {
    final katman = TileLayer(
      urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
      userAgentPackageName: 'com.extrour.erzurumkampus',
      maxZoom: 19,
      tileProvider: testSaglayici,
    );
    return context.isDark
        ? ColorFiltered(colorFilter: _gece, child: katman)
        : katman;
  }
}

/// Harita verisinin kaynağı; OpenStreetMap'in kullanım koşulu gereği
/// haritanın üstünde durur.
class HaritaKaynagi extends StatelessWidget {
  const HaritaKaynagi({super.key});

  Future<void> _ac() async {
    try {
      await launchUrl(
        Uri.parse('https://www.openstreetmap.org/copyright'),
        mode: LaunchMode.externalApplication,
      );
    } catch (e) {
      debugPrint('Harita kaynağı açılamadı: $e');
    }
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: () => unawaited(_ac()),
    child: Padding(
      padding: const EdgeInsets.all(8),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: context.kcSurf.withValues(alpha: 0.85),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          child: Text(
            '© OpenStreetMap',
            style: TextStyle(fontSize: 10.5, color: context.kcSub),
          ),
        ),
      ),
    ),
  );
}

/// Ucu gösterdiği noktaya değen harita iğnesi (40 × 50).
class HaritaPini extends StatelessWidget {
  const HaritaPini({super.key, required this.gecis});

  static const boyut = Size(40, 50);

  final List<Color> gecis;

  @override
  Widget build(BuildContext context) => SizedBox.fromSize(
    size: boyut,
    child: Column(
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: gecis,
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 2.5),
            boxShadow: [
              BoxShadow(
                color: gecis.last.withValues(alpha: 0.45),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: const Icon(
            Icons.location_on_rounded,
            color: Colors.white,
            size: 21,
          ),
        ),
        CustomPaint(
          size: const Size(12, 10),
          painter: _KuyrukCizici(gecis.last),
        ),
      ],
    ),
  );
}

class _KuyrukCizici extends CustomPainter {
  const _KuyrukCizici(this.renk);
  final Color renk;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawPath(
    ui.Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close(),
    Paint()..color = renk,
  );

  @override
  bool shouldRepaint(_KuyrukCizici eski) => eski.renk != renk;
}

/// Haritanın üstünde duran yuvarlak düğme.
class HaritaDugmesi extends StatelessWidget {
  const HaritaDugmesi({
    super.key,
    required this.ikon,
    required this.ipucu,
    required this.onTap,
    this.bekliyor = false,
    this.vurgulu = false,
  });

  final IconData ikon;
  final String ipucu;
  final VoidCallback onTap;
  final bool bekliyor;
  final bool vurgulu;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: ipucu,
    child: Material(
      color: context.kcSurf,
      shape: CircleBorder(
        side: context.isDark
            ? BorderSide(color: context.kcBord)
            : BorderSide.none,
      ),
      elevation: context.isDark ? 0 : 4,
      shadowColor: const Color(0x551E1B4B),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: bekliyor ? null : onTap,
        child: SizedBox.square(
          dimension: 48,
          child: bekliyor
              ? Padding(
                  padding: const EdgeInsets.all(14),
                  child: CircularProgressIndicator(
                    strokeWidth: 2.4,
                    color: context.kcVurgu,
                  ),
                )
              : Icon(
                  ikon,
                  size: 22,
                  color: vurgulu ? context.kcVurgu : context.kcText,
                ),
        ),
      ),
    ),
  );
}

/// Ekranın altındaki ana düğme: dolu geçiş, beyaz yazı.
class HaritaAnaDugmesi extends StatelessWidget {
  const HaritaAnaDugmesi({
    super.key,
    required this.ikon,
    required this.etiket,
    required this.gecis,
    required this.onTap,
  });

  final IconData ikon;
  final String etiket;
  final List<Color> gecis;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        colors: gecis,
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      borderRadius: BorderRadius.circular(16),
      boxShadow: [
        BoxShadow(
          color: gecis.first.withValues(alpha: 0.35),
          blurRadius: 16,
          offset: const Offset(0, 6),
        ),
      ],
    ),
    child: Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: 54,
            minWidth: double.infinity,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(ikon, color: Colors.white, size: 20),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  etiket,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
