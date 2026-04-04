import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive/hive.dart';

import '../../core/cache/cache_boxes.dart';
import '../../core/cache/cache_store.dart';
import '../../core/providers.dart';

final tasksCacheProvider = Provider<JsonListCache>((ref) {
  final box = Hive.box<String>(CacheBoxes.tasks);
  return JsonListCache(box);
});

final tasksProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  final wh = ref.watch(selectedWarehouseProvider);
  if (wh == null) return const [];

  final online = ref.watch(isOnlineProvider).value ?? true;
  final api = ref.watch(wmsApiProvider);
  final cache = ref.watch(tasksCacheProvider);

  if (!online) return cache.get(wh);

  final rows = await api.listTasks(warehouseCode: wh, limit: 500);
  await cache.put(wh, rows);
  return rows;
});
