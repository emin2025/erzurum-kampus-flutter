import 'package:erzurum_kampus/screens/ImageDetailScreen.dart';
import 'package:flutter/material.dart';

/// Not sayfalarını tam ekranda gösterir: kaydırarak gez, iki parmakla
/// yakınlaştır. [kilitliSayisi] > 0 ise sona "kilitli sayfalar" kartı eklenir.
abstract final class NotGoruntuleyici {
  static Future<void> ac(
    BuildContext context, {
    required List<String> resimler,
    int baslangic = 0,
    String baslik = '',
    int kilitliSayisi = 0,
  }) => ImageDetailScreen.ac(
    context,
    imageUrls: resimler,
    initialIndex: baslangic,
    baslik: baslik,
    sonSayfa: kilitliSayisi > 0 ? _KilitliSayfa(sayi: kilitliSayisi) : null,
  );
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
