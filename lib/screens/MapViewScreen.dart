import 'dart:async';
import 'dart:io';

import 'package:erzurum_kampus/theme/app_colors.dart';
import 'package:erzurum_kampus/widgets/harita_parcalari.dart';
import 'package:erzurum_kampus/widgets/kampus_bildirim.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

/// İlanın yerini haritada gösterir ve telefonun harita uygulamasında yol
/// tarifi açar.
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
  final _harita = MapController();
  late final _hedef = LatLng(widget.lat, widget.lng);

  // İğne, sayfa açılınca yerine konar.
  late final _pin = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );
  late final _pinEgrisi = CurvedAnimation(
    parent: _pin,
    curve: Curves.easeOutBack,
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (MediaQuery.disableAnimationsOf(context)) {
        _pin.value = 1;
      } else {
        _pin.forward();
      }
    });
  }

  @override
  void dispose() {
    _pinEgrisi.dispose();
    _pin.dispose();
    _harita.dispose();
    super.dispose();
  }

  Future<void> _yolTarifi() async {
    HapticFeedback.mediumImpact();
    final yer = '${widget.lat},${widget.lng}';
    final etiket = Uri.encodeComponent(widget.label);
    final adresler = [
      Platform.isIOS
          ? Uri.parse('maps://?daddr=$yer&dirflg=d')
          : Uri.parse('geo:$yer?q=$yer($etiket)'),
      Uri.parse('https://www.google.com/maps/dir/?api=1&destination=$yer'),
    ];
    for (final adres in adresler) {
      try {
        if (await launchUrl(adres, mode: LaunchMode.externalApplication)) {
          return;
        }
      } catch (e) {
        debugPrint('Harita açılamadı: $e');
      }
    }
    KampusToast.uyari(
      'Harita uygulaması açılamadı',
      mesaj: 'Telefonunda bir harita uygulaması olduğundan emin ol.',
      ikon: Icons.map_outlined,
    );
  }

  @override
  Widget build(BuildContext context) {
    final gecis = haritaGecisi(kayipEsya: widget.isKayipEsya);
    final kenar = MediaQuery.paddingOf(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: context.isDark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: context.kcSurf,
        body: Column(
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  FlutterMap(
                    mapController: _harita,
                    options: MapOptions(
                      initialCenter: _hedef,
                      initialZoom: 16.5,
                      minZoom: 5,
                      maxZoom: 19,
                      backgroundColor: context.kcAlan,
                    ),
                    children: [
                      const HaritaKatmani(),
                      MarkerLayer(
                        markers: [
                          Marker(
                            point: _hedef,
                            width: HaritaPini.boyut.width,
                            height: HaritaPini.boyut.height,
                            alignment: Alignment.topCenter,
                            child: ScaleTransition(
                              scale: _pinEgrisi,
                              alignment: Alignment.bottomCenter,
                              child: HaritaPini(gecis: gecis),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const Positioned(left: 4, bottom: 18, child: HaritaKaynagi()),
                  Positioned(
                    right: 16,
                    bottom: 34,
                    child: HaritaDugmesi(
                      ikon: Icons.center_focus_strong_rounded,
                      ipucu: 'İlanın yerine dön',
                      onTap: () => _harita.move(_hedef, 16.5),
                    ),
                  ),
                  Positioned(
                    top: kenar.top + 10,
                    left: 12,
                    child: HaritaDugmesi(
                      ikon: Icons.arrow_back_ios_new_rounded,
                      ipucu: 'Geri',
                      onTap: () => Navigator.pop(context),
                    ),
                  ),
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: Container(
                      height: 24,
                      decoration: BoxDecoration(
                        color: context.kcSurf,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(24),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, kenar.bottom + 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.location_on_rounded,
                        size: 20,
                        color: gecis.first,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          widget.label,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 16,
                            height: 1.3,
                            fontWeight: FontWeight.w700,
                            color: context.kcText,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  HaritaAnaDugmesi(
                    ikon: Icons.navigation_rounded,
                    etiket: 'Yol Tarifi Al',
                    gecis: gecis,
                    onTap: () => unawaited(_yolTarifi()),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
