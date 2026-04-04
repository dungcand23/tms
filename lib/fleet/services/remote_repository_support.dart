import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

class RemoteRepositoryException implements Exception {
  final String message;
  final int? statusCode;
  final Object? cause;

  const RemoteRepositoryException(this.message, {this.statusCode, this.cause});

  @override
  String toString() => 'RemoteRepositoryException(message: $message, statusCode: $statusCode, cause: $cause)';
}

class RemoteRepositorySupport {
  static const Duration defaultTimeout = Duration(seconds: 15);

  static Future<http.Response> guard(
    Future<http.Response> Function() request, {
    String action = 'request',
    Duration timeout = defaultTimeout,
  }) async {
    try {
      return await request().timeout(timeout);
    } on TimeoutException catch (e) {
      throw RemoteRepositoryException('Timeout while trying to $action', cause: e);
    } on http.ClientException catch (e) {
      throw RemoteRepositoryException('Network error while trying to $action', cause: e);
    } catch (e) {
      throw RemoteRepositoryException('Unexpected error while trying to $action', cause: e);
    }
  }

  static Map<String, dynamic> decodeMap(http.Response res, {required String action}) {
    final decoded = _decode(res, action: action);
    if (decoded is! Map) {
      throw RemoteRepositoryException('Unexpected response format for $action', statusCode: res.statusCode);
    }
    return Map<String, dynamic>.from(decoded as Map);
  }

  static List<dynamic> decodeList(http.Response res, {required String action, String? key}) {
    final decoded = _decode(res, action: action);
    if (decoded is List) return decoded;
    if (decoded is Map && key != null && decoded[key] is List) return List<dynamic>.from(decoded[key] as List);
    throw RemoteRepositoryException('Unexpected response format for $action', statusCode: res.statusCode);
  }

  static void ensureSuccess(http.Response res, {required String action}) {
    if (res.statusCode >= 200 && res.statusCode < 300) return;
    String message = 'Failed to $action';
    try {
      final decoded = jsonDecode(res.body);
      if (decoded is Map) {
        final candidate = (decoded['message'] ?? decoded['error'] ?? decoded['detail'] ?? '').toString().trim();
        if (candidate.isNotEmpty) message = candidate;
      }
    } catch (_) {
      final body = res.body.trim();
      if (body.isNotEmpty) message = body;
    }
    throw RemoteRepositoryException(message, statusCode: res.statusCode);
  }

  static dynamic _decode(http.Response res, {required String action}) {
    ensureSuccess(res, action: action);
    try {
      return jsonDecode(res.body);
    } catch (e) {
      throw RemoteRepositoryException('Invalid JSON for $action', statusCode: res.statusCode, cause: e);
    }
  }
}
