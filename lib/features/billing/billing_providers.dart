import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import 'billing_repo.dart';
import 'billing_models.dart';

final billingRepoProvider = Provider<BillingRepo>((ref) {
  final client = ref.watch(supabaseProvider);
  return BillingRepo(client);
});

final billingImportsProvider = FutureProvider.family<List<BillingImportHeader>, String>((ref, warehouseCode) async {
  final repo = ref.watch(billingRepoProvider);
  return repo.listImports(warehouseCode: warehouseCode);
});
