import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../config.dart';
import 'wms_tables.dart';
import 'wms_profile.dart';

class WmsApi {
  final SupabaseClient client;
  WmsApi(this.client);

  Future<WmsProfile> getMyProfile() async {
    final uid = client.auth.currentUser?.id;
    if (uid == null) throw AuthException('Not signed in');
    final row = await client.from('wms_profiles').select().eq('user_id', uid).single();
    return WmsProfile.fromRow(row);
  }

  Future<String> currentRole() async {
    final res = await client.rpc('current_role');
    return (res as String?) ?? 'viewer';
  }

  Future<List<String>> allowedWarehouses() async {
    final res = await client.rpc('allowed_warehouses');
    if (res is List) {
      return res.map((e) => e['warehouse_code'] as String).toList();
    }
    return const [];
  }

  Future<List<Map<String, dynamic>>> listDocuments({required String warehouseCode, String? status, int limit = 200}) async {
    var q = client
        .from(WmsTables.documents)
        .select('id, warehouse_code, doc_no, doc_type, status, updated_at_iso, payload')
        .eq('warehouse_code', warehouseCode);
    if (status != null && status.isNotEmpty) q = q.eq('status', status);
    final res = await q.order('created_at', ascending: false).limit(limit);
    return (res as List).cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>> getDocument(String id) async {
    final res = await client
        .from(WmsTables.documents)
        .select('id, warehouse_code, doc_no, doc_type, status, updated_at_iso, payload')
        .eq('id', id)
        .single();
    return res;
  }

  Future<void> upsertDocument(Map<String, dynamic> row) async {
    await client.from(WmsTables.documents).upsert(row);
  }

  /// Legacy direct status update.
  ///
  /// Phase 10 hardening will block direct status changes via trigger (RPC-only).
  Future<void> updateDocumentStatus({required String docId, required String status, required String updatedAtIso}) async {
    await client.from(WmsTables.documents).update({'status': status, 'updated_at_iso': updatedAtIso}).eq('id', docId);
  }

  Future<void> postDocument(String docId) async {
    // Provided by phase10_wms_posting_rpc.sql (fixed in sql_patch_phase10_final.sql)
    await client.rpc('wms_post_document', params: {'_doc_id': docId});
  }

  // ---- Workflow RPC (Phase 10 hardening)

  Future<void> submitDocument(String docId) async {
    await client.rpc('wms_submit_document', params: {'_doc_id': docId});
  }

  Future<void> approveDocument(String docId) async {
    await client.rpc('wms_approve_document', params: {'_doc_id': docId});
  }

  Future<void> rejectDocument(String docId, {String? reason}) async {
    await client.rpc('wms_reject_document', params: {'_doc_id': docId, '_reason': reason});
  }

  // ---- Attachments

  Future<List<Map<String, dynamic>>> listAttachmentsForEntity({
    required String warehouseCode,
    required String entityType,
    required String entityId,
    int limit = 200,
  }) async {
    final res = await client
        .from(WmsTables.attachments)
        .select('id, warehouse_code, entity_type, entity_id, file_path, mime, note, created_at')
        .eq('warehouse_code', warehouseCode)
        .eq('entity_type', entityType)
        .eq('entity_id', entityId)
        .order('created_at', ascending: false)
        .limit(limit);
    return (res as List).cast<Map<String, dynamic>>();
  }

  Future<String> createAttachmentSignedUrl(String filePath, {int expiresInSeconds = 3600}) async {
    return await client.storage.from(AppConfig.attachmentsBucket).createSignedUrl(filePath, expiresInSeconds);
  }

  Future<void> upsertSku({required String id, required String warehouseCode, required Map<String, dynamic> payload}) async {
    await client.from(WmsTables.skus).upsert({'id': id, 'warehouse_code': warehouseCode, 'payload': payload});
  }

  Future<void> upsertLocation({
    required String id,
    required String warehouseCode,
    required String code,
    required Map<String, dynamic> payload,
  }) async {
    await client.from(WmsTables.locations).upsert({'id': id, 'warehouse_code': warehouseCode, 'code': code, 'payload': payload});
  }

  Future<List<Map<String, dynamic>>> listBalances({required String warehouseCode, int limit = 500}) async {
    final res = await client
        .from(WmsTables.balances)
        .select('key, warehouse_code, location_id, sku_id, lot_id, status, qty_base, updated_at_iso, payload')
        .eq('warehouse_code', warehouseCode)
        .order('sku_id', ascending: true)
        .limit(limit);
    return (res as List).cast<Map<String, dynamic>>();
  }

  Future<List<Map<String, dynamic>>> listLedger({required String warehouseCode, int limit = 500}) async {
    final res = await client
        .from(WmsTables.ledger)
        .select('id, ts_iso, doc_no, doc_type, line_id, location_id, sku_id, lot_id, status, delta_base, payload')
        .eq('warehouse_code', warehouseCode)
        .order('created_at', ascending: false)
        .limit(limit);
    return (res as List).cast<Map<String, dynamic>>();
  }

  Future<List<Map<String, dynamic>>> listSkus({required String warehouseCode, int limit = 500}) async {
    final res = await client
        .from(WmsTables.skus)
        .select('id, warehouse_code, payload')
        .eq('warehouse_code', warehouseCode)
        .order('id', ascending: true)
        .limit(limit);
    return (res as List).cast<Map<String, dynamic>>();
  }

  Future<List<Map<String, dynamic>>> listLocations({required String warehouseCode, int limit = 500}) async {
    final res = await client
        .from(WmsTables.locations)
        .select('id, warehouse_code, code, payload')
        .eq('warehouse_code', warehouseCode)
        .order('code', ascending: true)
        .limit(limit);
    return (res as List).cast<Map<String, dynamic>>();
  }

  Future<String> uploadAttachment({
    required String warehouseCode,
    required String entityType,
    required String entityId,
    required String fileName,
    required Uint8List bytes,
    String? mime,
    String? note,
  }) async {
    final id = const Uuid().v4();
    final ts = DateTime.now().toIso8601String().replaceAll(':', '').replaceAll('.', '');
    final path = '$warehouseCode/$entityType/$entityId/$ts-$fileName';

    await client.storage.from(AppConfig.attachmentsBucket).uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(
            contentType: mime,
            upsert: false,
          ),
        );

    await client.from(WmsTables.attachments).insert({
      'id': id,
      'warehouse_code': warehouseCode,
      'entity_type': entityType,
      'entity_id': entityId,
      'file_path': path,
      'mime': mime,
      'note': note,
      'payload': {},
    });

    return id;
  }

