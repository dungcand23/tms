import 'dart:typed_data';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Typed client for Supabase Edge Functions used by the WMS app.
/// Note: Auth is handled upstream (Firebase/Supabase). This class only wraps calls.
class EdgeFunctionsApi {
  EdgeFunctionsApi(this.client);

  final SupabaseClient client;

  Future<Map<String, dynamic>> invoke(String name, {Map<String, dynamic>? body}) async {
    final res = await client.functions.invoke(name, body: body ?? {});
    final data = res.data;
    if (data is Map<String, dynamic>) return data;
    if (data is Map) return Map<String, dynamic>.from(data);
    return {'ok': true, 'data': data};
  }

  // Phase 10: Logistics reconcile suite
  Future<Map<String, dynamic>> importSaleBook4({
    required String warehouseCode,
    required String bucket,
    required String path,
    String? companyId,
    String? vendorCode,
    String? fileName,
  }) =>
      invoke('import_sale_book4', body: {
        'warehouse_code': warehouseCode,
        'company_id': companyId,
        'bucket': bucket,
        'path': path,
        'vendor_code': vendorCode,
        'file_name': fileName,
      });

  Future<Map<String, dynamic>> importBillingYch({
    required String warehouseCode,
    required String bucket,
    required String path,
    required String vendorCode,
    String? companyId,
    String? fileName,
  }) =>
      invoke('import_billing_ych', body: {
        'warehouse_code': warehouseCode,
        'company_id': companyId,
        'bucket': bucket,
        'path': path,
        'vendor_code': vendorCode,
        'file_name': fileName,
      });

  Future<Map<String, dynamic>> contractMatchPreview({
    required String warehouseCode,
    required String billingTripId,
    String? companyId,
  }) =>
      invoke('contract_match_preview', body: {
        'warehouse_code': warehouseCode,
        'company_id': companyId,
        'billing_trip_id': billingTripId,
      });

  Future<Map<String, dynamic>> applyRateToBilling({
    required String warehouseCode,
    required String billingTripId,
    required String contractVersionId,
    required String basis,
    required num unitPriceVnd,
    num? minChargeVnd,
    String? companyId,
  }) =>
      invoke('apply_rate_to_billing', body: {
        'warehouse_code': warehouseCode,
        'company_id': companyId,
        'billing_trip_id': billingTripId,
        'contract_version_id': contractVersionId,
        'basis': basis,
        'unit_price_vnd': unitPriceVnd,
        'min_charge_vnd': minChargeVnd,
      });

  Future<Map<String, dynamic>> upsertLocationAlias({
    required String warehouseCode,
    required String aliasText,
    String sourceSystem = 'manual',
    String? locationId,
    num confidence = 0,
    String status = 'pending',
    String? companyId,
  }) =>
      invoke('upsert_location_alias', body: {
        'warehouse_code': warehouseCode,
        'company_id': companyId,
        'source_system': sourceSystem,
        'alias_text': aliasText,
        'location_id': locationId,
        'confidence': confidence,
        'status': status,
      });

  Future<Map<String, dynamic>> attachPodEvent({
    required String warehouseCode,
    required String entityType,
    required String entityId,
    required String eventType,
    String? eventTimeIso,
    String? locationText,
    String? proofBucket,
    String? proofPath,
    String? companyId,
  }) =>
      invoke('attach_pod_event', body: {
        'warehouse_code': warehouseCode,
        'company_id': companyId,
        'entity_type': entityType,
        'entity_id': entityId,
        'event_type': eventType,
        'event_time': eventTimeIso,
        'location_text': locationText,
        'proof_bucket': proofBucket,
        'proof_path': proofPath,
      });

  Future<Map<String, dynamic>> globalSearch({
    required String warehouseCode,
    required String query,
    String? companyId,
    int limit = 50,
  }) =>
      invoke('search_global', body: {
        'warehouse_code': warehouseCode,
        'company_id': companyId,
        'query': query,
        'limit': limit,
      });
}
