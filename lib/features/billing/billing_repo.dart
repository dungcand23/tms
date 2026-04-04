import 'dart:math';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../core/excel/excel_workbook.dart';
import 'billing_models.dart';

/// BillingRepo talks to Supabase tables introduced in sql_patch_phase11_billing.sql
///
/// Tables:
/// - wms_billing_imports
/// - wms_billing_lines
/// Views:
/// - wms_billing_summary_by_route
/// - wms_billing_summary_by_plate
class BillingRepo {
  final SupabaseClient client;
  BillingRepo(this.client);

  Future<List<BillingImportHeader>> listImports({
    required String warehouseCode,
    int limit = 100,
  }) async {
    final res = await client
        .from('wms_billing_imports')
        .select('id, warehouse_code, month_iso, source_file_name, sheet_name, rows_count, total_fee_sum, created_at')
        .eq('warehouse_code', warehouseCode)
        .order('created_at', ascending: false)
        .limit(limit);

    return (res as List)
        .cast<Map<String, dynamic>>()
        .map(BillingImportHeader.fromRow)
        .toList();
  }

  Future<BillingImportMeta> getImportMeta(String importId) async {
    final row = await client
        .from('wms_billing_imports')
        .select('meta')
        .eq('id', importId)
        .single();
    return BillingImportMeta.fromRowMeta(row['meta']);
  }

  /// Create an import + insert lines.
  ///
  /// - Uses chunked inserts to stay under PostgREST payload limits.
  /// - Stores `raw` to keep all extra columns.
  /// - Uses mapping for route/plate/total_fee + optional dates/from/to.
  Future<String> createImport({
    required String warehouseCode,
    required String monthIso,
    required String sourceFileName,
    required ExcelSheet sheet,
    required BillingImportMeta meta,
  }) async {
    final id = const Uuid().v4();

    final mapping = meta.mapping;
    final totalFeeCol = mapping.totalFee;
    if (totalFeeCol == null || totalFeeCol.isEmpty) {
      throw ArgumentError('Mapping thiếu cột Total fee');
    }

    // Prepare rows
    final rows = <Map<String, dynamic>>[];
    num totalSum = 0;
    int lineNo = 0;

    for (final r in sheet.rows) {
      lineNo++;
      final fee = _toNum(r[totalFeeCol]) ?? 0;
      totalSum += fee;

      rows.add({
        'id': const Uuid().v4(),
        'warehouse_code': warehouseCode,
        'import_id': id,
        'line_no': lineNo,
        'route': mapping.route == null ? null : _toStr(r[mapping.route!]),
        'plate': mapping.plate == null ? null : _toStr(r[mapping.plate!]),
        'from_loc': mapping.from == null ? null : _toStr(r[mapping.from!]),
        'to_loc': mapping.to == null ? null : _toStr(r[mapping.to!]),
        'departure_date': mapping.departureDate == null ? null : _toDateIso(r[mapping.departureDate!]),
        'arrival_date': mapping.arrivalDate == null ? null : _toDateIso(r[mapping.arrivalDate!]),
        'total_fee': fee,
        'raw': r,
      });
    }

    // Create import header first
    await client.from('wms_billing_imports').insert({
      'id': id,
      'warehouse_code': warehouseCode,
      'month_iso': monthIso,
      'source_file_name': sourceFileName,
      'sheet_name': sheet.name,
      'header_row_index': meta.headerRowIndex,
      'rows_count': rows.length,
      'total_fee_sum': totalSum,
      'meta': meta.toJson(),
    });

    // Insert lines in chunks.
    const chunkSize = 400;
    for (var i = 0; i < rows.length; i += chunkSize) {
      final chunk = rows.sublist(i, min(i + chunkSize, rows.length));
      await client.from('wms_billing_lines').insert(chunk);
    }

    return id;
  }

  Future<List<Map<String, dynamic>>> summaryByRoute(String importId, {int limit = 500}) async {
    final res = await client.rpc('wms_billing_summary_by_route', params: {
      '_import_id': importId,
      '_limit': limit,
    });
    return (res as List).cast<Map<String, dynamic>>();
  }

  Future<List<Map<String, dynamic>>> summaryByPlate(String importId, {int limit = 500}) async {
    final res = await client.rpc('wms_billing_summary_by_plate', params: {
      '_import_id': importId,
      '_limit': limit,
    });
    return (res as List).cast<Map<String, dynamic>>();
  }

  Future<void> deleteImport(String importId) async {
    // ON DELETE CASCADE should remove lines.
    await client.from('wms_billing_imports').delete().eq('id', importId);
  }

  String _toStr(dynamic v) {
    if (v == null) return '';
    return v.toString().trim();
  }

  num? _toNum(dynamic v) {
    if (v == null) return null;
    if (v is num) return v;
    final s = v.toString().replaceAll(',', '').trim();
    if (s.isEmpty) return null;
    return num.tryParse(s);
  }

  String? _toDateIso(dynamic v) {
    if (v == null) return null;
    if (v is DateTime) return v.toIso8601String().split('T').first;

    final s = v.toString().trim();
    if (s.isEmpty) return null;

    // Accept already ISO date
    final iso = DateTime.tryParse(s);
    if (iso != null) return iso.toIso8601String().split('T').first;

    // Common formats: dd/MM/yyyy, dd-MM-yyyy
    final m = RegExp(r'^(\d{1,2})[\/-](\d{1,2})[\/-](\d{4})$').firstMatch(s);
    if (m != null) {
      final d = int.parse(m.group(1)!);
      final mo = int.parse(m.group(2)!);
      final y = int.parse(m.group(3)!);
      final dt = DateTime(y, mo, d);
      return dt.toIso8601String().split('T').first;
    }
    return null;
  }
}
