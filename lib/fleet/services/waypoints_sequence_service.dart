import 'dart:convert';

import 'package:http/http.dart' as http;

import '../fleet_config.dart';
import '../models/stop_model.dart';
import '../models/vehicle_model.dart';
import '../models/truck_option_model.dart';
import 'api_exceptions.dart';
import 'analytics_service.dart';

class WaypointsSequenceService {
  static Future<List<StopModel>> optimizeStops({
    required List<StopModel> stops,
    required VehicleModel vehicle,
    required TruckOptionModel truck,
    bool trafficEnabled = false,
    String improveFor = 'time',
  }) async {
    if (stops.length < 3) return stops;

    if (!FleetConfig.hasHereApiKey) {
      throw const MissingApiKeyException();
    }

    final requestId = DateTime.now().microsecondsSinceEpoch.toString();
    final t0 = DateTime.now();

    final idToStop = <String, StopModel>{};
    final startId = 'START';
    idToStop[startId] = stops.first;

    final query = <String, String>{
      'start': '$startId;${stops.first.lat},${stops.first.lng}',
      'improveFor': improveFor,
      'mode': _mode(vehicle, trafficEnabled),
      'apiKey': FleetConfig.hereApiKey,
    };

    for (int i = 1; i < stops.length; i++) {
      final id = 'D$i';
      idToStop[id] = stops[i];
      query['destination$i'] = '$id;${stops[i].lat},${stops[i].lng}';
    }

    if (_vehicleIsTruck(vehicle)) {
      query.addAll({
        'height': truck.height.toString(),
        'width': truck.width.toString(),
        'length': truck.length.toString(),
        'limitedWeight': truck.grossWeight.toString(),
      });
    }

    final uri = Uri.https('wps.hereapi.com', '/v8/findsequence2', query);

    await AnalyticsService.track('wps_requested', {
      'request_id': requestId,
      'stop_count': stops.length,
      'improve_for': improveFor,
      'traffic': trafficEnabled,
      'vehicle': vehicle.mode,
    });

    final res = await http.get(uri);
    final latencyMs = DateTime.now().difference(t0).inMilliseconds;

    if (res.statusCode != 200) {
      await AnalyticsService.track('wps_failed', {
        'request_id': requestId,
        'status': res.statusCode,
        'latency_ms': latencyMs,
      });
      throw ApiException(
        _extractHereErrorMessage(
          res.body,
          fallback: 'Optimize route failed',
        ),
        statusCode: res.statusCode,
        endpoint: uri.toString(),
      );
    }

    final data = jsonDecode(res.body);
    final results = (data['results'] as List?) ?? const [];
    if (results.isEmpty) {
      await AnalyticsService.track('wps_failed', {
        'request_id': requestId,
        'status': res.statusCode,
        'latency_ms': latencyMs,
        'error_type': 'no_results',
      });
      return stops;
    }

    final first = results.first as Map;
    final waypoints = (first['waypoints'] as List?) ?? const [];
    if (waypoints.isEmpty) return stops;

    final ordered = waypoints
        .whereType<Map>()
        .map((w) {
          final id = (w['id'] ?? '').toString();
          final seq = (w['sequence'] as num?)?.toInt() ?? 999999;
          return (id: id, seq: seq);
        })
        .toList()
      ..sort((a, b) => a.seq.compareTo(b.seq));

    final optimized = <StopModel>[];
    for (final entry in ordered) {
      final stop = idToStop[entry.id];
      if (stop != null) {
        optimized.add(stop);
      }
    }

    if (optimized.length < 2) return stops;

    await AnalyticsService.track('wps_succeeded', {
      'request_id': requestId,
      'status': res.statusCode,
      'latency_ms': latencyMs,
      'optimized_count': optimized.length,
      'end_free': true,
    });

    return optimized;
  }

  static bool _vehicleIsTruck(VehicleModel vehicle) => vehicle.mode == 'truck';

  static String _mode(VehicleModel vehicle, bool trafficEnabled) {
    final traffic = trafficEnabled ? 'enabled' : 'disabled';
    final type = _vehicleIsTruck(vehicle) ? 'truck' : 'car';
    return 'fastest;$type;traffic:$traffic;';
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

