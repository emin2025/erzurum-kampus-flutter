import 'dart:async';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:erzurum_kampus/widgets/yakinlasan_gorsel.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  Tam ekran görsel açıcı
//
//  İlan fotoğrafları, sohbet fotoğrafları, profil fotoğrafı ve not sayfaları
//  aynı ekranda açılır:
//   • yana kaydır → sonraki görsel (yakınlaşmışken kapanır)
//   • iki parmak ya da çift dokunuş → yakınlaş
//   • aşağı ya da yukarı it → kapat
//   • bir kez dokun → üst çubuğu gizle / göster
// ─────────────────────────────────────────────────────────────────────────────

class ImageDetailScreen extends StatefulWidget {
  const ImageDetailScreen({
    super.key,
    required this.imageUrls,
    this.onizlemeUrls = const [],
    this.initialIndex = 0,
    this.baslik = '',
    this.sonSayfa,
  });

  final List<String> imageUrls;

  /// Aynı sırada hafif sürümler: asıl fotoğraf inerken bunlar gösterilir
  /// (akışta zaten indirildikleri için anında açılır).
  final List<String> onizlemeUrls;
  final int initialIndex;
  final String baslik;

  /// Görsellerin sonuna eklenen sayfa (örneğin "12 sayfa daha var").
  final Widget? sonSayfa;

  /// Altındaki sayfa görünür kalacak biçimde açar; aşağı itince fotoğraf
  /// sayfanın üstünden kayıp gider.
  static Future<void> ac(
    BuildContext context, {
    required List<String> imageUrls,
    List<String> onizlemeUrls = const [],
    int initialIndex = 0,
    String baslik = '',
    Widget? sonSayfa,
  }) {
    if (imageUrls.isEmpty && sonSayfa == null) return Future.value();
    return Navigator.of(context).push(
      PageRouteBuilder<void>(
        opaque: false,
        transitionDuration: const Duration(milliseconds: 220),
        reverseTransitionDuration: const Duration(milliseconds: 160),
        pageBuilder: (_, _, _) => ImageDetailScreen(
          imageUrls: imageUrls,
          onizlemeUrls: onizlemeUrls,
          initialIndex: initialIndex,
          baslik: baslik,
          sonSayfa: sonSayfa,
        ),
        transitionsBuilder: (_, animasyon, _, child) => FadeTransition(
          opacity: CurvedAnimation(parent: animasyon, curve: Curves.easeOut),
          child: child,
        ),
      ),
    );
  }

  @override
  State<ImageDetailScreen> createState() => _ImageDetailScreenState();
}

