import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  Sabitler
// ─────────────────────────────────────────────────────────────────────────────

const _kErzurum = LatLng(39.9057, 41.2665);
const _kNavy    = Color(0xFF1E1B4B);
const _kSlate   = Color(0xFF64748B);

// ─────────────────────────────────────────────────────────────────────────────
//  MapPickerScreen — Tam Ekran Harita Seçici
//  Döndürür: LatLng? (kullanıcı seçtiyse dolu, iptal ettiyse null)
// ─────────────────────────────────────────────────────────────────────────────

class MapPickerScreen extends StatefulWidget {
  const MapPickerScreen({super.key, this.initialPosition, this.isKayipEsya = true});

  final LatLng? initialPosition;
  final bool    isKayipEsya;

  @override
  State<MapPickerScreen> createState() => _MapPickerScreenState();
}

class _MapPickerScreenState extends State<MapPickerScreen> {

  late final MapController _mapCtrl;

  LatLng _center      = _kErzurum;
  bool   _gpsLoading  = false;

  // Arama
  final _searchCtrl  = TextEditingController();
  final _searchFocus = FocusNode();
  List<_Place> _places   = [];
  bool         _searching = false;
  Timer?       _debounce;

  List<Color> get _gradient => widget.isKayipEsya
      ? [const Color(0xFFF59E0B), const Color(0xFFEF4444)]
      : [const Color(0xFF4F46E5), const Color(0xFF7C3AED)];

  Color get _pinColor => widget.isKayipEsya
      ? const Color(0xFFF59E0B)
      : const Color(0xFF6366F1);

  @override
  void initState() {
    super.initState();
    _mapCtrl = MapController();
    _center  = widget.initialPosition ?? _kErzurum;
  }

