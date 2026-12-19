import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

/// Not sayfalarını tam ekranda gösterir: kaydırarak gez, iki parmakla
/// yakınlaştır. [kilitliSayisi] > 0 ise sona "kilitli sayfalar" kartı eklenir.
class NotGoruntuleyici extends StatefulWidget {
  const NotGoruntuleyici({
    super.key,
    required this.resimler,
    this.baslangic = 0,
    this.baslik = '',
    this.kilitliSayisi = 0,
  });

  final List<String> resimler;
  final int baslangic;
  final String baslik;
  final int kilitliSayisi;

  static Future<void> ac(
    BuildContext context, {
    required List<String> resimler,
    int baslangic = 0,
    String baslik = '',
    int kilitliSayisi = 0,
  }) {
    return Navigator.of(context).push(
      PageRouteBuilder<void>(
        opaque: false,
        barrierColor: Colors.black,
        transitionDuration: const Duration(milliseconds: 220),
        reverseTransitionDuration: const Duration(milliseconds: 160),
        pageBuilder: (_, _, _) => NotGoruntuleyici(
          resimler: resimler,
          baslangic: baslangic,
          baslik: baslik,
          kilitliSayisi: kilitliSayisi,
        ),
        transitionsBuilder: (_, anim, _, child) => FadeTransition(
          opacity: CurvedAnimation(parent: anim, curve: Curves.easeOut),
          child: child,
        ),
      ),
    );
  }

  @override
  State<NotGoruntuleyici> createState() => _NotGoruntuleyiciState();
}

class _NotGoruntuleyiciState extends State<NotGoruntuleyici> {
  late final PageController _sayfalar = PageController(
    initialPage: widget.baslangic,
  );
  late int _aktif = widget.baslangic;
  bool _arayuz = true;

  int get _toplam =>
      widget.resimler.length + (widget.kilitliSayisi > 0 ? 1 : 0);

  @override
  void dispose() {
    _sayfalar.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ust = MediaQuery.paddingOf(context).top;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          GestureDetector(
            onTap: () => setState(() => _arayuz = !_arayuz),
            child: PageView.builder(
              controller: _sayfalar,
              itemCount: _toplam,
              onPageChanged: (i) => setState(() => _aktif = i),
              itemBuilder: (_, i) {
                if (i >= widget.resimler.length) {
                  return _KilitliSayfa(sayi: widget.kilitliSayisi);
                }
                return InteractiveViewer(
                  minScale: 1,
                  maxScale: 5,
                  child: Center(
                    child: CachedNetworkImage(
                      imageUrl: widget.resimler[i],
                      fit: BoxFit.contain,
                      placeholder: (_, _) => const Center(
                        child: SizedBox(
                          width: 28,
                          height: 28,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.4,
                            color: Colors.white70,
                          ),
                        ),
                      ),
                      errorWidget: (_, _, _) => const Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.broken_image_rounded,
                            color: Colors.white54,
                            size: 40,
                          ),
                          SizedBox(height: 8),
                          Text(
                            'Sayfa yüklenemedi',
                            style: TextStyle(color: Colors.white70),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          AnimatedOpacity(
            opacity: _arayuz ? 1 : 0,
            duration: const Duration(milliseconds: 160),
            child: IgnorePointer(
              ignoring: !_arayuz,
              child: Container(
                padding: EdgeInsets.fromLTRB(8, ust + 4, 16, 16),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.7),
                      Colors.transparent,
                    ],
                  ),
                ),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Kapat',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(
                        Icons.close_rounded,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        widget.baslik,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        '${_aktif + 1} / $_toplam',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _KilitliSayfa extends StatelessWidget {
  const _KilitliSayfa({required this.sayi});
  final int sayi;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.lock_rounded,
                color: Colors.white,
                size: 34,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              '$sayi sayfa daha var',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.3,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Notun tamamı, satıcı talebini onayladığında açılır.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.7),
                fontSize: 14.5,
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
