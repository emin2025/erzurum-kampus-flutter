import 'package:erzurum_kampus/screens/LocationService.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  Predefined Popular Spots (Erzurum)
// ─────────────────────────────────────────────────────────────────────────────

class _Spot {
  final String name;
  final double lat;
  final double lng;
  final IconData icon;
  final Color color;
  const _Spot(this.name, this.lat, this.lng, this.icon, this.color);
}

const _popularSpots = [
  _Spot('ETÜ Ana Kampüs',         39.9069, 41.2661, Icons.school_rounded,               Color(0xFF6366F1)),
  _Spot('ETÜ Kütüphane',          39.9072, 41.2665, Icons.local_library_rounded,        Color(0xFF8B5CF6)),
  _Spot('ETÜ Yemekhane',          39.9066, 41.2658, Icons.restaurant_rounded,           Color(0xFFEC4899)),
  _Spot('ETÜ Spor Salonu',        39.9061, 41.2654, Icons.sports_basketball_rounded,    Color(0xFF22C55E)),
  _Spot('ATA Üni. Kampüs',        39.9057, 41.2648, Icons.account_balance_rounded,      Color(0xFFF59E0B)),
  _Spot('ATA Üni. Kütüphane',     39.9054, 41.2645, Icons.menu_book_rounded,            Color(0xFFEF4444)),
  _Spot('ATA Üni. Yemekhane',     39.9050, 41.2641, Icons.fastfood_rounded,             Color(0xFF14B8A6)),
  _Spot('Erzurum Merkez',         39.9043, 41.2695, Icons.location_city_rounded,        Color(0xFF64748B)),
];

// ─────────────────────────────────────────────────────────────────────────────
//  Entry point
// ─────────────────────────────────────────────────────────────────────────────

