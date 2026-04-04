import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive/hive.dart';

import '../../core/cache/cache_boxes.dart';
import '../../core/cache/cache_store.dart';
import '../../core/providers.dart';

final auditCacheProvider = Provider<JsonListCache>((ref) {
  final box = Hive.box<String>(CacheBoxes.audit);
  return JsonListCache(box);
});

final auditProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  final wh = ref.watch(selectedWarehouseProvider);
  if (wh == null) return const [];

  final online = ref.watch(isOnlineProvider).value ?? true;
  final api = ref.watch(wmsApiProvider);
  final cache = ref.watch(auditCacheProvider);

  if (!online) return cache.get(wh);

  final rows = await api.listAudit(warehouseCode: wh, limit: 600);
  await cache.put(wh, rows);
  return rows;
});
