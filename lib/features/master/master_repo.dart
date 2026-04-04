import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive/hive.dart';

import '../../core/cache/cache_boxes.dart';
import '../../core/cache/cache_store.dart';
import '../../core/providers.dart';

final skusCacheProvider = Provider<JsonListCache>((ref) {
  final box = Hive.box<String>(CacheBoxes.skus);
  return JsonListCache(box);
});

final locationsCacheProvider = Provider<JsonListCache>((ref) {
  final box = Hive.box<String>(CacheBoxes.locations);
  return JsonListCache(box);
});

final skusProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  final wh = ref.watch(selectedWarehouseProvider);
  if (wh == null) return const [];

  final online = ref.watch(isOnlineProvider).value ?? true;
  final api = ref.watch(wmsApiProvider);
  final cache = ref.watch(skusCacheProvider);

  if (!online) return cache.get(wh);

  final rows = await api.listSkus(warehouseCode: wh, limit: 1000);
  await cache.put(wh, rows);
  return rows;
});

final locationsProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  final wh = ref.watch(selectedWarehouseProvider);
  if (wh == null) return const [];

  final online = ref.watch(isOnlineProvider).value ?? true;
  final api = ref.watch(wmsApiProvider);
  final cache = ref.watch(locationsCacheProvider);

  if (!online) return cache.get(wh);

  final rows = await api.listLocations(warehouseCode: wh, limit: 1000);
  await cache.put(wh, rows);
  return rows;
});
