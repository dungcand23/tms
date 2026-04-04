import 'package:geolocator/geolocator.dart';

import '../fleet_config.dart';

class LocationService {
  static Map<String, double>? _cachedLocation;
  static DateTime? _cachedAt;
  /// Lấy vị trí hiện tại (best-effort).
  ///
  /// - Nếu user từ chối permission hoặc không có GPS -> fallback về default center
  static Future<Map<String, double>> getMyLocation({Duration timeout = const Duration(seconds: 6)}) async {
    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) {
        return _fallback();
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
        return _fallback();
      }

      final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.medium,
        timeLimit: timeout,
      );
      final value = {
        'lat': pos.latitude,
        'lng': pos.longitude,
      };
      _cachedLocation = value;
      _cachedAt = DateTime.now();
      return value;
    } catch (_) {
      return _fallback();
    }
  }

  static Future<Map<String, double>> getCachedOrCurrentLocation({
    Duration timeout = const Duration(seconds: 6),
    Duration ttl = const Duration(minutes: 3),
  }) async {
    final cached = _cachedLocation;
    final at = _cachedAt;
    if (cached != null && at != null && DateTime.now().difference(at) <= ttl) {
      return cached;
    }
    return getMyLocation(timeout: timeout);
  }

  static void clearCachedLocation() {
    _cachedLocation = null;
    _cachedAt = null;
  }

  static Map<String, double> _fallback() => {
        'lat': FleetConfig.defaultLat,
        'lng': FleetConfig.defaultLng,
      };
}

