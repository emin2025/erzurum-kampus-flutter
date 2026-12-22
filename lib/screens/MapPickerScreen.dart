import 'dart:async';
import 'dart:convert';

import 'package:erzurum_kampus/core/dostca_hata.dart';
import 'package:erzurum_kampus/services/konum_alici.dart';
import 'package:erzurum_kampus/theme/app_colors.dart';
import 'package:erzurum_kampus/widgets/harita_parcalari.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

/// Haritadan yer seçtirir. İğne ekranın ortasında sabittir, harita altında
/// kaydırılır. Seçilirse [LatLng], vazgeçilirse null döner.
class MapPickerScreen extends StatefulWidget {
  const MapPickerScreen({
    super.key,
    this.initialPosition,
    this.isKayipEsya = true,
  });

  final LatLng? initialPosition;
  final bool isKayipEsya;

  @override
  State<MapPickerScreen> createState() => _MapPickerScreenState();
}

class _MapPickerScreenState extends State<MapPickerScreen> {
  final _harita = MapController();
  final _arama = TextEditingController();
  final _aramaOdagi = FocusNode();

  /// Haritanın ortası. Yalnızca koordinat yazısı dinler: harita kayarken
  /// ekranın geri kalanı yeniden çizilmez.
  late final _merkez = ValueNotifier<LatLng>(
    widget.initialPosition ?? erzurumMerkez,
  );

  bool _konumAliniyor = false;
  bool _araniyor = false;
  int _aramaNo = 0;
  List<_Yer> _yerler = const [];

  /// Arama sonuç vermediğinde listenin yerinde duran açıklama.
  String? _aramaNotu;

  @override
  void dispose() {
    _harita.dispose();
    _arama.dispose();
    _aramaOdagi.dispose();
    _merkez.dispose();
    super.dispose();
  }

  Future<void> _konumumaGit() async {
    if (_konumAliniyor) return;
    HapticFeedback.lightImpact();
    _aramaOdagi.unfocus();
    setState(() => _konumAliniyor = true);
    final yer = await KonumAlici.al();
    if (!mounted) return;
    setState(() => _konumAliniyor = false);
    if (yer != null) _git(yer);
  }

  void _git(LatLng yer) {
    _harita.move(yer, 17);
    HapticFeedback.selectionClick();
  }

  // ── Arama ──────────────────────────────────────────────────────────────────

  void _aramayiTemizle() {
    _aramaNo++;
    setState(() {
      _araniyor = false;
      _yerler = const [];
      _aramaNotu = null;
    });
  }

  /// Ücretsiz arama servisi yazdıkça sorgulamaya izin vermiyor; bu yüzden
  /// klavyedeki "ara" tuşuyla bir kez sorulur.
  Future<void> _ara() async {
    final metin = _arama.text.trim();
    if (metin.length < 2) return;
    final no = ++_aramaNo;
    setState(() {
      _araniyor = true;
      _yerler = const [];
      _aramaNotu = null;
    });

    List<_Yer> bulunan = const [];
    String? not;
    try {
      final yanit = await http
          .get(
            Uri.https('nominatim.openstreetmap.org', '/search', {
              'q': '$metin, Erzurum',
              'format': 'json',
              'limit': '5',
              'countrycodes': 'tr',
              'accept-language': 'tr',
            }),
            headers: const {'User-Agent': 'com.extrour.erzurumkampus'},
          )
          .timeout(const Duration(seconds: 8));
      if (yanit.statusCode != 200) {
        throw http.ClientException('Durum ${yanit.statusCode}');
      }
      bulunan = _Yer.listeden(jsonDecode(utf8.decode(yanit.bodyBytes)));
      if (bulunan.isEmpty) {
        not = '"$metin" bulunamadı. Haritayı kaydırarak da seçebilirsin.';
      }
    } catch (e) {
      debugPrint('Yer aranamadı: $e');
      not = DostcaHata.baglantiMi(e) || e is http.ClientException
          ? 'Arama şu an yanıt vermiyor. Haritayı kaydırarak da seçebilirsin.'
          : DostcaHata.genel;
    }
    if (!mounted || no != _aramaNo) return;
    setState(() {
      _araniyor = false;
      _yerler = bulunan;
      _aramaNotu = not;
    });
  }

