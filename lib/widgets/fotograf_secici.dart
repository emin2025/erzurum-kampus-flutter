import 'dart:io';

import 'package:erzurum_kampus/theme/app_colors.dart';
import 'package:erzurum_kampus/widgets/kampus_bildirim.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

/// Kamera mı galeri mi diye sorar, seçilen fotoğrafları küçültülmüş getirir.
/// Erişim izni yoksa ne yapılacağını söyler. Vazgeçilirse liste boştur.
abstract final class FotografSecici {
  static Future<List<File>> sec(
    BuildContext context, {
    int enFazla = 1,
    double enBoyut = 1600,
    int kalite = 80,
  }) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final kaynak = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (_) => const _KaynakSecimi(),
    );
    if (kaynak == null) return const [];

    final kamera = kaynak == ImageSource.camera;
    try {
      final secici = ImagePicker();
      final List<XFile> secilen;
      if (kamera || enFazla == 1) {
        final f = await secici.pickImage(
          source: kaynak,
          maxWidth: enBoyut,
          maxHeight: enBoyut,
          imageQuality: kalite,
        );
        secilen = [?f];
      } else {
        secilen = await secici.pickMultiImage(
          maxWidth: enBoyut,
          maxHeight: enBoyut,
          imageQuality: kalite,
          limit: enFazla,
        );
      }
      if (secilen.length > enFazla) {
        KampusToast.bilgi(
          'Tek seferde en fazla $enFazla fotoğraf',
          mesaj: 'Seçtiklerinin ilk $enFazla tanesini aldık.',
          ikon: Icons.photo_library_outlined,
        );
      }
      return [for (final x in secilen.take(enFazla)) File(x.path)];
    } on PlatformException catch (e) {
      debugPrint('Fotoğraf seçilemedi: $e');
      KampusToast.uyari(
        kamera ? 'Kamera açılamadı' : 'Fotoğraflarına ulaşılamadı',
        mesaj: kamera
            ? 'Telefonunun ayarlarından kamera iznini açıp tekrar dener misin?'
            : 'Telefonunun ayarlarından fotoğraf iznini açıp tekrar dener misin?',
        ikon: kamera
            ? Icons.no_photography_outlined
            : Icons.photo_library_outlined,
      );
      return const [];
    }
  }
}

class _KaynakSecimi extends StatelessWidget {
  const _KaynakSecimi();

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Container(
        margin: const EdgeInsets.all(12),
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
        decoration: BoxDecoration(
          color: context.kcSurf,
          borderRadius: BorderRadius.circular(26),
        ),
        // İki kutu aynı boyda durur ama içerikten fazla uzamaz.
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _Kaynak(
                  ikon: Icons.photo_camera_rounded,
                  etiket: 'Fotoğraf Çek',
                  renkler: const [Color(0xFF10B981), Color(0xFF0EA5E9)],
                  kaynak: ImageSource.camera,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _Kaynak(
                  ikon: Icons.photo_library_rounded,
                  etiket: 'Galeriden Seç',
                  renkler: const [Color(0xFF6366F1), Color(0xFF8B5CF6)],
                  kaynak: ImageSource.gallery,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Kaynak extends StatelessWidget {
  const _Kaynak({
    required this.ikon,
    required this.etiket,
    required this.renkler,
    required this.kaynak,
  });

  final IconData ikon;
  final String etiket;
  final List<Color> renkler;
  final ImageSource kaynak;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: context.kcAlan,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.pop(context, kaynak),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: renkler,
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Icon(ikon, color: Colors.white, size: 24),
              ),
              const SizedBox(height: 10),
              Text(
                etiket,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: context.kcText,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
