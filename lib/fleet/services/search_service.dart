import 'dart:convert';

import 'package:http/http.dart' as http;

import '../fleet_config.dart';
import '../models/stop_model.dart';
import 'api_exceptions.dart';
import 'analytics_service.dart';

class SearchService {
  static final Map<String, ({DateTime t, List<StopModel> items})> _cache = {};

  static Future<List<StopModel>> searchBestEffort({
    required String query,
    required double lat,
    required double lng,
  }) async {
    final q = query.trim();
    if (q.isEmpty) return [];

    ApiException? autosuggestError;

    try {
      final autosuggestItems = await autosuggest(
        query: q,
        lat: lat,
        lng: lng,
      );
      if (autosuggestItems.isNotEmpty || q.length < 3) {
        return autosuggestItems;
      }
    } on ApiException catch (e) {
      autosuggestError = e;
    }

    try {
      return await geocode(query: q, limit: 8);
    } on ApiException catch (e) {
      throw autosuggestError ?? e;
    }
  }

  static Future<List<StopModel>> autosuggest({
    required String query,
    required double lat,
    required double lng,
  }) async {
    final q = query.trim();
    if (q.isEmpty) return [];

    if (!FleetConfig.hasHereApiKey) {
      throw const MissingApiKeyException();
    }

    final cacheKey =
        '${q.toLowerCase()}|${lat.toStringAsFixed(3)}|${lng.toStringAsFixed(3)}';
    final cached = _cache[cacheKey];
    if (cached != null && DateTime.now().difference(cached.t).inSeconds < 30) {
      return cached.items;
    }

    final params = <String, String>{
      'q': q,
      'apiKey': FleetConfig.hereApiKey,
      'limit': '12',
      'lang': 'vi-VN',
      'show': 'details',
      'in': 'countryCode:VNM',
    };

    if (lat != 0 || lng != 0) {
      params['at'] = '$lat,$lng';
    }

    final uri = Uri.https(
      'autosuggest.search.hereapi.com',
      '/v1/autosuggest',
      params,
    );

    final requestId = DateTime.now().microsecondsSinceEpoch.toString();
    final t0 = DateTime.now();
    await AnalyticsService.track('autosuggest_requested', {
      'request_id': requestId,
      'q_len': q.length,
      'latlng_available': (lat != 0 || lng != 0),
    });

    final res = await http.get(uri);
    final latencyMs = DateTime.now().difference(t0).inMilliseconds;

    await AnalyticsService.track('autosuggest_received', {
      'request_id': requestId,
      'status': res.statusCode,
      'latency_ms': latencyMs,
    });

    if (res.statusCode != 200) {
      throw ApiException(
        _extractHereErrorMessage(
          res.body,
          fallback: 'Autosuggest failed',
        ),
        statusCode: res.statusCode,
        endpoint: uri.toString(),
      );
    }

    final data = jsonDecode(res.body);
    final results = _parseStops(data);

    _cache[cacheKey] = (t: DateTime.now(), items: results);
    return results;
  }

  static Future<List<StopModel>> geocode({
    required String query,
    int limit = 5,
  }) async {
    final q = query.trim();
    if (q.isEmpty) return [];

    if (!FleetConfig.hasHereApiKey) {
      throw const MissingApiKeyException();
    }

    final cacheKey = 'geocode|${q.toLowerCase()}|$limit';
    final cached = _cache[cacheKey];
    if (cached != null && DateTime.now().difference(cached.t).inSeconds < 60) {
      return cached.items;
    }

    final uri = Uri.https(
      'geocode.search.hereapi.com',
      '/v1/geocode',
      {
        'q': q,
        'apiKey': FleetConfig.hereApiKey,
        'limit': '$limit',
        'lang': 'vi-VN',
        'in': 'countryCode:VNM',
      },
    );

    final requestId = DateTime.now().microsecondsSinceEpoch.toString();
    final t0 = DateTime.now();
    await AnalyticsService.track('geocode_requested', {
      'request_id': requestId,
      'q_len': q.length,
    });

    final res = await http.get(uri);
    final latencyMs = DateTime.now().difference(t0).inMilliseconds;

    await AnalyticsService.track('geocode_received', {
      'request_id': requestId,
      'status': res.statusCode,
      'latency_ms': latencyMs,
    });

    if (res.statusCode != 200) {
      throw ApiException(
        _extractHereErrorMessage(
          res.body,
          fallback: 'Geocode failed',
        ),
        statusCode: res.statusCode,
        endpoint: uri.toString(),
      );
    }

    final data = jsonDecode(res.body);
    final results = _parseStops(data);

    _cache[cacheKey] = (t: DateTime.now(), items: results);
    return results;
  }

  static List<StopModel> _parseStops(dynamic data) {
    final items = data is Map<String, dynamic>
        ? (data['items'] as List<dynamic>? ?? const [])
        : const <dynamic>[];

    return items
        .where((e) => e is Map && e['position'] != null)
        .map((e) {
          final m = Map<String, dynamic>.from(e as Map);
          final pos = Map<String, dynamic>.from(m['position'] as Map);
          final title = (m['title'] ?? '').toString();

          String subtitle = '';
          final addr = m['address'];
          if (addr is Map && addr['label'] != null) {
            subtitle = (addr['label'] ?? '').toString();
          }
          if (subtitle.trim() == title.trim()) {
            subtitle = '';
          }

          return StopModel(
            lat: (pos['lat'] as num).toDouble(),
            lng: (pos['lng'] as num).toDouble(),
            name: title,
            subtitle: subtitle,
          );
        })
        .toList(growable: false);
  }

  static String _extractHereErrorMessage(
    String body, {
    required String fallback,
  }) {
    try {
      final json = jsonDecode(body);
      if (json is Map<String, dynamic>) {
        final candidates = <String>[
          (json['title'] ?? '').toString(),
          (json['cause'] ?? '').toString(),
          (json['error_description'] ?? '').toString(),
          (json['error'] ?? '').toString(),
          (json['message'] ?? '').toString(),
        ].where((e) => e.trim().isNotEmpty).toList();

        final issues = json['issues'];
        if (issues is List && issues.isNotEmpty) {
          final first = issues.first;
          if (first is Map<String, dynamic>) {
            final issueText = (first['message'] ?? first['cause'] ?? '').toString();
            if (issueText.trim().isNotEmpty) {
              candidates.add(issueText);
            }
          }
        }

        if (candidates.isNotEmpty) {
          return candidates.first;
        }
      }
    } catch (_) {}

    return fallback;
  }
}

