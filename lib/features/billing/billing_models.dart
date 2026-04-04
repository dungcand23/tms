import 'dart:convert';

/// Canonical mapping fields for Monthly Billing.
/// We store raw row data in DB anyway, but mapping helps create
/// useful reports fast (route/plate/total fee, dates, from/to).
class BillingColumnMapping {
  final String? route;
  final String? plate;
  final String? totalFee;
  final String? from;
  final String? to;
  final String? departureDate;
  final String? arrivalDate;

  const BillingColumnMapping({
    this.route,
    this.plate,
    this.totalFee,
    this.from,
    this.to,
    this.departureDate,
    this.arrivalDate,
  });

  bool get isUsable => (route != null || plate != null) && totalFee != null;

  Map<String, dynamic> toJson() => {
        'route': route,
        'plate': plate,
        'totalFee': totalFee,
        'from': from,
        'to': to,
        'departureDate': departureDate,
        'arrivalDate': arrivalDate,
      };

  factory BillingColumnMapping.fromJson(Map<String, dynamic> json) => BillingColumnMapping(
        route: json['route'] as String?,
        plate: json['plate'] as String?,
        totalFee: json['totalFee'] as String?,
        from: json['from'] as String?,
        to: json['to'] as String?,
        departureDate: json['departureDate'] as String?,
        arrivalDate: json['arrivalDate'] as String?,
      );
}

class BillingImportHeader {
  final String id;
  final String warehouseCode;
  final String monthIso; // YYYY-MM-01
  final String sourceFileName;
  final String sheetName;
  final int rowsCount;
  final num totalFeeSum;
  final DateTime createdAt;

  BillingImportHeader({
    required this.id,
    required this.warehouseCode,
    required this.monthIso,
    required this.sourceFileName,
    required this.sheetName,
    required this.rowsCount,
    required this.totalFeeSum,
    required this.createdAt,
  });

  factory BillingImportHeader.fromRow(Map<String, dynamic> row) {
    return BillingImportHeader(
      id: row['id'] as String,
      warehouseCode: row['warehouse_code'] as String,
      monthIso: row['month_iso'] as String,
      sourceFileName: row['source_file_name'] as String,
      sheetName: row['sheet_name'] as String,
      rowsCount: (row['rows_count'] as num?)?.toInt() ?? 0,
      totalFeeSum: (row['total_fee_sum'] as num?) ?? 0,
      createdAt: DateTime.tryParse(row['created_at']?.toString() ?? '') ?? DateTime.now(),
    );
  }
}

class BillingImportMeta {
  final int headerRowIndex;
  final BillingColumnMapping mapping;
  final List<String> columns;

  BillingImportMeta({
    required this.headerRowIndex,
    required this.mapping,
    required this.columns,
  });

  Map<String, dynamic> toJson() => {
        'headerRowIndex': headerRowIndex,
        'mapping': mapping.toJson(),
        'columns': columns,
      };

  String toJsonString() => jsonEncode(toJson());

  factory BillingImportMeta.fromRowMeta(dynamic meta) {
    if (meta is Map<String, dynamic>) {
      return BillingImportMeta(
        headerRowIndex: (meta['headerRowIndex'] as num?)?.toInt() ?? 0,
        mapping: BillingColumnMapping.fromJson((meta['mapping'] as Map?)?.cast<String, dynamic>() ?? const {}),
        columns: (meta['columns'] as List?)?.map((e) => e.toString()).toList() ?? const [],
      );
    }
    if (meta is String && meta.trim().isNotEmpty) {
      final obj = jsonDecode(meta) as Map<String, dynamic>;
      return BillingImportMeta.fromRowMeta(obj);
    }
    return BillingImportMeta(headerRowIndex: 0, mapping: const BillingColumnMapping(), columns: const []);
  }
}
