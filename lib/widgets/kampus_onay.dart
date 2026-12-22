import 'package:erzurum_kampus/theme/app_colors.dart';
import 'package:flutter/material.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  kampusOnay — uygulamanın tek onay penceresi
//
//  "Emin misin?" soruları her ekranda aynı görünsün ve karanlık temada da
//  okunabilsin diye tek yerde durur. Geri alınamayan işlemlerde [tehlikeli]
//  verilir; onay butonu kırmızı olur.
// ─────────────────────────────────────────────────────────────────────────────

/// Onaylanırsa `true`; vazgeçilir ya da dışına dokunulursa `false`.
Future<bool> kampusOnay(
  BuildContext context, {
  required String baslik,
  required String mesaj,
  required String onay,
  String vazgec = 'Vazgeç',
  bool tehlikeli = false,
  IconData? ikon,
  Widget? icerik,
}) async {
  final sonuc = await showDialog<bool>(
    context: context,
    builder: (_) => _OnayPenceresi(
      baslik: baslik,
      mesaj: mesaj,
      onay: onay,
      vazgec: vazgec,
      tehlikeli: tehlikeli,
      ikon: ikon,
      icerik: icerik,
    ),
  );
  return sonuc ?? false;
}

class _OnayPenceresi extends StatelessWidget {
  const _OnayPenceresi({
    required this.baslik,
    required this.mesaj,
    required this.onay,
    required this.vazgec,
    required this.tehlikeli,
    required this.ikon,
    required this.icerik,
  });

  final String baslik;
  final String mesaj;
  final String onay;
  final String vazgec;
  final bool tehlikeli;
  final IconData? ikon;

  /// Mesajın altında, düğmelerin üstünde duran ayrıntılar.
  final Widget? icerik;

  @override
  Widget build(BuildContext context) {
    final dolgu = tehlikeli ? const Color(0xFFDC2626) : const Color(0xFF4F46E5);
    final kenarli = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));

    // Uzun etiketler ("Engeli Kaldır") iki satıra bölünmek yerine küçülür.
    Widget etiket(String m, FontWeight w) => FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            m,
            maxLines: 1,
            style: TextStyle(fontSize: 14.5, fontWeight: w),
          ),
        );

    return Dialog(
      backgroundColor: context.kcSurf,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (ikon != null) ...[
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: tehlikeli ? context.kcHataZemin : context.kcVurguZemin,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Icon(
                    ikon,
                    size: 26,
                    color: tehlikeli ? context.kcHata : context.kcVurgu,
                  ),
                ),
                const SizedBox(height: 16),
              ],
              Text(
                baslik,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                  height: 1.25,
                  color: context.kcText,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                mesaj,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, height: 1.5, color: context.kcSub),
              ),
              if (icerik != null) ...[
                const SizedBox(height: 18),
                icerik!,
              ],
              const SizedBox(height: 22),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context, false),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        side: BorderSide(color: context.kcBord),
                        foregroundColor: context.kcText,
                        shape: kenarli,
                      ),
                      child: etiket(vazgec, FontWeight.w600),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        backgroundColor: dolgu,
                        foregroundColor: Colors.white,
                        shape: kenarli,
                      ),
                      child: etiket(onay, FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
