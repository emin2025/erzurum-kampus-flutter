import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'app_colors.dart';

/// Uygulamanın tüm ThemeData yapılandırması.
/// main.dart bunu import eder ve MaterialApp'e geçirir.
abstract final class AppTheme {
  static ThemeData get light {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: AppColors.background,

      // --- Renk Şeması ---
      colorScheme: const ColorScheme.light(
        primary: AppColors.accent,
        onPrimary: AppColors.textOnDark,
        primaryContainer: AppColors.accentSoft,
        onPrimaryContainer: AppColors.primary,
        secondary: AppColors.primary,
        onSecondary: AppColors.textOnDark,
        surface: AppColors.surface,
        onSurface: AppColors.textPrimary,
        error: AppColors.error,
        onError: AppColors.textOnDark,
        outline: AppColors.border,
        outlineVariant: AppColors.surfaceSecondary,
      ),

      // --- Yazı Tipleri (system default — ileride Google Fonts eklenebilir) ---
      textTheme: const TextTheme(
        // Sayfa Başlıkları
        displayLarge: TextStyle(fontSize: 40, fontWeight: FontWeight.w800, letterSpacing: -1.5, color: AppColors.textPrimary, height: 1.1),
        displayMedium: TextStyle(fontSize: 32, fontWeight: FontWeight.w800, letterSpacing: -1.2, color: AppColors.textPrimary, height: 1.1),
        displaySmall: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, letterSpacing: -0.8, color: AppColors.textPrimary, height: 1.2),

        // İçerik Başlıkları
        headlineMedium: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: -0.4, color: AppColors.textPrimary),
        headlineSmall: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, letterSpacing: -0.3, color: AppColors.textPrimary),

        // Gövde Metni
        titleMedium: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
        titleSmall: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
        bodyLarge: TextStyle(fontSize: 16, fontWeight: FontWeight.w400, color: AppColors.textPrimary, height: 1.5),
        bodyMedium: TextStyle(fontSize: 14, fontWeight: FontWeight.w400, color: AppColors.textSecondary, height: 1.5),
        bodySmall: TextStyle(fontSize: 12, fontWeight: FontWeight.w400, color: AppColors.textMuted, height: 1.4),

        // Etiketler
        labelLarge: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, letterSpacing: 0.1, color: AppColors.textOnDark),
        labelMedium: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textSecondary),
        labelSmall: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 0.4, color: AppColors.textMuted),
      ),

      // --- AppBar ---
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.background,
        elevation: 0,
        scrolledUnderElevation: 0,
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.dark,
          statusBarBrightness: Brightness.light,
        ),
        iconTheme: IconThemeData(color: AppColors.textPrimary, size: 22),
        titleTextStyle: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
      ),

      // --- ElevatedButton ---
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.accent,
          foregroundColor: AppColors.textOnDark,
          minimumSize: const Size(double.infinity, 56),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          elevation: 0,
          shadowColor: Colors.transparent,
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, letterSpacing: 0.2),
        ),
      ),

      // --- OutlinedButton ---
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.textPrimary,
          minimumSize: const Size(double.infinity, 56),
          side: const BorderSide(color: AppColors.border, width: 1.5),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ),

      // --- TextButton ---
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.accent,
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),

      // --- InputDecoration (TextField default) ---
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surfaceSecondary,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
        labelStyle: const TextStyle(color: AppColors.textSecondary, fontWeight: FontWeight.w500),
        floatingLabelStyle: const TextStyle(color: AppColors.accent, fontWeight: FontWeight.w600),
        helperStyle: const TextStyle(fontSize: 12, height: 1.35, color: AppColors.textSecondary),
        counterStyle: const TextStyle(fontSize: 11.5, color: AppColors.textMuted),
        prefixIconColor: AppColors.textMuted,
        suffixIconColor: AppColors.textMuted,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: AppColors.border)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: AppColors.accent, width: 2)),
        errorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: AppColors.error, width: 1.5)),
        focusedErrorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: AppColors.error, width: 2)),
        errorStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.error),
        errorMaxLines: 2,
      ),

      // --- Checkbox ---
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return AppColors.accent;
          return Colors.transparent;
        }),
        checkColor: WidgetStateProperty.all(AppColors.textOnDark),
        side: const BorderSide(color: AppColors.border, width: 2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
      ),

      // --- Divider ---
      dividerTheme: const DividerThemeData(color: AppColors.border, thickness: 1, space: 0),

      // --- SnackBar ---
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.primary,
        contentTextStyle: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w500),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        behavior: SnackBarBehavior.floating,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      ),
    );
  }

  // ── Karanlık mod renk paleti (Instagram standardı) ──────────────────────
  // Arka plan: #0A0A0A (saf siyah değil, göz yormayan yumuşak siyah)
  // Yüzey   : #141414 (kartlar, menüler)
  // Yüzey 2  : #1F1F1F (input alanları, chip arka planı)
  // Kenar    : #2A2A2A (ince sınır çizgileri)
  // Metin    : #F5F5F5 / #9A9A9A / #7D7D7D

  static const Color _darkBg        = Color(0xFF0A0A0A);
  static const Color _darkSurface   = Color(0xFF141414);
  static const Color _darkSurface2  = Color(0xFF1F1F1F);
  static const Color _darkBorder    = Color(0xFF2A2A2A);
  static const Color _darkText      = Color(0xFFF5F5F5);
  static const Color _darkTextSub   = Color(0xFF9A9A9A);
  static const Color _darkTextMuted = AppColors.darkMuted;

  static ThemeData get dark {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: _darkBg,

      colorScheme: const ColorScheme.dark(
        primary:            AppColors.accent,
        onPrimary:          Colors.white,
        primaryContainer:   Color(0xFF1E1B4B),
        onPrimaryContainer: Color(0xFFC7D2FE),
        secondary:          Color(0xFF818CF8),
        onSecondary:        Colors.white,
        surface:            _darkSurface,
        onSurface:          _darkText,
        surfaceContainerHighest: _darkSurface2,
        error:              Color(0xFFF87171),
        onError:            Colors.white,
        outline:            _darkBorder,
        outlineVariant:     _darkSurface2,
      ),

      textTheme: const TextTheme(
        displayLarge:  TextStyle(fontSize: 40, fontWeight: FontWeight.w800, letterSpacing: -1.5, color: _darkText,    height: 1.1),
        displayMedium: TextStyle(fontSize: 32, fontWeight: FontWeight.w800, letterSpacing: -1.2, color: _darkText,    height: 1.1),
        displaySmall:  TextStyle(fontSize: 26, fontWeight: FontWeight.w700, letterSpacing: -0.8, color: _darkText,    height: 1.2),
        headlineMedium:TextStyle(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: -0.4, color: _darkText),
        headlineSmall: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, letterSpacing: -0.3, color: _darkText),
        titleMedium:   TextStyle(fontSize: 16, fontWeight: FontWeight.w600,                      color: _darkText),
        titleSmall:    TextStyle(fontSize: 14, fontWeight: FontWeight.w600,                      color: _darkText),
        bodyLarge:     TextStyle(fontSize: 16, fontWeight: FontWeight.w400,                      color: _darkText,    height: 1.5),
        bodyMedium:    TextStyle(fontSize: 14, fontWeight: FontWeight.w400,                      color: _darkTextSub, height: 1.5),
        bodySmall:     TextStyle(fontSize: 12, fontWeight: FontWeight.w400,                      color: _darkTextMuted, height: 1.4),
        labelLarge:    TextStyle(fontSize: 15, fontWeight: FontWeight.w700, letterSpacing: 0.1,  color: Colors.white),
        labelMedium:   TextStyle(fontSize: 13, fontWeight: FontWeight.w600,                      color: _darkTextSub),
        labelSmall:    TextStyle(fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 0.4,  color: _darkTextMuted),
      ),

      appBarTheme: const AppBarTheme(
        backgroundColor: _darkBg,
        elevation: 0,
        scrolledUnderElevation: 0,
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor:           Colors.transparent,
          statusBarIconBrightness:  Brightness.light,
          statusBarBrightness:      Brightness.dark,
        ),
        iconTheme:      IconThemeData(color: _darkText, size: 22),
        titleTextStyle: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: _darkText),
      ),

      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.accent,
          foregroundColor: Colors.white,
          minimumSize: const Size(double.infinity, 56),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          elevation: 0,
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
      ),

      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: _darkText,
          minimumSize: const Size(double.infinity, 56),
          side: const BorderSide(color: _darkBorder, width: 1.5),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ),

      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.accent,
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),

      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: _darkSurface2,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
        labelStyle:         const TextStyle(color: _darkTextSub,   fontWeight: FontWeight.w500),
        floatingLabelStyle: const TextStyle(color: AppColors.accent, fontWeight: FontWeight.w600),
        hintStyle:          const TextStyle(color: _darkTextMuted),
        helperStyle:        const TextStyle(fontSize: 12, height: 1.35, color: _darkTextSub),
        counterStyle:       const TextStyle(fontSize: 11.5, color: _darkTextMuted),
        prefixIconColor:    _darkTextMuted,
        suffixIconColor:    _darkTextMuted,
        border:            OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
        enabledBorder:     OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: _darkBorder)),
        focusedBorder:     OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: AppColors.accent, width: 2)),
        errorBorder:       OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0xFFF87171), width: 1.5)),
        focusedErrorBorder:OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0xFFF87171), width: 2)),
        errorStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: Color(0xFFF87171)),
      ),

      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((s) =>
            s.contains(WidgetState.selected) ? AppColors.accent : Colors.transparent),
        checkColor:  WidgetStateProperty.all(Colors.white),
        side: const BorderSide(color: _darkBorder, width: 2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
      ),

      dividerTheme: const DividerThemeData(color: _darkBorder, thickness: 1, space: 0),

      snackBarTheme: SnackBarThemeData(
        backgroundColor: _darkSurface,
        contentTextStyle: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w500),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        behavior: SnackBarBehavior.floating,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      ),

      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: _darkSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),

      dialogTheme: DialogThemeData(
        backgroundColor: _darkSurface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),

      popupMenuTheme: const PopupMenuThemeData(
        color: _darkSurface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(14))),
        textStyle: TextStyle(color: _darkText, fontSize: 14),
      ),
    );
  }
}
