import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  LocationResult
// ─────────────────────────────────────────────────────────────────────────────

class LocationResult {
  final double? lat;
  final double? lng;
  final String address;

  const LocationResult({this.lat, this.lng, required this.address});

  bool get hasCoordinates => lat != null && lng != null;

  String get coordsText =>
      '${lat!.toStringAsFixed(5)}°N, ${lng!.toStringAsFixed(5)}°E';
}

// ─────────────────────────────────────────────────────────────────────────────
//  LocationService
// ─────────────────────────────────────────────────────────────────────────────

class LocationService {
  LocationService._();
  static final LocationService instance = LocationService._();

  // Returns null if permission denied, service off, or timeout
  Future<LocationResult?> getCurrentLocation() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return null;

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) return null;
    }
    if (permission == LocationPermission.deniedForever) return null;

    try {
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      ).timeout(const Duration(seconds: 15));

      String address =
          '${position.latitude.toStringAsFixed(5)}°N, ${position.longitude.toStringAsFixed(5)}°E';

      try {
        final placemarks = await placemarkFromCoordinates(
          position.latitude,
          position.longitude,
        );
        if (placemarks.isNotEmpty) {
          final p = placemarks.first;
          final parts = <String>[];
          // name field sometimes contains plus-code garbage
          if (p.name != null &&
              p.name!.isNotEmpty &&
              !p.name!.contains('+') &&
              p.name != p.street) {
            parts.add(p.name!);
          }
          if (p.subLocality != null && p.subLocality!.isNotEmpty) {
            parts.add(p.subLocality!);
          }
          if (p.locality != null && p.locality!.isNotEmpty) {
            parts.add(p.locality!);
          }
          if (parts.isNotEmpty) address = parts.join(', ');
        }
      } catch (_) {
        // Geocoding failed — keep coordinate string
      }

      return LocationResult(
        lat: position.latitude,
        lng: position.longitude,
        address: address,
      );
    } catch (_) {
      return null;
    }
  }

  Future<bool> isPermissionDeniedForever() async {
    final p = await Geolocator.checkPermission();
    return p == LocationPermission.deniedForever;
  }

  Future<bool> isServiceEnabled() => Geolocator.isLocationServiceEnabled();
}