  @override
  void dispose() {
    _mapCtrl.dispose();
    _searchCtrl.dispose();
    _searchFocus.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  // ── GPS ────────────────────────────────────────────────────────────────────

  Future<void> _goToGPS() async {
    setState(() => _gpsLoading = true);
    HapticFeedback.lightImpact();

    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    if (perm == LocationPermission.denied ||
        perm == LocationPermission.deniedForever) {
      if (mounted) setState(() => _gpsLoading = false);
      return;
    }

    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      ).timeout(const Duration(seconds: 12));

      final ll = LatLng(pos.latitude, pos.longitude);
      _mapCtrl.move(ll, 17);
      if (mounted) {
        setState(() { _center = ll; _gpsLoading = false; });
        HapticFeedback.mediumImpact();
      }
    } catch (_) {
      if (mounted) setState(() => _gpsLoading = false);
    }
  }

  // ── Arama ──────────────────────────────────────────────────────────────────

  void _onSearchChanged(String q) {
    _debounce?.cancel();
    if (q.trim().isEmpty) { setState(() => _places = []); return; }
    _debounce = Timer(
      const Duration(milliseconds: 600),
      () => _doSearch(q.trim()),
    );
  }

  Future<void> _doSearch(String q) async {
    if (!mounted) return;
    setState(() => _searching = true);
    try {
      final uri = Uri.parse(
        'https://nominatim.openstreetmap.org/search'
        '?q=${Uri.encodeComponent("$q Erzurum Türkiye")}'
        '&format=json&limit=6&accept-language=tr',
      );
      final resp = await http.get(uri, headers: {
        'User-Agent': 'ErzurumKampus/1.0 (emsilider25@gmail.com)',
      }).timeout(const Duration(seconds: 7));

      if (!mounted) return;
      if (resp.statusCode == 200) {
        final raw = jsonDecode(resp.body) as List;
        setState(() {
          _places = raw.map((r) {
            final full = r['display_name'] as String;
            // Sadece ilk iki parçayı göster
            final label = full.split(',').take(2).join(',').trim();
            return _Place(
              label: label,
              lat:   double.parse(r['lat'] as String),
              lng:   double.parse(r['lon'] as String),
            );
          }).toList();
        });
      }
    } catch (_) {} finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  void _selectPlace(_Place p) {
    final ll = LatLng(p.lat, p.lng);
    _mapCtrl.move(ll, 17);
    setState(() { _center = ll; _places = []; _searchCtrl.clear(); });
    _searchFocus.unfocus();
    HapticFeedback.selectionClick();
  }

  // ── Harita pozisyonu ───────────────────────────────────────────────────────

  void _onPositionChanged(MapCamera camera, bool hasGesture) {
    setState(() => _center = camera.center);
  }

  // ── Onayla ────────────────────────────────────────────────────────────────

  void _confirm() {
    HapticFeedback.mediumImpact();
    Navigator.pop(context, _mapCtrl.camera.center);
  }

  // ══════════════════════════════════════════════════════════════════════════
  //  BUILD
  // ══════════════════════════════════════════════════════════════════════════

  @override
  Widget build(BuildContext context) {
    final bottomPad = MediaQuery.of(context).padding.bottom;
    final topPad    = MediaQuery.of(context).padding.top;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        body: Stack(
          children: [

            // ── Harita ─────────────────────────────────────────────────────
            FlutterMap(
              mapController: _mapCtrl,
              options: MapOptions(
                initialCenter: _center,
                initialZoom:   14.5,
                maxZoom:       19,
                minZoom:       4,
                onPositionChanged: _onPositionChanged,
                onTap: (_, __) {
                  if (_places.isNotEmpty) setState(() => _places = []);
                  _searchFocus.unfocus();
                },
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.extrour.erzurumkampus',
                  maxZoom: 19,
                ),
              ],
            ),

            // ── Merkez Pin — kuyruk ucu tam ekran merkezinde = kaydedilen koordinat ──
            // FractionalTranslation(-0.5 y) → widget'ı kendi yüksekliğinin yarısı
            // kadar yukarı kaydırır, böylece BOTTOM (kuyruk ucu) = ekran merkezi.
            IgnorePointer(
              child: Align(
                alignment: Alignment.center,
                child: FractionalTranslation(
                  translation: const Offset(0, -0.5),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 40, height: 40,
                        decoration: BoxDecoration(
                          color: _pinColor,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2.5),
                          boxShadow: [
                            BoxShadow(
                                color: _pinColor.withValues(alpha: 0.50),
                                blurRadius: 16,
                                spreadRadius: 2,
                                offset: const Offset(0, 2)),
                          ],
                        ),
                        child: const Icon(Icons.location_on_rounded,
                            color: Colors.white, size: 22),
                      ),
                      CustomPaint(
                        size: const Size(12, 10),
                        painter: _PinTailPainter(color: _pinColor),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // ── Üst bar: geri + arama ─────────────────────────────────────
            Positioned(
              top: 0, left: 0, right: 0,
              child: GestureDetector(
                onTap: () => _searchFocus.unfocus(),
                child: Container(
                  padding: EdgeInsets.fromLTRB(16, topPad + 10, 16, 16),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.white,
                        Colors.white.withValues(alpha: 0.92),
                        Colors.white.withValues(alpha: 0),
                      ],
                      stops: const [0, 0.7, 1],
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Geri + arama row
                      Row(
                        children: [
                          GestureDetector(
                            onTap: () => Navigator.pop(context),
                            child: Container(
                              width: 42, height: 42,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.12),
                                      blurRadius: 10,
                                      offset: const Offset(0, 2))
                                ],
                              ),
                              child: const Icon(Icons.arrow_back_ios_new_rounded,
                                  size: 18, color: _kNavy),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Container(
                              height: 48,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(16),
                                boxShadow: [
                                  BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.10),
                                      blurRadius: 14,
                                      offset: const Offset(0, 3))
                                ],
                              ),
                              child: TextFormField(
                                controller: _searchCtrl,
                                focusNode: _searchFocus,
                                onChanged: _onSearchChanged,
                                style: const TextStyle(
                                    fontSize: 14, color: _kNavy),
                                decoration: InputDecoration(
                                  hintText: 'Konum ara (ör: ETÜ, Kütüphane)...',
                                  hintStyle: const TextStyle(
                                      fontSize: 13,
                                      color: Color(0xFFCBD5E1)),
                                  prefixIcon: const Icon(Icons.search_rounded,
                                      size: 20,
                                      color: Color(0xFFCBD5E1)),
                                  suffixIcon: _searching
                                      ? const Padding(
                                          padding: EdgeInsets.all(13),
                                          child: SizedBox(
                                            width: 18, height: 18,
                                            child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                                color: Color(0xFF6366F1)),
                                          ),
                                        )
                                      : _searchCtrl.text.isNotEmpty
                                          ? IconButton(
                                              icon: const Icon(
                                                  Icons.close_rounded,
                                                  size: 16,
                                                  color: Color(0xFFCBD5E1)),
                                              onPressed: () {
                                                _searchCtrl.clear();
                                                setState(() => _places = []);
                                              },
                                            )
                                          : null,
                                  border: InputBorder.none,
                                  contentPadding:
                                      const EdgeInsets.symmetric(vertical: 14),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),

                      // Arama sonuçları
                      if (_places.isNotEmpty)
                        Container(
                          margin: const EdgeInsets.fromLTRB(52, 6, 0, 0),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            boxShadow: [
                              BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.10),
                                  blurRadius: 16,
                                  offset: const Offset(0, 4))
                            ],
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(16),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: _places.asMap().entries.map((e) {
                                final p = e.value;
                                final isLast = e.key == _places.length - 1;
                                return GestureDetector(
                                  onTap: () => _selectPlace(p),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 14, vertical: 12),
                                    decoration: BoxDecoration(
                                      border: isLast
                                          ? null
                                          : const Border(
                                              bottom: BorderSide(
                                                  color: Color(0xFFF1F5F9))),
                                    ),
                                    child: Row(
                                      children: [
                                        const Icon(Icons.place_rounded,
                                            size: 16,
                                            color: Color(0xFF6366F1)),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(p.label,
                                              style: const TextStyle(
                                                  fontSize: 13,
                                                  color: _kNavy),
                                              maxLines: 1,
                                              overflow:
                                                  TextOverflow.ellipsis),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),

            // ── GPS butonu ─────────────────────────────────────────────────
            Positioned(
              right: 16,
              bottom: bottomPad + 152,
              child: GestureDetector(
                onTap: _gpsLoading ? null : _goToGPS,
                child: Container(
                  width: 50, height: 50,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                          color: Colors.black.withValues(alpha: 0.16),
                          blurRadius: 14,
                          offset: const Offset(0, 4))
                    ],
                  ),
                  child: _gpsLoading
                      ? const Center(
                          child: SizedBox(
                            width: 22, height: 22,
                            child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                                color: Color(0xFF6366F1)),
                          ),
                        )
                      : const Icon(Icons.my_location_rounded,
                          color: Color(0xFF6366F1), size: 24),
                ),
              ),
            ),

            // ── Alt onay paneli ─────────────────────────────────────────────
            Positioned(
              bottom: 0, left: 0, right: 0,
              child: Container(
                padding: EdgeInsets.fromLTRB(20, 18, 20, bottomPad + 20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(28)),
                  boxShadow: [
                    BoxShadow(
                        color: Colors.black.withValues(alpha: 0.12),
                        blurRadius: 24,
                        offset: const Offset(0, -4))
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // İpucu
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 9),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(10),
                        border:
                            Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: const [
                          Icon(Icons.open_with_rounded,
                              size: 14, color: _kSlate),
                          SizedBox(width: 7),
                          Text('Haritayı sürükle, pini konuma getir',
                              style: TextStyle(
                                  fontSize: 12, color: _kSlate)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),

                    // Koordinat göstergesi
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.gps_fixed_rounded,
                            size: 13, color: Color(0xFF6366F1)),
                        const SizedBox(width: 6),
                        Text(
                          '${_center.latitude.toStringAsFixed(5)}°N, '
                          '${_center.longitude.toStringAsFixed(5)}°E',
                          style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: _kNavy),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Onayla butonu
                    GestureDetector(
                      onTap: _confirm,
                      child: Container(
                        height: 54,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                              colors: _gradient,
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight),
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: [
                            BoxShadow(
                                color: _gradient.first.withValues(alpha: 0.42),
                                blurRadius: 18,
                                offset: const Offset(0, 7)),
                          ],
                        ),
                        child: const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.check_circle_rounded,
                                color: Colors.white, size: 20),
                            SizedBox(width: 10),
                            Text('Bu Konumu Seç',
                                style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800)),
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
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  Nominatim arama sonucu
// ─────────────────────────────────────────────────────────────────────────────

class _Place {
  final String label;
  final double lat;
  final double lng;
  const _Place({required this.label, required this.lat, required this.lng});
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
