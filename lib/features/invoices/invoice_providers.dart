import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';

final invoicesProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  final wh = ref.watch(selectedWarehouseProvider);
  if (wh == null) return const [];
  final api = ref.watch(wmsApiProvider);
  return api.listInvoices(warehouseCode: wh, limit: 300);
});

final invoiceHeaderProvider = FutureProvider.family<Map<String, dynamic>, String>((ref, invoiceId) async {
  final api = ref.watch(wmsApiProvider);
  return api.getInvoice(invoiceId);
});

final invoiceItemsProvider = FutureProvider.family<List<Map<String, dynamic>>, String>((ref, invoiceId) async {
  final api = ref.watch(wmsApiProvider);
  return api.listInvoiceItems(invoiceId: invoiceId, limit: 1000);
});
