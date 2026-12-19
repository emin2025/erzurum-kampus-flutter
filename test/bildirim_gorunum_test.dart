import 'dart:io';
import 'dart:ui' as ui;

import 'package:erzurum_kampus/widgets/kampus_bildirim.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

// Bildirim ve ipucu kartlarının görünümünü gözle kontrol etmek için ekran
// görüntüsü üretir (yalnızca istenirse çalışır):
//   KAMPUS_GORSEL_CIKTI=<klasör> flutter test test/bildirim_gorunum_test.dart

Future<void> _fontYukle(String aile, List<String> yollar) async {
  final yukleyici = FontLoader(aile);
  for (final yol in yollar) {
    final dosya = File(yol);
    if (dosya.existsSync()) {
      yukleyici.addFont(
        Future.value(ByteData.sublistView(dosya.readAsBytesSync())),
      );
    }
  }
  await yukleyici.load();
}

void main() {
  final cikti = Platform.environment['KAMPUS_GORSEL_CIKTI'];

  testWidgets('bildirim kartları (yalnızca istenirse)', (tester) async {
    // flutter_tester: <sdk>/bin/cache/artifacts/engine/<platform>/flutter_tester
    final sdk =
        Platform.environment['FLUTTER_ROOT'] ??
        File(
          Platform.resolvedExecutable,
        ).parent.parent.parent.parent.parent.parent.path;
    final fontlar = '$sdk/bin/cache/artifacts/material_fonts';
    await tester.runAsync(() async {
      await _fontYukle('Roboto', [
        '$fontlar/roboto-regular.ttf',
        '$fontlar/roboto-medium.ttf',
        '$fontlar/roboto-bold.ttf',
        '$fontlar/roboto-black.ttf',
      ]);
      await _fontYukle('MaterialIcons', ['$fontlar/materialicons-regular.otf']);
    });

    // Testlerde gölgeler varsayılan olarak bulanıksız çizilir; gerçeğe yakın olsun.
    debugDisableShadows = false;

    tester.view.physicalSize = const Size(1290, 2796);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final cerceve = GlobalKey();
    late BuildContext baglam;
    await tester.pumpWidget(
      RepaintBoundary(
        key: cerceve,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            fontFamily: 'Roboto',
            scaffoldBackgroundColor: const Color(0xFFF4F6FA),
          ),
          home: Builder(
            builder: (_) => Scaffold(
              body: Builder(
                builder: (c) {
                  baglam = c;
                  return ListView(
                    padding: const EdgeInsets.fromLTRB(20, 150, 20, 20),
                    children: [
                      const KampusIpucu(
                        ton: KampusTon.basari,
                        ikon: Icons.shield_rounded,
                        baslik: 'Kart bilgilerini gizledik',
                        mesaj:
                            'İlanda yalnızca isim okunur; numara, doğum tarihi ve diğer her şey bulanık.',
                      ),
                      const SizedBox(height: 12),
                      const KampusIpucu(
                        ton: KampusTon.bilgi,
                        yukleniyor: true,
                        yogun: true,
                        baslik: 'Kart bilgilerini gizliyoruz',
                        mesaj:
                            'Numara, doğum tarihi gibi bilgiler birkaç saniye içinde bulanıklaşacak.',
                      ),
                      const SizedBox(height: 12),
                      KampusIpucu(
                        ton: KampusTon.ipucu,
                        ikon: Icons.text_fields_rounded,
                        baslik: 'Görselde yazı bulamadık',
                        mesaj:
                            'Eşyanın üzerinde bir isim varsa aşağıya yazabilirsin; yoksa boş bırakman yeterli.',
                        kapatilabilir: true,
                        aksiyonlar: [
                          KampusIpucuAksiyonu(
                            etiket: 'Tekrar Tara',
                            ikon: Icons.refresh_rounded,
                            vurgulu: true,
                            onTap: () {},
                          ),
                          KampusIpucuAksiyonu(
                            etiket: 'Elle Yazacağım',
                            onTap: () {},
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      KampusIpucu(
                        ton: KampusTon.uyari,
                        ikon: Icons.videocam_off_rounded,
                        yogun: true,
                        baslik: 'Kart ilanlarında video paylaşılmaz',
                        mesaj:
                            'Videodaki bilgileri gizleyemediğimiz için videoyu kaldırman gerekiyor.',
                        aksiyonlar: [
                          KampusIpucuAksiyonu(
                            etiket: 'Videoyu Kaldır',
                            vurgulu: true,
                            onTap: () {},
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      const KampusIpucu(
                        ton: KampusTon.sihir,
                        yogun: true,
                        baslik: 'Kategoriyi senin için seçtik',
                        mesaj:
                            'Fotoğrafta bir banka kartı gördük. Farklıysa değiştirmen yeterli.',
                      ),
                      const SizedBox(height: 12),
                      const KampusIpucu(
                        ton: KampusTon.hata,
                        yogun: true,
                        baslik: 'Bir fotoğrafı gizleyemedik',
                        mesaj:
                            'Güvenliğin için o fotoğrafı bilgileri gizlenmeden yayınlamayız.',
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));

    KampusToast.goster(
      context: baglam,
      ton: KampusTon.sihir,
      baslik: 'İsmi fotoğraftan okuduk',
      mesaj:
          '"Nihat Doğan" olarak ekledik. Yanlışsa ilk adımdan düzeltebilirsin.',
      aksiyonEtiketi: 'Geri Al',
      aksiyon: () {},
      sure: const Duration(seconds: 30),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('İsmi fotoğraftan okuduk'), findsOneWidget);

    await tester.runAsync(() async {
      final sinir =
          cerceve.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final gorsel = await sinir.toImage(pixelRatio: 3);
      final png = await gorsel.toByteData(format: ui.ImageByteFormat.png);
      File(
        '$cikti/bildirimler.png',
      ).writeAsBytesSync(png!.buffer.asUint8List());
    });

    KampusToast.kapat();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpWidget(const SizedBox());
    debugDisableShadows = true; // test sonunda değişmemiş olmalı
  }, skip: cikti == null);
}
