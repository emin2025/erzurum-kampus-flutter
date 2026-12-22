import 'package:erzurum_kampus/widgets/kampus_ton.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  KampusToast — üstten kayarak gelen tatlı bildirim
//
//  • Kök Overlay'e eklenir: ekran kapandıktan (Navigator.pop) sonra da görünür.
//  • Aynı anda tek bildirim; yenisi gelince eskisinin yerini alır.
//  • Okuma süresi metin uzunluğuna göre ayarlanır, alttaki ince çizgi kalan
//    süreyi gösterir. Parmak kartın üstündeyken süre durur.
//  • Dokununca ya da yukarı kaydırınca kapanır.
//  • Sistemde "animasyonları azalt" açıksa hareket etmeden belirir.
//
//  Kullanım:
//    KampusToast.basari('İlanın yayında!', mesaj: 'Alıcılar sana yazabilir.');
//    KampusToast.uyari('Bir kategori seçer misin?');
// ─────────────────────────────────────────────────────────────────────────────

abstract final class KampusToast {
  /// main.dart içinde NotificationService.navigatorKey ile bağlanır; böylece
  /// context olmadan da (ör. servislerden) bildirim gösterilebilir.
  static GlobalKey<NavigatorState>? navigatorKey;

  static OverlayEntry? _aktif;
  static GlobalKey<_ToastKartiState>? _aktifAnahtar;

  static void goster({
    required String baslik,
    String? mesaj,
    KampusTon ton = KampusTon.bilgi,
    IconData? ikon,
    Duration? sure,
    String? aksiyonEtiketi,
    VoidCallback? aksiyon,
    BuildContext? context,
  }) {
    final overlay = _overlayBul(context);
    if (overlay == null) return;

    _hemenKaldir();

    final anahtar = GlobalKey<_ToastKartiState>();
    late final OverlayEntry giris;
    giris = OverlayEntry(
      builder: (_) => _ToastKarti(
        key: anahtar,
        baslik: baslik,
        mesaj: mesaj,
        ton: ton,
        ikon: ikon,
        sure: sure ?? _okumaSuresi(baslik, mesaj, ton),
        aksiyonEtiketi: aksiyonEtiketi,
        aksiyon: aksiyon,
        onKapandi: () {
          if (identical(_aktif, giris)) {
            _aktif = null;
            _aktifAnahtar = null;
          }
          if (giris.mounted) giris.remove();
        },
      ),
    );
    _aktif = giris;
    _aktifAnahtar = anahtar;
    overlay.insert(giris);
    _titresim(ton);
  }

  static void basari(String baslik, {String? mesaj, IconData? ikon, BuildContext? context,
          String? aksiyonEtiketi, VoidCallback? aksiyon}) =>
      goster(baslik: baslik, mesaj: mesaj, ikon: ikon, ton: KampusTon.basari, context: context,
          aksiyonEtiketi: aksiyonEtiketi, aksiyon: aksiyon);

  static void bilgi(String baslik, {String? mesaj, IconData? ikon, BuildContext? context,
          String? aksiyonEtiketi, VoidCallback? aksiyon}) =>
      goster(baslik: baslik, mesaj: mesaj, ikon: ikon, ton: KampusTon.bilgi, context: context,
          aksiyonEtiketi: aksiyonEtiketi, aksiyon: aksiyon);

  static void ipucu(String baslik, {String? mesaj, IconData? ikon, BuildContext? context,
          String? aksiyonEtiketi, VoidCallback? aksiyon}) =>
      goster(baslik: baslik, mesaj: mesaj, ikon: ikon, ton: KampusTon.ipucu, context: context,
          aksiyonEtiketi: aksiyonEtiketi, aksiyon: aksiyon);

  static void uyari(String baslik, {String? mesaj, IconData? ikon, BuildContext? context,
          String? aksiyonEtiketi, VoidCallback? aksiyon}) =>
      goster(baslik: baslik, mesaj: mesaj, ikon: ikon, ton: KampusTon.uyari, context: context,
          aksiyonEtiketi: aksiyonEtiketi, aksiyon: aksiyon);

  static void hata(String baslik, {String? mesaj, IconData? ikon, BuildContext? context,
          String? aksiyonEtiketi, VoidCallback? aksiyon}) =>
      goster(baslik: baslik, mesaj: mesaj, ikon: ikon, ton: KampusTon.hata, context: context,
          aksiyonEtiketi: aksiyonEtiketi, aksiyon: aksiyon);

  static void sihir(String baslik, {String? mesaj, IconData? ikon, BuildContext? context,
          String? aksiyonEtiketi, VoidCallback? aksiyon}) =>
      goster(baslik: baslik, mesaj: mesaj, ikon: ikon, ton: KampusTon.sihir, context: context,
          aksiyonEtiketi: aksiyonEtiketi, aksiyon: aksiyon);