class _ImageDetailScreenState extends State<ImageDetailScreen>
    with SingleTickerProviderStateMixin {
  late int _aktif =
      widget.initialIndex.clamp(0, math.max(0, _toplam - 1)).toInt();
  late final PageController _sayfalar = PageController(initialPage: _aktif);

  /// Aşağı/yukarı itme mesafesi. Kaydırırken yalnızca konum ve zemin değişsin,
  /// sayfa yeniden kurulmasın diye ayrı tutulur.
  final _itme = ValueNotifier<double>(0);
  late final AnimationController _geriDonus;
  double _baslangicItmesi = 0;

  bool _cubuk = true;
  bool _yakin = false;

  int get _toplam =>
      widget.imageUrls.length + (widget.sonSayfa == null ? 0 : 1);

  @override
  void initState() {
    super.initState();
    // Burada kurulmalı: fotoğraf hiç itilmeden kapatılırsa denetleyici ilk
    // kez dispose sırasında doğmaya çalışır ve hata verir.
    _geriDonus = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
    )..addListener(() => _itme.value = _baslangicItmesi *
        (1 - Curves.easeOutCubic.transform(_geriDonus.value)));
  }

  @override
  void dispose() {
    _geriDonus.dispose();
    _itme.dispose();
    _sayfalar.dispose();
    super.dispose();
  }

  void _itildi(DragUpdateDetails d) {
    _geriDonus.stop();
    _itme.value += d.primaryDelta ?? 0;
  }

  void _birakildi(DragEndDetails d) {
    final hiz = (d.primaryVelocity ?? 0).abs();
    if (_itme.value.abs() > 110 || (hiz > 700 && _itme.value.abs() > 24)) {
      Navigator.maybePop(context);
      return;
    }
    _baslangicItmesi = _itme.value;
    _geriDonus.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final galeri = GestureDetector(
      onTap: () => setState(() => _cubuk = !_cubuk),
      onVerticalDragUpdate: _yakin ? null : _itildi,
      onVerticalDragEnd: _yakin ? null : _birakildi,
      child: PageView.builder(
        controller: _sayfalar,
        physics: _yakin ? const NeverScrollableScrollPhysics() : null,
        itemCount: _toplam,
        onPageChanged: (i) => setState(() => _aktif = i),
        itemBuilder: (_, i) {
          if (i >= widget.imageUrls.length) return widget.sonSayfa!;
          return YakinlasanGorsel(
            key: ValueKey(i),
            yakinlik: (v) {
              if (mounted && i == _aktif) setState(() => _yakin = v);
            },
            child: _Gorsel(
              url: widget.imageUrls[i],
              onizleme: i < widget.onizlemeUrls.length
                  ? widget.onizlemeUrls[i]
                  : null,
            ),
          );
        },
      ),
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Material(
        type: MaterialType.transparency,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ValueListenableBuilder<double>(
              valueListenable: _itme,
              builder: (_, itme, child) => ColoredBox(
                color: Colors.black.withValues(
                  alpha: (1 - itme.abs() / 420).clamp(0.35, 1.0),
                ),
                child: Transform.translate(offset: Offset(0, itme), child: child),
              ),
              child: galeri,
            ),
            Align(
              alignment: Alignment.topCenter,
              child: IgnorePointer(
                ignoring: !_cubuk,
                child: AnimatedOpacity(
                  opacity: _cubuk ? 1 : 0,
                  duration: const Duration(milliseconds: 160),
                  child: _UstCubuk(
                    baslik: widget.baslik,
                    sayac: _toplam > 1 ? '${_aktif + 1} / $_toplam' : null,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _UstCubuk extends StatelessWidget {
  const _UstCubuk({required this.baslik, required this.sayac});
  final String baslik;
  final String? sayac;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(
          6, MediaQuery.paddingOf(context).top + 4, 16, 20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.black.withValues(alpha: 0.6), Colors.transparent],
        ),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Kapat',
            onPressed: () => Navigator.maybePop(context),
            icon: const Icon(Icons.close_rounded, color: Colors.white, size: 26),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              baslik,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (sayac != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                sayac!,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  height: 1.1,
                  fontWeight: FontWeight.w700,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Gorsel extends StatefulWidget {
  const _Gorsel({required this.url, this.onizleme});
  final String url;
  final String? onizleme;

  @override
  State<_Gorsel> createState() => _GorselState();
}

class _GorselState extends State<_Gorsel> {
  /// "Yeniden dene"ye basıldıkça artar; görsel baştan istenir.
  int _deneme = 0;

  Future<void> _yenidenDene() async {
    await CachedNetworkImage.evictFromCache(widget.url);
    if (mounted) setState(() => _deneme++);
  }

  /// Asıl fotoğraf inerken: hafif sürüm (varsa) ve üstünde küçük bir gösterge.
  Widget _bekleme() {
    const gosterge = SizedBox.square(
      dimension: 24,
      child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white70),
    );
    final onizleme = widget.onizleme;
    if (onizleme == null ||
        onizleme == widget.url ||
        !onizleme.startsWith('http')) {
      return const Center(child: gosterge);
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        CachedNetworkImage(
          imageUrl: onizleme,
          fit: BoxFit.contain,
          memCacheWidth: 800,
          fadeInDuration: Duration.zero,
          placeholder: (_, _) => const SizedBox.shrink(),
          errorWidget: (_, _, _) => const SizedBox.shrink(),
        ),
        const Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: EdgeInsets.only(bottom: 48),
            child: gosterge,
          ),
        ),
      ],
    );
  }

  Widget _acilamadi() => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.broken_image_outlined,
                color: Colors.white54, size: 44),
            const SizedBox(height: 10),
            const Text(
              'Görsel açılamadı',
              style: TextStyle(color: Colors.white70, fontSize: 14.5),
            ),
            const SizedBox(height: 6),
            TextButton.icon(
              onPressed: () => unawaited(_yenidenDene()),
              style: TextButton.styleFrom(
                foregroundColor: Colors.white,
                minimumSize: const Size(0, 44),
              ),
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Tekrar Dene'),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    if (!widget.url.startsWith('http')) return _acilamadi();
    return CachedNetworkImage(
      key: ValueKey(_deneme),
      imageUrl: widget.url,
      fit: BoxFit.contain,
      // Telefon fotoğrafları 50 megapiksele kadar çıkabiliyor; tam çözülse
      // yüzlerce MB bellek ister. Yakınlaştırmaya yetecek genişlikte çözülür.
      memCacheWidth: 2048,
      fadeInDuration: const Duration(milliseconds: 150),
      placeholder: (_, _) => _bekleme(),
      errorWidget: (_, _, _) => _acilamadi(),
    );
  }
}
