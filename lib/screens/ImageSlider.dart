import 'package:cached_network_image/cached_network_image.dart';
import 'package:erzurum_kampus/theme/app_colors.dart';
import 'package:flutter/material.dart';

/// İlan fotoğrafları: yana kaydırılır, dokununca tam ekran açılır.
///
/// Videoların ilk kareleri ([videoResimUrls]) sona eklenir ve üstünde oynatma
/// simgesi durur; dokununca [onVideoThumbnailTap] o videonun sırasıyla çağrılır.
class ImageSlider extends StatefulWidget {
  const ImageSlider({
    super.key,
    required this.imageUrls,
    this.yedekUrls = const [],
    this.videoResimUrls = const [],
    this.isFullscreen = false,
    this.onImageTap,
    this.onVideoThumbnailTap,
    this.height = 240,
    this.sayac = true,
  });

  final List<String> imageUrls;

  /// [imageUrls] ile aynı sırada asıl fotoğraflar: hafif sürüm açılamazsa
  /// (silinmiş, bozuk) kart boş kalmasın diye bunlara düşülür.
  final List<String> yedekUrls;
  final List<String> videoResimUrls;
  final bool isFullscreen;
  final void Function(int index)? onImageTap;
  final void Function(int videoSirasi)? onVideoThumbnailTap;
  final double height;

  /// Sağ üstteki "2/5" sayacı.
  final bool sayac;

  @override
  State<ImageSlider> createState() => _ImageSliderState();
}

class _ImageSliderState extends State<ImageSlider> {
  // keepPage: false — akış listesi kaydırma konumunu PageStorage'a yazıyor;
  // kart kaydırıcısı da aynı kaydı okursa o sayıyı sayfa numarası sanıp son
  // fotoğraftan açılıyordu. Kart her kurulduğunda ilk fotoğraftan başlar.
  final PageController _controller = PageController(keepPage: false);
  int _currentPage = 0;

  List<String> get _allItems => [
        ...widget.imageUrls,
        ...widget.videoResimUrls,
      ];

  bool _isVideoItem(int index) => index >= widget.imageUrls.length;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final items = _allItems;
    if (items.isEmpty) return const SizedBox.shrink();

    return SizedBox(
      height: widget.height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // ── PageView ──────────────────────────────────────────────────
          PageView.builder(
            controller: _controller,
            itemCount: items.length,
            onPageChanged: (i) => setState(() => _currentPage = i),
            itemBuilder: (_, i) {
              final isVideo = _isVideoItem(i);
              return GestureDetector(
                onTap: () {
                  if (isVideo) {
                    widget.onVideoThumbnailTap?.call(i - widget.imageUrls.length);
                  } else {
                    if (widget.imageUrls.isNotEmpty) {
                      widget.onImageTap?.call(i);
                    }
                  }
                },
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    // Resim
                    _NetworkImage(
                      url: items[i],
                      yedek: !isVideo && i < widget.yedekUrls.length
                          ? widget.yedekUrls[i]
                          : null,
                      fit: widget.isFullscreen ? BoxFit.contain : BoxFit.cover,
                    ),
                    // Video play overlay
                    if (isVideo)
                      Container(
                        color: Colors.black26,
                        child: const Center(
                          child: _PlayIcon(),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),

          // ── Sayfa göstergesi (dot indicator) ─────────────────────────
          if (items.length > 1)
            Positioned(
              bottom: 10,
              left: 0,
              right: 0,
              child: _DotsIndicator(
                count: items.length,
                current: _currentPage,
              ),
            ),

          // ── Resim sayısı rozeti ───────────────────────────────────────
          if (widget.sayac && items.length > 1)
            Positioned(
              top: 10,
              right: 10,
              child: _CountBadge(
                current: _currentPage + 1,
                total: items.length,
              ),
            ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Alt bileşenler
// ─────────────────────────────────────────────────────────────────────────────

class _NetworkImage extends StatelessWidget {
  const _NetworkImage({required this.url, this.yedek, this.fit = BoxFit.cover});
  final String url;
  final String? yedek;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    if (!url.startsWith('http')) return const _ImagePlaceholder();
    final yedekVar = yedek != null && yedek != url && yedek!.startsWith('http');
    return CachedNetworkImage(
      imageUrl      : url,
      fit           : fit,
      memCacheWidth : 800, // feed kartı için ~400 mantıksal px × 2× retina; decode ~15× hızlanır
      fadeInDuration: const Duration(milliseconds: 250),
      placeholder   : (_, _) => const _ImagePlaceholder(),
      errorWidget   : (_, _, _) => yedekVar
          ? _NetworkImage(url: yedek!, fit: fit)
          : const _ImageError(),
    );
  }
}

/// Fotoğraf inerken: sakin, düz bir zemin. (Her fotoğrafta dönen bir gösterge
/// hem göz yoruyor hem de kaydırırken fazladan çizim yaptırıyordu.)
class _ImagePlaceholder extends StatelessWidget {
  const _ImagePlaceholder();

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: context.kcAlan,
        child: Center(
          child: Icon(Icons.image_outlined,
              size: 40, color: context.kcMuted.withValues(alpha: 0.45)),
        ),
      );
}

class _ImageError extends StatelessWidget {
  const _ImageError();

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: context.kcAlan,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.broken_image_outlined, size: 40, color: context.kcMuted),
            const SizedBox(height: 8),
            Text('Fotoğraf yüklenemedi',
                style: TextStyle(fontSize: 12.5, color: context.kcSub)),
          ],
        ),
      );
}

class _PlayIcon extends StatelessWidget {
  const _PlayIcon();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 60,
      height: 60,
      decoration: BoxDecoration(
        color: Colors.black54,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2),
      ),
      child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 36),
    );
  }
}

class _DotsIndicator extends StatelessWidget {
  const _DotsIndicator({required this.count, required this.current});
  final int count;
  final int current;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(count, (i) {
        final active = i == current;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          margin: const EdgeInsets.symmetric(horizontal: 3),
          width: active ? 18 : 6,
          height: 6,
          decoration: BoxDecoration(
            color: active ? Colors.white : Colors.white54,
            borderRadius: BorderRadius.circular(3),
          ),
        );
      }),
    );
  }
}

class _CountBadge extends StatelessWidget {
  const _CountBadge({required this.current, required this.total});
  final int current;
  final int total;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.black54,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.photo_library_outlined, size: 12, color: Colors.white),
          const SizedBox(width: 4),
          Text(
            '$current/$total',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
