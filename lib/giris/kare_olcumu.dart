import 'dart:ui' show FramePhase;

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// Cihazda akıcılık ölçümü: her karenin başlangıç anını (ilk kareye göre),
/// kurma (UI) ve çizim (raster) süresini logcat'e yazar. Yalnızca
/// `--dart-define=KARE_OLCUMU=true` ile derlenince çalışır; normal derlemede
/// [acik] false olduğundan derleyici bu kodu tamamen atar.
abstract final class KareOlcumu {
  static const acik = bool.fromEnvironment('KARE_OLCUMU');
  static bool _basladi = false;
  static int? _ilk;

  /// `--dart-define=KARE_AYRINTI=true`: zaman çizelgesine her widget
  /// kurulumunu ve yerleşimini de yazar (DevTools / VM servisiyle okunur).
  static const ayrinti = bool.fromEnvironment('KARE_AYRINTI');

  static void baslat() {
    if (!acik || _basladi) return;
    _basladi = true;
    if (ayrinti) {
      debugProfileBuildsEnabled = true;
      debugProfileLayoutsEnabled = true;
    }
    SchedulerBinding.instance.addTimingsCallback((kareler) {
      final satir = StringBuffer('KARE');
      for (final k in kareler) {
        final an = k.timestampInMicroseconds(FramePhase.vsyncStart);
        final ilk = _ilk ??= an;
        satir.write(
          ' ${((an - ilk) / 1000).round()}:'
          '${_ms(k.buildDuration)}/${_ms(k.rasterDuration)}',
        );
      }
      debugPrint(satir.toString());
    });
  }

  static String _ms(Duration d) => (d.inMicroseconds / 1000).toStringAsFixed(1);
}
