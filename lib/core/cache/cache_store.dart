import 'dart:convert';

import 'package:hive/hive.dart';

/// Simple JSON cache:
/// - key: warehouse_code
/// - value: json-encoded List<Map<String,dynamic>>
class JsonListCache {
  final Box<String> box;
  JsonListCache(this.box);

  Future<void> put(String key, List<Map<String, dynamic>> rows) async {
    await box.put(key, jsonEncode(rows));
  }

  List<Map<String, dynamic>> get(String key) {
    final raw = box.get(key);
    if (raw == null) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded.cast<Map<String, dynamic>>();
      }
      return const [];
    } catch (_) {
      return const [];
    }
  }

  Future<void> clear() async => box.clear();
}