  Future<List<Map<String, dynamic>>> listAudit({required String warehouseCode, int limit = 300}) async {
    final res = await client
        .from(WmsTables.audit)
        .select('id, ts_iso, actor, entity_type, entity_id, action, note, before, after')
        .eq('warehouse_code', warehouseCode)
        .order('created_at', ascending: false)
        .limit(limit);
    return (res as List).cast<Map<String, dynamic>>();
  }

  Future<List<Map<String, dynamic>>> listTasks({required String warehouseCode, int limit = 300}) async {
    // Merge pick + putaway into one list for UI.
    final pick = await client
        .from(WmsTables.pickTasks)
        .select('id, status, location_id, sku_id, lot_id, qty_base, payload')
        .eq('warehouse_code', warehouseCode)
        .order('created_at', ascending: false)
        .limit(limit);
    final putaway = await client
        .from(WmsTables.putawayTasks)
        .select('id, status, from_location_id, to_location_id, sku_id, lot_id, qty_base, payload')
        .eq('warehouse_code', warehouseCode)
        .order('created_at', ascending: false)
        .limit(limit);
    return [
      for (final r in (pick as List).cast<Map<String, dynamic>>()) {...r, '_kind': 'PICK'},
      for (final r in (putaway as List).cast<Map<String, dynamic>>()) {...r, '_kind': 'PUTAWAY'},
    ];
  }

  
  // ---- Task creation helpers (from Document lines)

  Future<void> createPickTasks(List<Map<String, dynamic>> rows) async {
    if (rows.isEmpty) return;
    await client.from(WmsTables.pickTasks).insert(rows);
  }

  Future<void> createPutawayTasks(List<Map<String, dynamic>> rows) async {
    if (rows.isEmpty) return;
    await client.from(WmsTables.putawayTasks).insert(rows);
  }

