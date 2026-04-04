import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive/hive.dart';

import '../../core/cache/cache_boxes.dart';
import '../../core/cache/cache_store.dart';
import '../../core/providers.dart';

final documentsCacheProvider = Provider<JsonListCache>((ref) {
  final box = Hive.box<String>(CacheBoxes.documents);
  return JsonListCache(box);
});

final documentsListProvider = FutureProvider.family<List<Map<String, dynamic>>, String?>((ref, status) async {
  final wh = ref.watch(selectedWarehouseProvider);
  if (wh == null) return const [];

  final online = ref.watch(isOnlineProvider).value ?? true;
  final api = ref.watch(wmsApiProvider);
  final cache = ref.watch(documentsCacheProvider);

  if (!online) return cache.get('$wh|${status ?? ''}');

  final rows = await api.listDocuments(warehouseCode: wh, status: status, limit: 500);
  await cache.put('$wh|${status ?? ''}', rows);
  return rows;
});