  void _yeriSec(_Yer yer) {
    _arama.text = yer.ad;
    _aramaOdagi.unfocus();
    _aramayiTemizle();
    _git(yer.konum);
  }

  void _onayla() {
    HapticFeedback.mediumImpact();
    Navigator.pop(context, _merkez.value);
  }

  // ── Görünüm ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final gecis = haritaGecisi(kayipEsya: widget.isKayipEsya);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: context.isDark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: context.kcSurf,
        // Klavye haritayı daraltıp iğneyi oynatmasın.
        resizeToAvoidBottomInset: false,
        body: Column(
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  FlutterMap(
                    mapController: _harita,
                    options: MapOptions(
                      initialCenter: _merkez.value,
                      initialZoom: widget.initialPosition == null ? 14 : 17,
                      minZoom: 5,
                      maxZoom: 19,
                      backgroundColor: context.kcAlan,
                      onPositionChanged: (kamera, _) =>
                          _merkez.value = kamera.center,
                      onTap: (_, _) {
                        _aramaOdagi.unfocus();
                        if (_yerler.isNotEmpty || _aramaNotu != null) {
                          _aramayiTemizle();
                        }
                      },
                    ),
                    children: const [HaritaKatmani()],
                  ),
                  // İğnenin ucu haritanın tam ortasında = kaydedilen nokta.
                  IgnorePointer(
                    child: Center(
                      child: FractionalTranslation(
                        translation: const Offset(0, -0.5),
                        child: HaritaPini(gecis: gecis),
                      ),
                    ),
                  ),
                  const Positioned(left: 4, bottom: 18, child: HaritaKaynagi()),
                  Positioned(
                    right: 16,
                    bottom: 34,
                    child: HaritaDugmesi(
                      ikon: Icons.my_location_rounded,
                      ipucu: 'Konumuma git',
                      bekliyor: _konumAliniyor,
                      vurgulu: true,
                      onTap: _konumumaGit,
                    ),
                  ),
                  const _PanelKenari(),
                  Positioned(top: 0, left: 0, right: 0, child: _ustCubuk()),
                ],
              ),
            ),
            _altPanel(gecis),
          ],
        ),
      ),
    );
  }

  Widget _ustCubuk() {
    final sonucVar = _yerler.isNotEmpty || _aramaNotu != null;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        12,
        MediaQuery.paddingOf(context).top + 10,
        12,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              HaritaDugmesi(
                ikon: Icons.arrow_back_ios_new_rounded,
                ipucu: 'Geri',
                onTap: () => Navigator.pop(context),
              ),
              const SizedBox(width: 10),
              Expanded(child: _aramaKutusu()),
            ],
          ),
          if (sonucVar) ...[
            const SizedBox(height: 8),
            _Kabarik(
              child: _aramaNotu != null
                  ? Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        _aramaNotu!,
                        style: TextStyle(
                          fontSize: 13.5,
                          height: 1.45,
                          color: context.kcSub,
                        ),
                      ),
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final (i, yer) in _yerler.indexed) ...[
                          if (i > 0) Divider(height: 1, color: context.kcBord),
                          _YerSatiri(yer: yer, onTap: () => _yeriSec(yer)),
                        ],
                      ],
                    ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _aramaKutusu() => _Kabarik(
    child: TextField(
      controller: _arama,
      focusNode: _aramaOdagi,
      textInputAction: TextInputAction.search,
      onSubmitted: (_) => unawaited(_ara()),
      onChanged: (_) {
        if (_yerler.isNotEmpty || _aramaNotu != null || _araniyor) {
          _aramayiTemizle();
        }
      },
      style: TextStyle(fontSize: 14.5, color: context.kcText),
      decoration: InputDecoration(
        filled: false,
        hintText: 'Yer ara (ör. ETÜ Kütüphane)',
        hintStyle: TextStyle(fontSize: 14, color: context.kcMuted),
        prefixIcon: Icon(
          Icons.search_rounded,
          size: 21,
          color: context.kcMuted,
        ),
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        contentPadding: const EdgeInsets.symmetric(vertical: 14),
        suffixIcon: ValueListenableBuilder(
          valueListenable: _arama,
          builder: (context, deger, _) {
            if (_araniyor) {
              return Padding(
                padding: const EdgeInsets.all(15),
                child: SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: context.kcVurgu,
                  ),
                ),
              );
            }
            if (deger.text.isEmpty) return const SizedBox.shrink();
            return IconButton(
              tooltip: 'Aramayı temizle',
              icon: Icon(Icons.close_rounded, size: 19, color: context.kcSub),
              onPressed: () {
                _arama.clear();
                _aramayiTemizle();
              },
            );
          },
        ),
      ),
    ),
  );

  Widget _altPanel(List<Color> gecis) => ColoredBox(
    color: context.kcSurf,
    child: Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        MediaQuery.paddingOf(context).bottom + 18,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Haritayı sürükle, iğneyi yerin üstüne getir',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: context.kcText,
            ),
          ),
          const SizedBox(height: 3),
          ValueListenableBuilder(
            valueListenable: _merkez,
            builder: (context, yer, _) => Text(
              '${yer.latitude.toStringAsFixed(5)}, '
              '${yer.longitude.toStringAsFixed(5)}',
              style: TextStyle(
                fontSize: 12.5,
                color: context.kcSub,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(height: 14),
          HaritaAnaDugmesi(
            ikon: Icons.check_circle_rounded,
            etiket: 'Bu Konumu Seç',
            gecis: gecis,
            onTap: _onayla,
          ),
        ],
      ),
    ),
  );
}

