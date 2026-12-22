import 'dart:async';

import 'package:flutter/foundation.dart';

/// Yazılıp gönderilmemiş mesajlar.
///
/// Sohbetten çıkınca yarım kalan yazı kaybolmasın: geri dönünce kutuda durur,
/// mesaj listesinde "Taslak" olarak görünür. Uygulama açık kaldığı sürece
/// bellekte tutulur, çıkış yapılınca silinir.
abstract final class SohbetTaslaklari {
  static final Map<String, String> _taslaklar = {};
  static final ValueNotifier<int> _degisim = ValueNotifier(0);

  /// Bir taslak değişince haber verir.
  static Listenable get degisim => _degisim;

  static String? al(String kisi) => _taslaklar[kisi];

  /// Boş metin taslağı siler.
  static void koy(String kisi, String metin) {
    final m = metin.trimRight();
    if (m.trim().isEmpty) {
      if (_taslaklar.remove(kisi) == null) return;
    } else {
      if (_taslaklar[kisi] == m) return;
      _taslaklar[kisi] = m;
    }
    // Ekran kapanırken çağrılır; dinleyenler ağaç yerleştikten sonra yenilensin.
    scheduleMicrotask(() => _degisim.value++);
  }

  static void unut() => _taslaklar.clear();
}
