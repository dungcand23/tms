import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive/hive.dart';

import '../../core/cache/cache_boxes.dart';
import '../../core/cache/cache_store.dart';
import '../../core/providers.dart';

final ledgerCacheProvider = Provider<JsonListCache>((ref) {
  final box = Hive.box<String>(CacheBoxes.ledger);
  return JsonListCache(box);
});

final ledgerProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  final wh = ref.watch(selectedWarehouseProvider);
  if (wh == null) return const [];

  final online = ref.watch(isOnlineProvider).value ?? true;
  final api = ref.watch(wmsApiProvider);
  final cache = ref.watch(ledgerCacheProvider);

  if (!online) return cache.get(wh);

  final rows = await api.listLedger(warehouseCode: wh, limit: 800);
  await cache.put(wh, rows);
  return rows;
});