/// Alt panelin haritaya taşan yuvarlak üst kenarı.
class _PanelKenari extends StatelessWidget {
  const _PanelKenari();

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.bottomCenter,
    child: Container(
      height: 24,
      decoration: BoxDecoration(
        color: context.kcSurf,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
    ),
  );
}

/// Haritanın üstünde duran beyaz (koyu temada koyu gri) yüzey.
class _Kabarik extends StatelessWidget {
  const _Kabarik({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Material(
    color: context.kcSurf,
    elevation: context.isDark ? 0 : 4,
    shadowColor: const Color(0x551E1B4B),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: context.isDark
          ? BorderSide(color: context.kcBord)
          : BorderSide.none,
    ),
    clipBehavior: Clip.antiAlias,
    child: child,
  );
}

class _YerSatiri extends StatelessWidget {
  const _YerSatiri({required this.yer, required this.onTap});
  final _Yer yer;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      child: Row(
        children: [
          Icon(Icons.place_rounded, size: 18, color: context.kcVurgu),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  yer.ad,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: context.kcText,
                  ),
                ),
                if (yer.ayrinti.isNotEmpty)
                  Text(
                    yer.ayrinti,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, color: context.kcSub),
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _Yer {
  const _Yer(this.ad, this.ayrinti, this.konum);

  final String ad;
  final String ayrinti;
  final LatLng konum;

  static List<_Yer> listeden(Object? ham) => [
    if (ham is List)
      for (final e in ham)
        if (e is Map) ?_oku(e),
  ];

  static _Yer? _oku(Map<Object?, Object?> m) {
    final enlem = double.tryParse('${m['lat']}');
    final boylam = double.tryParse('${m['lon']}');
    final parcalar = '${m['display_name'] ?? ''}'
        .split(',')
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toList();
    if (enlem == null || boylam == null || parcalar.isEmpty) return null;
    return _Yer(
      parcalar.first,
      parcalar.skip(1).take(2).join(', '),
      LatLng(enlem, boylam),
    );
  }
}