  /// Görünen bildirimi animasyonla kapatır.
  static void kapat() => _aktifAnahtar?.currentState?.kapat();

  // ── Yardımcılar ─────────────────────────────────────────────────────────

  static OverlayState? _overlayBul(BuildContext? context) {
    if (context != null && context.mounted) {
      final overlay = Overlay.maybeOf(context, rootOverlay: true);
      if (overlay != null) return overlay;
    }
    return navigatorKey?.currentState?.overlay;
  }

  static void _hemenKaldir() {
    final eski = _aktif;
    _aktif = null;
    _aktifAnahtar = null;
    if (eski != null && eski.mounted) eski.remove();
  }

  /// Kısa metin ~3 sn, uzun metin en fazla 8 sn; uyarı ve hatalar biraz daha uzun.
  static Duration _okumaSuresi(String baslik, String? mesaj, KampusTon ton) {
    final karakter = baslik.length + (mesaj?.length ?? 0);
    var ms = 2600 + karakter * 45;
    if (ton == KampusTon.hata || ton == KampusTon.uyari) ms += 800;
    return Duration(milliseconds: ms.clamp(3000, 8000));
  }

  static void _titresim(KampusTon ton) {
    switch (ton) {
      case KampusTon.basari:
        HapticFeedback.lightImpact();
      case KampusTon.hata:
      case KampusTon.uyari:
        HapticFeedback.mediumImpact();
      case KampusTon.bilgi:
      case KampusTon.ipucu:
      case KampusTon.sihir:
        HapticFeedback.selectionClick();
    }
  }
}

// ═════════════════════════════════════════════════════════════════════════════
//  Kart
// ═════════════════════════════════════════════════════════════════════════════

class _ToastKarti extends StatefulWidget {
  const _ToastKarti({
    super.key,
    required this.baslik,
    required this.mesaj,
    required this.ton,
    required this.ikon,
    required this.sure,
    required this.aksiyonEtiketi,
    required this.aksiyon,
    required this.onKapandi,
  });

  final String baslik;
  final String? mesaj;
  final KampusTon ton;
  final IconData? ikon;
  final Duration sure;
  final String? aksiyonEtiketi;
  final VoidCallback? aksiyon;
  final VoidCallback onKapandi;

  @override
  State<_ToastKarti> createState() => _ToastKartiState();
}

