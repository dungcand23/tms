import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers.dart';

final sidebarCollapsedProvider = StateProvider<bool>((ref) => false);

class PendingCounts {
  final int pendingApprove;
  final int pendingPost;
  const PendingCounts({required this.pendingApprove, required this.pendingPost});
}

final pendingCountsProvider = FutureProvider<PendingCounts>((ref) async {
  final api = ref.watch(wmsApiProvider);
  final wh = ref.watch(selectedWarehouseProvider);
  if (wh == null) return const PendingCounts(pendingApprove: 0, pendingPost: 0);

  // Use small queries by status.
  final submitted = await api.listDocuments(warehouseCode: wh, status: 'SUBMITTED', limit: 500);
  final approved = await api.listDocuments(warehouseCode: wh, status: 'APPROVED', limit: 500);
  return PendingCounts(pendingApprove: submitted.length, pendingPost: approved.length);
});
