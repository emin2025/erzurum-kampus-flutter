import 'package:erzurum_kampus/screens/ImageSlider.dart';
import 'package:erzurum_kampus/screens/Post.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Akış listesi kaydırma konumunu PageStorage'a yazar. Kartlardaki resim
  // kaydırıcıları aynı anahtarı kullanırsa yeni kurulan kart o değeri sayfa
  // numarası sanıp son fotoğraftan açılıyordu ("ilan resimleri sondan başlıyor").
  testWidgets('akış kaydırılınca yeni kurulan kartların fotoğrafları baştan başlar',
      (t) async {
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ListView.builder(
          key: const PageStorageKey('akis'),
          itemCount: 60,
          itemBuilder: (_, i) => SizedBox(
            height: 400,
            child: ImageSlider(
              key: ValueKey(i),
              imageUrls: const ['a', 'b', 'c'],
              height: 360,
            ),
          ),
        ),
      ),
    ));

    // İki kez kaydır: ilk kaydırmanın sonunda konum kaydedilir, ikincide
    // kurulan kartlar o kaydı okur.
    for (var i = 0; i < 2; i++) {
      await t.drag(find.byType(ListView), const Offset(0, -3000));
      await t.pump();
      await t.pump(const Duration(seconds: 2));
    }

    final sayfalar = [
      for (final e in find.byType(PageView).evaluate())
        (e.widget as PageView).controller!.page,
    ];
    expect(sayfalar, isNotEmpty);
    expect(sayfalar, everyElement(0.0));
  });

  test('hafif sürüm asıl dosya adıyla eşleşir, yoksa asıl kalır', () {
    const kova = 'https://firebasestorage.googleapis.com/v0/b/kova/o/';
    String url(String yol) => '$kova${Uri.encodeComponent(yol)}?alt=media&token=t';
    final post = Post.fromMap({
      'resimler': [url('post_images/u_a/x_0.jpg'), url('post_images/u_a/y_1.jpg')],
      'kucukResimler': {'y_1.jpg': url('post_images/u_a/y_1_k.jpg'), 'z.jpg': 5},
    }, 'ilan')!;
    expect(Post.dosyaAdi(url('post_images/u_a/x_0.jpg')), 'x_0.jpg');
    expect(post.kartResimleri, [
      url('post_images/u_a/x_0.jpg'),
      url('post_images/u_a/y_1_k.jpg'),
    ]);
  });
}