class _ToastKartiState extends State<_ToastKarti> with TickerProviderStateMixin {
  // Giriş: ease-out-quart (hızlı başlar, yumuşak oturur). Çıkış daha kısa, ease-in.
  late final AnimationController _giris = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 340),
    reverseDuration: const Duration(milliseconds: 220),
  );
  late final Animation<double> _egri = CurvedAnimation(
    parent: _giris,
    curve: const Cubic(0.25, 1, 0.5, 1),
    reverseCurve: Curves.easeInCubic,
  );
  // Küçük ikon balonu hafif "pıt" diye oturur (küçük, ayrık öğe → hafif taşma serbest).
  late final Animation<double> _ikonPop = CurvedAnimation(
    parent: _giris,
    curve: const Interval(0.2, 1, curve: Curves.easeOutBack),
    reverseCurve: Curves.easeIn,
  );
  late final AnimationController _sayac =
      AnimationController(vsync: this, duration: widget.sure);

  bool _basladi = false;
  bool _kapaniyor = false;
  bool _surukleniyor = false;
  double _surukleme = 0;

  @override
  void initState() {
    super.initState();
    _sayac.addStatusListener((durum) {
      if (durum == AnimationStatus.completed) kapat();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_basladi) return;
    _basladi = true;
    final azHareket = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (azHareket) {
      _giris.value = 1;
    } else {
      _giris.forward();
    }
    _sayac.forward();
  }

  @override
  void dispose() {
    _giris.dispose();
    _sayac.dispose();
    super.dispose();
  }

  Future<void> kapat() async {
    if (_kapaniyor || !mounted) return;
    _kapaniyor = true;
    _sayac.stop();
    final azHareket = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (azHareket) {
      _giris.value = 0;
    } else {
      await _giris.reverse();
    }
    if (mounted) widget.onKapandi();
  }

  void _duraklat() {
    if (!_kapaniyor) _sayac.stop();
  }

  void _devamEt() {
    if (!_kapaniyor && _sayac.value < 1) _sayac.forward();
  }

  Widget _aksiyonDugmesi(KampusTonRenkleri r, bool koyu) => TextButton(
        onPressed: () {
          widget.aksiyon?.call();
          kapat();
        },
        style: TextButton.styleFrom(
          foregroundColor: koyu ? r.baslik : r.koyu,
          backgroundColor: r.zemin,
          minimumSize: const Size(44, 36),
          tapTargetSize: MaterialTapTargetSize.padded,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: r.kenar),
          ),
        ),
        child: Text(
          widget.aksiyonEtiketi!,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final ust = MediaQuery.paddingOf(context).top;
    final parlaklik = Theme.of(context).brightness;
    final koyu = parlaklik == Brightness.dark;
    final r = widget.ton.renkler(parlaklik);

    // Büyük yazıda ya da dar ekranda düğme metnin yanında durursa mesaj incecik
    // bir sütuna sıkışıyor; o zaman düğme metnin altına iner.
    final dugmeAltta = widget.aksiyonEtiketi != null &&
        (MediaQuery.textScalerOf(context).scale(13) > 13 * 1.2 ||
            MediaQuery.sizeOf(context).width < 340);

    final kart = Container(
      decoration: BoxDecoration(
        color: koyu ? const Color(0xFF1C1C1E) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: koyu ? Colors.white.withValues(alpha: 0.08) : const Color(0x141E1B4B),
        ),
        // Katmanlı gölge: dar temas gölgesi + geniş ortam gölgesi.
        boxShadow: koyu
            ? null
            : const [
                BoxShadow(color: Color(0x0F1E1B4B), blurRadius: 4, offset: Offset(0, 2)),
                BoxShadow(color: Color(0x241E1B4B), blurRadius: 28, offset: Offset(0, 12)),
              ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 4, 14),
              child: Row(
                children: [
                  ScaleTransition(
                    scale: _ikonPop,
                    child: KampusIkonRozeti(renkler: r, ikon: widget.ikon, boyut: 42),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.baslik,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            height: 1.3,
                            letterSpacing: -0.2,
                            color: koyu ? Colors.white : const Color(0xFF1E1B4B),
                          ),
                        ),
                        if (widget.mesaj != null && widget.mesaj!.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            widget.mesaj!,
                            style: TextStyle(
                              fontSize: 13,
                              height: 1.4,
                              color: koyu
                                  ? Colors.white.withValues(alpha: 0.7)
                                  : const Color(0xFF64748B),
                            ),
                          ),
                        ],
                        if (dugmeAltta) ...[
                          const SizedBox(height: 8),
                          _aksiyonDugmesi(r, koyu),
                        ],
                      ],
                    ),
                  ),
                  if (widget.aksiyonEtiketi != null && !dugmeAltta)
                    Padding(
                      padding: const EdgeInsets.only(left: 6, right: 6),
                      child: _aksiyonDugmesi(r, koyu),
                    )
                  else
                    IconButton(
                      onPressed: kapat,
                      tooltip: 'Kapat',
                      icon: Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: koyu
                            ? Colors.white.withValues(alpha: 0.45)
                            : const Color(0xFF94A3B8),
                      ),
                    ),
                ],
              ),
            ),
            // Kalan süre çizgisi
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: AnimatedBuilder(
                animation: _sayac,
                builder: (_, _) => Align(
                  alignment: Alignment.centerLeft,
                  child: FractionallySizedBox(
                    widthFactor: 1 - _sayac.value,
                    child: Container(
                      height: 3,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            for (final c in r.gradyan) c.withValues(alpha: 0.6),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );

    return Positioned(
      top: ust + 8,
      left: 12,
      right: 12,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Semantics(
            container: true,
            liveRegion: true,
            child: Material(
              type: MaterialType.transparency,
              child: AnimatedBuilder(
                animation: _egri,
                builder: (_, child) {
                  final t = _egri.value;
                  return Transform.translate(
                    offset: Offset(0, (1 - t) * -18),
                    child: Transform.scale(scale: 0.97 + 0.03 * t, child: child),
                  );
                },
                child: FadeTransition(
                  opacity: _egri,
                  child: AnimatedContainer(
                    duration: _surukleniyor
                        ? Duration.zero
                        : const Duration(milliseconds: 180),
                    curve: Curves.easeOutCubic,
                    transform: Matrix4.translationValues(0, _surukleme, 0),
                    child: Listener(
                      onPointerDown: (_) => _duraklat(),
                      onPointerUp: (_) => _devamEt(),
                      onPointerCancel: (_) => _devamEt(),
                      child: GestureDetector(
                        onTap: kapat,
                        onVerticalDragStart: (_) => setState(() => _surukleniyor = true),
                        onVerticalDragUpdate: (d) => setState(() {
                          _surukleme = (_surukleme + d.delta.dy).clamp(-90.0, 14.0);
                        }),
                        onVerticalDragEnd: (d) {
                          final hiz = d.primaryVelocity ?? 0;
                          if (_surukleme < -26 || hiz < -350) {
                            kapat();
                          } else {
                            setState(() {
                              _surukleniyor = false;
                              _surukleme = 0;
                            });
                          }
                        },
                        child: kart,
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
  }
}