Future<LocationResult?> showLocationPicker(
  BuildContext context, {
  bool isKayipEsya = false,
}) {
  return showModalBottomSheet<LocationResult>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    useSafeArea: false,
    builder: (_) => _LocationPickerSheet(isKayipEsya: isKayipEsya),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
//  Sheet widget
// ─────────────────────────────────────────────────────────────────────────────

class _LocationPickerSheet extends StatefulWidget {
  const _LocationPickerSheet({required this.isKayipEsya});
  final bool isKayipEsya;

  @override
  State<_LocationPickerSheet> createState() => _LocationPickerSheetState();
}

class _LocationPickerSheetState extends State<_LocationPickerSheet>
    with TickerProviderStateMixin {
  final _textCtrl       = TextEditingController();
  LocationResult?       _selected;
  bool                  _gpsLoading     = false;
  String?               _gpsError;
  int?                  _selectedSpotIdx;

  late final AnimationController _pulseCtrl;
  late final Animation<double>   _pulseAnim;

  List<Color> get _gradient => widget.isKayipEsya
      ? [const Color(0xFFF59E0B), const Color(0xFFEF4444)]
      : [const Color(0xFF4F46E5), const Color(0xFF7C3AED)];

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 1400))
      ..repeat(reverse: true);
    _pulseAnim = Tween<double>(begin: 0.85, end: 1.0).animate(
        CurvedAnimation(parent: _pulseCtrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    _textCtrl.dispose();
    super.dispose();
  }

  // ── Actions ────────────────────────────────────────────────────────────────

  Future<void> _getGPS() async {
    setState(() { _gpsLoading = true; _gpsError = null; });
    HapticFeedback.lightImpact();

    final result = await LocationService.instance.getCurrentLocation();
    if (!mounted) return;

    if (result == null) {
      final deniedForever =
          await LocationService.instance.isPermissionDeniedForever();
      setState(() {
        _gpsLoading = false;
        _gpsError = deniedForever
            ? 'Konum izni kalıcı reddedildi. '
              'Ayarlar > Uygulama İzinleri\'nden etkinleştirin.'
            : 'Konum alınamadı. Konum servislerinin açık '
              'olduğundan emin olun.';
      });
      return;
    }

    setState(() {
      _gpsLoading      = false;
      _gpsError        = null;
      _selected        = result;
      _selectedSpotIdx = null;
      _textCtrl.text   = result.address;
    });
    HapticFeedback.mediumImpact();
  }

  void _selectSpot(int idx) {
    HapticFeedback.selectionClick();
    final spot = _popularSpots[idx];
    setState(() {
      _selectedSpotIdx = idx;
      _selected = LocationResult(lat: spot.lat, lng: spot.lng, address: spot.name);
      _textCtrl.text   = spot.name;
      _gpsError        = null;
    });
  }

  void _confirm() {
    FocusScope.of(context).unfocus();
    final text = _textCtrl.text.trim();
    if (text.isEmpty) {
      HapticFeedback.heavyImpact();
      return;
    }

    final result = (_selected != null && _selected!.address == text)
        ? _selected!
        : LocationResult(address: text);

    Navigator.pop(context, result);
    HapticFeedback.mediumImpact();
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final bottomPad    = MediaQuery.of(context).padding.bottom;
    final keyboardPad  = MediaQuery.of(context).viewInsets.bottom;
    final maxH         = MediaQuery.of(context).size.height * 0.88;

    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: Container(
        constraints: BoxConstraints(maxHeight: maxH),
        decoration: const BoxDecoration(
          color: Color(0xFFF4F6FA),
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        padding: EdgeInsets.only(bottom: keyboardPad > 0 ? keyboardPad : bottomPad),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildHandle(),
            _buildHeader(),
            Flexible(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildGpsButton(),
                    _buildGpsStatus(),
                    const SizedBox(height: 20),
                    _buildSectionLabel(Icons.place_rounded, 'POPÜLER KONUMLAR'),
                    const SizedBox(height: 12),
                    _buildSpotsGrid(),
                    const SizedBox(height: 20),
                    _buildSectionLabel(Icons.edit_rounded, 'VEYA MANUEL GİR'),
                    const SizedBox(height: 12),
                    _buildTextField(),
                    const SizedBox(height: 20),
                    _buildConfirmButton(),
                    const SizedBox(height: 4),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHandle() => Center(
        child: Container(
          margin: const EdgeInsets.only(top: 12, bottom: 4),
          width: 40, height: 4,
          decoration: BoxDecoration(
            color: const Color(0xFFCBD5E1),
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      );

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
      child: Row(
        children: [
          Container(
            width: 44, height: 44,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                  colors: _gradient,
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(Icons.location_on_rounded,
                color: Colors.white, size: 22),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.isKayipEsya
                    ? 'Kayıp Konumunu Belirle'
                    : 'Konum Belirle',
                style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF1E1B4B)),
              ),
              Text(
                widget.isKayipEsya
                    ? 'Eşyanın kaybolduğu yeri seç'
                    : 'Eşyanın bulunduğu yeri seç',
                style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
              ),
            ],
          ),
          const Spacer(),
          GestureDetector(
            onTap: () => Navigator.pop(context),
            child: Container(
              width: 36, height: 36,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: const Icon(Icons.close_rounded,
                  size: 18, color: Color(0xFF64748B)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGpsButton() {
    return AnimatedBuilder(
      animation: _pulseAnim,
      builder: (_, child) => Transform.scale(
        scale: _gpsLoading ? 1.0 : _pulseAnim.value,
        child: child,
      ),
      child: GestureDetector(
        onTap: _gpsLoading ? null : _getGPS,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: _gpsLoading
                ? null
                : LinearGradient(
                    colors: _gradient,
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight),
            color: _gpsLoading ? const Color(0xFFE2E8F0) : null,
            borderRadius: BorderRadius.circular(20),
            boxShadow: _gpsLoading
                ? null
                : [
                    BoxShadow(
                        color: _gradient.first.withOpacity(0.40),
                        blurRadius: 20,
                        offset: const Offset(0, 8))
                  ],
          ),
          child: Row(
            children: [
              Container(
                width: 50, height: 50,
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(_gpsLoading ? 0.4 : 0.2),
                  shape: BoxShape.circle,
                ),
                child: _gpsLoading
                    ? const Center(
                        child: SizedBox(
                          width: 24, height: 24,
                          child: CircularProgressIndicator(
                              color: Colors.white, strokeWidth: 2.5),
                        ),
                      )
                    : const Icon(Icons.my_location_rounded,
                        color: Colors.white, size: 26),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _gpsLoading ? 'Konum alınıyor...' : 'GPS ile Otomatik Al',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: _gpsLoading
                            ? const Color(0xFF94A3B8)
                            : Colors.white,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _gpsLoading
                          ? 'Lütfen bekleyin...'
                          : 'Şu anki konumunu kullan — en hızlı yol',
                      style: TextStyle(
                        fontSize: 12,
                        color: _gpsLoading
                            ? const Color(0xFFCBD5E1)
                            : Colors.white70,
                      ),
                    ),
                  ],
                ),
              ),
              if (!_gpsLoading)
                const Icon(Icons.arrow_forward_ios_rounded,
                    color: Colors.white70, size: 16),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildGpsStatus() {
    // Error state
    if (_gpsError != null) {
      return Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFFEF2F2),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFFECACA)),
          ),
          child: Row(
            children: [
              const Icon(Icons.error_outline_rounded,
                  color: Color(0xFFEF4444), size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(_gpsError!,
                    style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFFEF4444),
                        height: 1.4)),
              ),
            ],
          ),
        ),
      );
    }

    // Success state
    if (_selected != null && _selected!.hasCoordinates && !_gpsLoading) {
      return Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFECFDF5),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFF6EE7B7)),
          ),
          child: Row(
            children: [
              const Icon(Icons.check_circle_rounded,
                  color: Color(0xFF10B981), size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Konum başarıyla alındı',
                        style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF065F46))),
                    Text(_selected!.address,
                        style: const TextStyle(
                            fontSize: 12, color: Color(0xFF065F46))),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    return const SizedBox.shrink();
  }

  Widget _buildSectionLabel(IconData icon, String text) {
    return Row(
      children: [
        Icon(icon, size: 13, color: const Color(0xFF94A3B8)),
        const SizedBox(width: 6),
        Text(text,
            style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: Color(0xFF94A3B8),
                letterSpacing: 1.0)),
      ],
    );
  }

  Widget _buildSpotsGrid() {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 2.5,
      ),
      itemCount: _popularSpots.length,
      itemBuilder: (_, i) {
        final spot     = _popularSpots[i];
        final selected = _selectedSpotIdx == i;
        return GestureDetector(
          onTap: () => _selectSpot(i),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: selected ? spot.color : Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: selected ? Colors.transparent : const Color(0xFFE8ECF4),
                width: 1.5,
              ),
              boxShadow: selected
                  ? [
                      BoxShadow(
                          color: spot.color.withOpacity(0.40),
                          blurRadius: 12,
                          offset: const Offset(0, 4))
                    ]
                  : [
                      const BoxShadow(
                          color: Color(0x0A000000),
                          blurRadius: 6,
                          offset: Offset(0, 2))
                    ],
            ),
            child: Row(
              children: [
                Container(
                  width: 30, height: 30,
                  decoration: BoxDecoration(
                    color: selected
                        ? Colors.white.withOpacity(0.25)
                        : spot.color.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(spot.icon,
                      size: 16,
                      color: selected ? Colors.white : spot.color),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    spot.name,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: selected
                          ? Colors.white
                          : const Color(0xFF334155),
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildTextField() {
    return TextFormField(
      controller: _textCtrl,
      textCapitalization: TextCapitalization.sentences,
      onChanged: (v) {
        if (_selectedSpotIdx != null &&
            v != _popularSpots[_selectedSpotIdx!].name) {
          setState(() {
            _selectedSpotIdx = null;
            if (_selected?.hasCoordinates ?? false) {
              _selected = null; // typed manually — drop coords
            }
          });
        }
      },
      style: const TextStyle(
          fontSize: 14,
          color: Color(0xFF1E1B4B),
          fontWeight: FontWeight.w500),
      decoration: const InputDecoration(
        hintText: 'ör: ETÜ Mühendislik Fakültesi 2. Kat',
        hintStyle: TextStyle(color: Color(0xFFCBD5E1), fontSize: 13),
        prefixIcon: Icon(Icons.location_on_outlined,
            size: 20, color: Color(0xFFCBD5E1)),
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
            borderRadius: BorderRadius.all(Radius.circular(14)),
            borderSide: BorderSide.none),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.all(Radius.circular(14)),
            borderSide: BorderSide(color: Color(0xFFE2E8F0))),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.all(Radius.circular(14)),
            borderSide: BorderSide(color: Color(0xFF6366F1), width: 2)),
        contentPadding:
            EdgeInsets.symmetric(vertical: 14, horizontal: 14),
      ),
    );
  }

  Widget _buildConfirmButton() {
    return GestureDetector(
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
                color: _gradient.first.withOpacity(0.40),
                blurRadius: 18,
                offset: const Offset(0, 7)),
          ],
        ),
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
            SizedBox(width: 10),
            Text('Konumu Onayla',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w800)),
          ],
        ),
      ),
    );
  }
}
