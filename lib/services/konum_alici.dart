import 'dart:async';

import 'package:erzurum_kampus/widgets/kampus_bildirim.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

/// Telefonun bulunduğu yeri alır.
///
/// Alınamazsa nedenini (konum kapalı, izin yok, sinyal zayıf) söyler ve
/// gereken ayarı tek dokunuşla açtırır; ekranların ayrıca bir şey göstermesi
/// gerekmez.
abstract final class KonumAlici {
  static const _bekleme = Duration(seconds: 12);

  static Future<LatLng?> al() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        KampusToast.uyari(
          'Telefonunun konumu kapalı',
          mesaj: 'Açıp tekrar deneyebilir ya da haritadan seçebilirsin.',
          ikon: Icons.location_off_rounded,
          aksiyonEtiketi: 'Konumu Aç',
          aksiyon: () => unawaited(Geolocator.openLocationSettings()),
        );
        return null;
      }

      var izin = await Geolocator.checkPermission();
      if (izin == LocationPermission.denied) {
        izin = await Geolocator.requestPermission();
      }
      if (izin == LocationPermission.deniedForever) {
        KampusToast.uyari(
          'Konum izni kapalı',
          mesaj: 'Ayarlardan izin verebilir ya da haritadan seçebilirsin.',
          ikon: Icons.location_off_rounded,
          aksiyonEtiketi: 'Ayarları Aç',
          aksiyon: () => unawaited(Geolocator.openAppSettings()),
        );
        return null;
      }
      if (izin == LocationPermission.denied) {
        KampusToast.bilgi(
          'Konum izni verilmedi',
          mesaj: 'Sorun değil, yeri haritadan da seçebilirsin.',
          ikon: Icons.map_outlined,
        );
        return null;
      }

      return await _olc();
    } catch (e) {
      debugPrint('Konum alınamadı: $e');
      _bulunamadi();
      return null;
    }
  }

  static Future<LatLng?> _olc() async {
    try {
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(timeLimit: _bekleme),
      ).timeout(_bekleme + const Duration(seconds: 2));
      return LatLng(p.latitude, p.longitude);
    } on TimeoutException {
      // Kapalı alanda uydu bulunamayabilir: az önceki konum da işe yarar.
      final son = await Geolocator.getLastKnownPosition();
      if (son != null &&
          DateTime.now().difference(son.timestamp) <
              const Duration(minutes: 10)) {
        return LatLng(son.latitude, son.longitude);
      }
      _bulunamadi();
      return null;
    }
  }

  static void _bulunamadi() => KampusToast.uyari(
    'Konumunu bulamadık',
    mesaj:
        'Pencereye yakın bir yerde tekrar deneyebilir ya da haritadan '
        'seçebilirsin.',
    ikon: Icons.location_searching_rounded,
  );
}
