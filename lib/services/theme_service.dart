import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Uygulama temasını yöneten singleton.
/// ValueNotifier olduğu için ValueListenableBuilder ile reaktif çalışır.
class ThemeService extends ValueNotifier<ThemeMode> {
  ThemeService._() : super(ThemeMode.light);
  static final instance = ThemeService._();

  static const _key = 'app_theme_mode';

  /// Kaydedilmiş tercihi yükle. main() içinde await ile çağrılmalı.
  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_key);
    value = saved == 'dark' ? ThemeMode.dark : ThemeMode.light;
  }

  /// Temayı tersine çevir ve kaydet.
  Future<void> toggle() async {
    value = isDark ? ThemeMode.light : ThemeMode.dark;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, isDark ? 'dark' : 'light');
  }

  bool get isDark => value == ThemeMode.dark;
}