  /// Phase 13: Server-side, idempotent task creation from document payload.
  /// Prevents duplicate tasks when users click multiple times.
  Future<Map<String, dynamic>> createTasksFromDocument(String docId) async {
    final res = await client.rpc('wms_create_tasks_from_document', params: {'_doc_id': docId});
    if (res is Map) return res.cast<String, dynamic>();
    return {'result': res};
  }

// ---- Task RPC (Phase 10 scan-first)

  Future<void> claimPickTask(String taskId) async {
    await client.rpc('wms_claim_pick_task', params: {'_task_id': taskId});
  }

  Future<void> completePickTask({
    required String taskId,
    required String scannedLocation,
    required String scannedSku,
    num? pickedQtyBase,
  }) async {
    await client.rpc('wms_complete_pick_task', params: {
      '_task_id': taskId,
      '_scanned_location': scannedLocation,
      '_scanned_sku': scannedSku,
      '_picked_qty_base': pickedQtyBase,
    });
  }

  Future<void> skipPickTask(String taskId, {String? note}) async {
    await client.rpc('wms_skip_pick_task', params: {'_task_id': taskId, '_note': note});
  }

  Future<void> claimPutawayTask(String taskId) async {
    await client.rpc('wms_claim_putaway_task', params: {'_task_id': taskId});
  }

  Future<void> completePutawayTask({
    required String taskId,
    required String scannedToLocation,
    required String scannedSku,
    num? qtyBase,
  }) async {
    await client.rpc('wms_complete_putaway_task', params: {
      '_task_id': taskId,
      '_scanned_to_location': scannedToLocation,
      '_scanned_sku': scannedSku,
      '_qty_base': qtyBase,
    });
  }


  // =============================================================================
  // Phase 14: AI Invoices (Gemini)
  // =============================================================================

  Future<List<Map<String, dynamic>>> listInvoices({required String warehouseCode, int limit = 200}) async {
    final res = await client
        .from(WmsTables.invoices)
        .select('id, warehouse_code, status, invoice_no, invoice_date, seller_name, total, created_at')
        .eq('warehouse_code', warehouseCode)
        .order('created_at', ascending: false)
        .limit(limit);
    return (res as List).cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>> getInvoice(String invoiceId) async {
    final res = await client
        .from(WmsTables.invoices)
        .select('id, warehouse_code, status, invoice_no, invoice_date, seller_name, seller_tax_id, buyer_name, buyer_tax_id, currency, subtotal, tax_total, total, attachment_id, payload, notes, created_at')
        .eq('id', invoiceId)
        .single();
    return res;
  }

  Future<List<Map<String, dynamic>>> listInvoiceItems({required String invoiceId, int limit = 500}) async {
    final res = await client
        .from(WmsTables.invoiceItems)
        .select('id, invoice_id, line_no, description, qty, uom, unit_price, amount, sku_id, payload')
        .eq('invoice_id', invoiceId)
        .order('line_no', ascending: true)
        .limit(limit);
    return (res as List).cast<Map<String, dynamic>>();
  }

  Future<void> updateInvoiceItemSku({required String itemId, String? skuId}) async {
    await client.from(WmsTables.invoiceItems).update({'sku_id': skuId}).eq('id', itemId);
  }

  Future<void> aiExtractInvoiceGemini({
    required String warehouseCode,
    required String invoiceId,
    required String attachmentId,
  }) async {
    final resp = await client.functions.invoke(
      'ai_extract_invoice_gemini',
      body: {
        'warehouse_code': warehouseCode,
        'invoice_id': invoiceId,
        'attachment_id': attachmentId,
      },
    );
    if (resp.status != 200) {
      throw Exception('AI extract failed: status=${resp.status}, data=${resp.data}');
    }
    if (resp.data is Map && (resp.data['ok'] == false)) {
      throw Exception('AI extract failed: ${resp.data}');
    }
  }

  Future<String> createOutFromInvoice(String invoiceId) async {
    final res = await client.rpc('wms_create_out_from_invoice', params: {'_invoice_id': invoiceId});
    return (res as String?) ?? '';
  }

}
