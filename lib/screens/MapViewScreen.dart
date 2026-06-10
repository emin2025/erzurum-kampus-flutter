import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

class MapViewScreen extends StatefulWidget {
  const MapViewScreen({
    super.key,
    required this.lat,
    required this.lng,
    required this.label,
    this.isKayipEsya = false,
  });

  final double lat;
  final double lng;
  final String label;
  final bool isKayipEsya;

  @override
  State<MapViewScreen> createState() => _MapViewScreenState();
}

class _MapViewScreenState extends State<MapViewScreen>
    with SingleTickerProviderStateMixin {
  late final MapController _mapCtrl;
  late final AnimationController _pinAnim;
  late final Animation<double> _pinBounce;

  List<Color> get _gradient => widget.isKayipEsya
      ? [const Color(0xFFF59E0B), const Color(0xFFEF4444)]
      : [const Color(0xFF4F46E5), const Color(0xFF7C3AED)];

  Color get _accent =>
      widget.isKayipEsya ? const Color(0xFFF59E0B) : const Color(0xFF4F46E5);

  @override
  void initState() {
    super.initState();
    _mapCtrl = MapController();
    _pinAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _pinBounce = CurvedAnimation(parent: _pinAnim, curve: Curves.elasticOut);
    WidgetsBinding.instance
        .addPostFrameCallback((_) => _pinAnim.forward());
  }

  @override
  void dispose() {
    _pinAnim.dispose();
    super.dispose();
  }

  Future<void> _openNativeMaps() async {
    HapticFeedback.mediumImpact();
    final lat   = widget.lat;
    final lng   = widget.lng;
    final label = Uri.encodeComponent(widget.label);
    final Uri iosUri      = Uri.parse('maps://?daddr=$lat,$lng&dirflg=d');
    final Uri androidUri  = Uri.parse('geo:$lat,$lng?q=$lat,$lng($label)');
    final Uri fallbackUri = Uri.parse(
        'https://www.google.com/maps/dir/?api=1&destination=$lat,$lng');
    try {
      if (Platform.isIOS) {
        if (await canLaunchUrl(iosUri)) {
          await launchUrl(iosUri);
        } else {
          await launchUrl(fallbackUri, mode: LaunchMode.externalApplication);
        }
      } else {
        if (await canLaunchUrl(androidUri)) {
          await launchUrl(androidUri, mode: LaunchMode.externalApplication);
        } else {
          await launchUrl(fallbackUri, mode: LaunchMode.externalApplication);
        }
      }
    } catch (_) {
      await launchUrl(fallbackUri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final target = LatLng(widget.lat, widget.lng);
    final bottom = MediaQuery.of(context).padding.bottom;

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // ── Harita ──────────────────────────────────────────────────────────
          FlutterMap(
            mapController: _mapCtrl,
            options: MapOptions(
              initialCenter: target,
              initialZoom: 16.5,
              minZoom: 4,
              maxZoom: 19,
            ),
            children: [
              TileLayer(
                urlTemplate:
                    'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.extrour.erzurumkampus',
              ),
              MarkerLayer(
                markers: [
                  Marker(
                    point: target,
                    width: 40,
                    height: 50,
                    alignment: Alignment.topCenter,
                    child: ScaleTransition(
                      scale: _pinBounce,
                      alignment: Alignment.bottomCenter,
                      child: _MapPin(gradient: _gradient),
                    ),
                  ),
                ],
              ),
            ],
          ),

          // ── Üst: geri butonu + başlık ────────────────────────────────────
          Positioned(
            top: MediaQuery.of(context).padding.top + 8,
            left: 12,
            right: 12,
            child: Row(
              children: [
                // Geri butonu
                GestureDetector(
                  onTap: () => Navigator.pop(context),
                  child: Container(
                    width: 40, height: 40,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                            color: Colors.black.withValues(alpha: 0.18),
                            blurRadius: 10,
                            offset: const Offset(0, 3))
                      ],
                    ),
                    child: const Icon(Icons.arrow_back_ios_new_rounded,
                        size: 18, color: Color(0xFF1E1B4B)),
                  ),
                ),
                const SizedBox(width: 10),
                // Konum etiketi
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [
                        BoxShadow(
                            color: Colors.black.withValues(alpha: 0.15),
                            blurRadius: 10,
                            offset: const Offset(0, 3))
                      ],
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.location_on_rounded,
                            size: 16, color: _accent),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            widget.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF1E1B4B),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          // ── Alt panel: koordinatlar + yol tarifi butonu ──────────────────
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              padding: EdgeInsets.fromLTRB(20, 20, 20, bottom + 20),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                boxShadow: [
                  BoxShadow(
                      color: Color(0x22000000),
                      blurRadius: 20,
                      offset: Offset(0, -4))
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Koordinat bilgisi
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '${widget.lat.toStringAsFixed(5)}°N, '
                          '${widget.lng.toStringAsFixed(5)}°E',
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF64748B),
                            fontFamily: 'monospace',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // Yol Tarifi Al butonu
                  GestureDetector(
                    onTap: _openNativeMaps,
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                            colors: _gradient,
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight),
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                              color: _gradient.first.withValues(alpha: 0.40),
                              blurRadius: 14,
                              offset: const Offset(0, 5))
                        ],
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: const [
                          Icon(Icons.navigation_rounded,
                              color: Colors.white, size: 20),
                          SizedBox(width: 8),
                          Text(
                            'Yol Tarifi Al',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.3,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Pin widget ────────────────────────────────────────────────────────────────
class _MapPin extends StatelessWidget {
  const _MapPin({required this.gradient});
  final List<Color> gradient;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 40, height: 40,
          decoration: BoxDecoration(
            gradient: LinearGradient(
                colors: gradient,
                begin: Alignment.topLeft,
                end: Alignment.bottomRight),
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                  color: gradient.first.withValues(alpha: 0.5),
                  blurRadius: 12,
                  spreadRadius: 2,
                  offset: const Offset(0, 4))
            ],
          ),
          child: const Icon(Icons.location_on_rounded,
              color: Colors.white, size: 22),
        ),
        // Pin kuyruğu
        CustomPaint(
          size: const Size(12, 10),
          painter: _PinTailPainter(color: gradient.last),
        ),
      ],
    );
  }
}

class _PinTailPainter extends CustomPainter {
  const _PinTailPainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    final path = ui.Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_PinTailPainter old) => old.color != color;
}
