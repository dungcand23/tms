import 'dart:convert';

import 'package:http/http.dart' as http;

import '../fleet_config.dart';
import '../models/stop_model.dart';
import '../models/vehicle_model.dart';
import '../models/truck_option_model.dart';
import 'api_exceptions.dart';
import 'analytics_service.dart';

class RoutingResult {
  final List<String> polylinesEncoded;
  final double distanceKm;
  final double durationMin;

  RoutingResult({
    required this.polylinesEncoded,
    required this.distanceKm,
    required this.durationMin,
  });
}

class RoutingService {
  static Future<RoutingResult?> buildRoute({
    required List<StopModel> stops,
    required VehicleModel vehicle,
    required TruckOptionModel truck,
    bool trafficEnabled = false,
  }) async {
    if (stops.length < 2) return null;

    if (!FleetConfig.hasHereApiKey) {
      await AnalyticsService.track('route_failed', {
        'error_type': 'missing_api_key',
      });
      throw const MissingApiKeyException();
    }

    final requestId = DateTime.now().microsecondsSinceEpoch.toString();
    final transportMode = _mapVehicleModeToHere(vehicle.mode);

    final origin = '${stops.first.lat},${stops.first.lng}';
    final destination = '${stops.last.lat},${stops.last.lng}';
    final via = stops.length > 2
        ? stops
            .sublist(1, stops.length - 1)
            .map((s) => '${s.lat},${s.lng}')
            .toList()
        : <String>[];

    final query = <String, String>{
      'transportMode': transportMode,
      'routingMode': 'fast',
      'origin': origin,
      'destination': destination,
      'return': 'polyline,summary',
      'apiKey': FleetConfig.hereApiKey,
    };

    if (trafficEnabled) {
      query['departureTime'] = 'any';
    }

    if (transportMode == 'truck') {
      query.addAll({
        'truck[height]': truck.height.toString(),
        'truck[width]': truck.width.toString(),
        'truck[length]': truck.length.toString(),
        'truck[grossWeight]': truck.grossWeight.toString(),
        'truck[axleCount]': truck.axleCount.toString(),
      });
    }

    final uri = _buildRoutingV8Uri(query, via);

    final t0 = DateTime.now();
    await AnalyticsService.track('route_requested', {
      'request_id': requestId,
      'stop_count': stops.length,
      'vehicle': transportMode,
      'traffic': trafficEnabled,
      'truck_params_present': transportMode == 'truck',
    });

    final res = await http.get(uri);
    final latencyMs = DateTime.now().difference(t0).inMilliseconds;

    if (res.statusCode != 200) {
      await AnalyticsService.track('route_failed', {
        'request_id': requestId,
        'status': res.statusCode,
        'latency_ms': latencyMs,
        'error_type': 'http_error',
      });
      throw ApiException(
        _extractHereErrorMessage(
          res.body,
          fallback: 'Routing failed',
        ),
        statusCode: res.statusCode,
        endpoint: uri.toString(),
      );
    }

    final data = jsonDecode(res.body);

    final routes = data['routes'] as List<dynamic>? ?? [];
    if (routes.isEmpty) {
      await AnalyticsService.track('route_failed', {
        'request_id': requestId,
        'status': res.statusCode,
        'latency_ms': latencyMs,
        'error_type': 'no_routes',
      });
      return null;
    }

    final firstRoute = routes.first;
    final sections = firstRoute['sections'] as List<dynamic>? ?? [];
    if (sections.isEmpty) {
      await AnalyticsService.track('route_failed', {
        'request_id': requestId,
        'status': res.statusCode,
        'latency_ms': latencyMs,
        'error_type': 'no_sections',
      });
      return null;
    }

    double distanceMeters = 0.0;
    double durationSeconds = 0.0;
    final encodedSections = <String>[];

    for (final section in sections) {
      final summary = section['summary'] ?? {};
      distanceMeters += (summary['length'] as num?)?.toDouble() ?? 0.0;
      durationSeconds += (summary['duration'] as num?)?.toDouble() ?? 0.0;

      final polylineEncoded = section['polyline'] as String?;
      if (polylineEncoded != null && polylineEncoded.isNotEmpty) {
        encodedSections.add(polylineEncoded);
      }
    }

    final distanceKm = distanceMeters / 1000.0;
    final durationMin = durationSeconds / 60.0;

    await AnalyticsService.track('route_succeeded', {
      'request_id': requestId,
      'status': res.statusCode,
      'latency_ms': latencyMs,
      'distance_km': double.parse(distanceKm.toStringAsFixed(3)),
      'duration_min': double.parse(durationMin.toStringAsFixed(2)),
      'polyline_sections': encodedSections.length,
    });

    return RoutingResult(
      polylinesEncoded: encodedSections,
      distanceKm: distanceKm,
      durationMin: durationMin,
    );
  }

  static String _mapVehicleModeToHere(String mode) {
    switch (mode) {
      case 'scooter':
        return 'scooter';
      case 'truck':
        return 'truck';
      case 'car':
      default:
        return 'car';
    }
  }

  static Uri _buildRoutingV8Uri(Map<String, String> query, List<String> via) {
    final parts = <String>[];

    void addPair(String key, String value) {
      parts.add(
        '${Uri.encodeQueryComponent(key)}=${Uri.encodeQueryComponent(value)}',
      );
    }

    final keys = query.keys.toList()..sort();
    for (final key in keys) {
      addPair(key, query[key] ?? '');
    }
    for (final value in via) {
      addPair('via', value);
    }

    final queryString = parts.join('&');
    return Uri.parse('https://router.hereapi.com/v8/routes?$queryString');
  }

  static String _extractHereErrorMessage(
    String body, {
    required String fallback,
  }) {
    try {
      final json = jsonDecode(body);
      if (json is Map<String, dynamic>) {
        final messages = <String>[
          (json['title'] ?? '').toString(),
          (json['cause'] ?? '').toString(),
          (json['error_description'] ?? '').toString(),
          (json['error'] ?? '').toString(),
          (json['message'] ?? '').toString(),
        ].where((e) => e.trim().isNotEmpty).toList();

        if (messages.isNotEmpty) {
          return messages.first;
        }
      }
    } catch (_) {}

    return fallback;
  }
}

