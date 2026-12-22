import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';

/// Sohbetin turkuaz tonları. Beyaz yazı taşıyan ve yazı olarak kullanılan
/// tonlar okunabilirlik için ayrıdır (kontrast en az 4,5:1).
extension SohbetRenkleri on BuildContext {
  /// Kendi mesaj balonum; üstündeki yazı beyazdır.
  Color get sohbetBalon => const Color(0xFF0C8576);

  /// Karşıdan gelen balon.
  Color get sohbetGelen => isDark ? kcSurf2 : kcSurf;

  /// Yazı ve ikon vurgusu.
  Color get sohbetVurgu =>
      isDark ? const Color(0xFF2DD4BF) : const Color(0xFF0F766E);

  /// Vurgulu çip ve alıntı zemini.
  Color get sohbetVurguZemin =>
      isDark ? const Color(0xFF12322E) : const Color(0xFFE3F6F2);
}

/// Gönder düğmesinin geçişi.
const sohbetGecisi = LinearGradient(
  colors: [Color(0xFF0D9488), Color(0xFF0284C7)],
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
);
