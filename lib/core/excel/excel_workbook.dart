import 'dart:convert';
import 'dart:typed_data';

import 'package:csv/csv.dart';
import 'package:excel/excel.dart' as xls;

/// A lightweight, UI-friendly workbook representation for:
/// - viewing (PlutoGrid)
/// - filtering/sorting
/// - mapping columns (Billing import)
///
/// Designed to be robust with “messy” business Excels:
/// - header row is not always the first row
/// - empty leading rows
/// - duplicated/merged column titles
/// - numeric values with commas
/// - date-ish values as strings
class ExcelWorkbook {
  final Map<String, ExcelSheet> sheets;
  ExcelWorkbook(this.sheets);

  List<String> get sheetNames {
    final names = sheets.keys.toList()..sort();
    return names;
  }
}

class ExcelSheet {
  final String name;
  final int headerRowIndex; // 0-based in raw rows
  final List<String> columns;
  final List<Map<String, dynamic>> rows;
  final Set<String> numericColumns;

  ExcelSheet({
    required this.name,
    required this.headerRowIndex,
    required this.columns,
    required this.rows,
    required this.numericColumns,
  });
}

/// Parse a workbook from raw bytes.
/// Supports: .xlsx/.xls and .csv.
ExcelWorkbook parseWorkbookFromBytes({
  required Uint8List bytes,
  required String fileName,
}) {
  final lower = fileName.toLowerCase();
  if (lower.endsWith('.csv')) {
    return _parseCsv(bytes, fileName);
  }
  return _parseExcel(bytes);
}

ExcelWorkbook _parseCsv(Uint8List bytes, String name) {
  final text = utf8.decode(bytes);
  final delim = _detectDelimiter(text);
  // Keep eol explicit and correct; do NOT rely on platform newlines.
  final rows = CsvToListConverter(fieldDelimiter: delim, eol: '\n').convert(text);
  final raw = rows.map((r) => r.map((v) => v).toList()).toList();
  final sheet = _sheetFromRawRows(name, raw);
  return ExcelWorkbook({name: sheet});
}

String _detectDelimiter(String text) {
  final sample = text.split('\n').take(6).join('\n');
  final commas = ','.allMatches(sample).length;
  final semis = ';'.allMatches(sample).length;
  final tabs = '\t'.allMatches(sample).length;
  if (tabs > semis && tabs > commas) return '\t';
  return semis > commas ? ';' : ',';
}

ExcelWorkbook _parseExcel(Uint8List bytes) {
  final excel = xls.Excel.decodeBytes(bytes);
  final sheets = <String, ExcelSheet>{};

  for (final name in excel.tables.keys) {
    final table = excel.tables[name];
    if (table == null) continue;

    final raw = <List<dynamic?>>[];
    for (final row in table.rows) {
      raw.add(row.map((c) => _cellValue(c)).toList());
    }
    sheets[name] = _sheetFromRawRows(name, raw);
  }

  return ExcelWorkbook(sheets);
}

dynamic _cellValue(xls.Data? cell) {
  if (cell == null) return null;
  final v = cell.value;
  if (v is DateTime) return (v as DateTime).toIso8601String().split('T').first;
  return v;
}

ExcelSheet _sheetFromRawRows(String name, List<List<dynamic?>> raw) {
  final headerRowIndex = _detectHeaderRowIndex(raw);
  final header = (headerRowIndex >= 0 && headerRowIndex < raw.length)
      ? raw[headerRowIndex]
      : (raw.isNotEmpty ? raw.first : const <dynamic?>[]);

  final columns = _normalizeHeaderRow(header);
  final rows = <Map<String, dynamic>>[];
  for (var i = headerRowIndex + 1; i < raw.length; i++) {
    final row = raw[i];
    // Skip fully-empty rows
    if (_isRowEmpty(row)) continue;
    final map = <String, dynamic>{};
    for (var c = 0; c < columns.length; c++) {
      final key = columns[c];
      map[key] = c < row.length ? row[c] : null;
    }
    rows.add(map);
  }

  final numericCols = _detectNumericColumns(columns, rows);
  return ExcelSheet(
    name: name,
    headerRowIndex: headerRowIndex,
    columns: columns,
    rows: rows,
    numericColumns: numericCols,
  );
}

bool _isRowEmpty(List<dynamic?> row) {
  for (final v in row) {
    if (v == null) continue;
    if (v is String && v.trim().isEmpty) continue;
    return false;
  }
  return true;
}

int _detectHeaderRowIndex(List<List<dynamic?>> raw) {
  // Heuristic: header row usually has many non-empty string-ish cells, and low numeric density.
  // Scan first N rows to find best candidate.
  if (raw.isEmpty) return 0;
  final scanN = raw.length < 40 ? raw.length : 40;

  double bestScore = -1;
  int bestIdx = 0;

  for (var i = 0; i < scanN; i++) {
    final row = raw[i];
    if (_isRowEmpty(row)) continue;

    int nonEmpty = 0;
    int stringish = 0;
    int numericish = 0;
    final seen = <String>{};

    for (final v in row) {
      if (v == null) continue;
      final s = v.toString().trim();
      if (s.isEmpty) continue;
      nonEmpty++;
      final norm = _normColName(s);
      if (norm.isNotEmpty) {
        stringish++;
        seen.add(norm);
      }
      if (_tryParseNum(s) != null) numericish++;
    }

    if (nonEmpty < 3) continue;
    final uniqueness = nonEmpty == 0 ? 0.0 : (seen.length / nonEmpty);
    final numericRatio = nonEmpty == 0 ? 1.0 : (numericish / nonEmpty);
    // Score: prefer many cells + unique text + low numeric ratio.
    final score = (nonEmpty * 1.0) + (uniqueness * 6.0) - (numericRatio * 4.0);
    if (score > bestScore) {
      bestScore = score;
      bestIdx = i;
    }
  }

  return bestIdx;
}

List<String> _normalizeHeaderRow(List<dynamic?> header) {
  final cols = <String>[];
  final used = <String, int>{};

  for (var i = 0; i < header.length; i++) {
    final raw = header[i];
    var name = raw == null ? '' : raw.toString();
    name = name.trim();
    name = name.isEmpty ? 'COL_${i + 1}' : name;
    name = name.replaceAll(RegExp(r'\s+'), ' ');

    final base = name;
    final n = (used[base] ?? 0) + 1;
    used[base] = n;
    cols.add(n == 1 ? base : '$base ($n)');
  }

  // Trim trailing empty auto-columns.
  while (cols.isNotEmpty && cols.last.startsWith('COL_')) {
    cols.removeLast();
  }
  return cols.isEmpty ? ['COL_1'] : cols;
}

Set<String> _detectNumericColumns(List<String> columns, List<Map<String, dynamic>> rows) {
  final numeric = <String>{};
  if (rows.isEmpty) return numeric;

  final sample = rows.take(200).toList();
  for (final c in columns) {
    int seen = 0;
    int ok = 0;
    for (final r in sample) {
      final v = r[c];
      if (v == null) continue;
      final s = v.toString().trim();
      if (s.isEmpty) continue;
      seen++;
      if (_tryParseNum(s) != null) ok++;
    }
    if (seen >= 5 && ok / seen >= 0.7) {
      numeric.add(c);
    }
  }
  return numeric;
}

num? _tryParseNum(String s) {
  final cleaned = s.replaceAll(',', '').replaceAll(' ', '');
  return num.tryParse(cleaned);
}

/// Suggest a mapping for Monthly Billing-like sheets.
/// Returns a map: canonicalField -> columnName.
Map<String, String> suggestMonthlyBillingMapping(List<String> columns) {
  String? pick(List<String> keys) {
    for (final c in columns) {
      final n = _normColName(c);
      for (final k in keys) {
        if (n.contains(k)) return c;
      }
    }
    return null;
  }

  final route = pick(['route', 'tuyen']);
  final plate = pick(['plate', 'bien so', 'bienso', 'so xe', 'soxe']);
  final totalFee = pick(['total fee', 'tong phi', 'tongphi', 'total']);
  final from = pick(['from', 'tu']);
  final to = pick(['to', 'den']);
  final depart = pick(['departure', 'ngay xuat phat', 'xuat phat']);
  final arrival = pick(['arrival', 'ngay den', 'den kho']);

  final out = <String, String>{};
  if (route != null) out['route'] = route;
  if (plate != null) out['plate'] = plate;
  if (totalFee != null) out['total_fee'] = totalFee;
  if (from != null) out['from'] = from;
  if (to != null) out['to'] = to;
  if (depart != null) out['departure_date'] = depart;
  if (arrival != null) out['arrival_date'] = arrival;
  return out;
}

String _normColName(String s) {
  var t = s.toLowerCase().trim();
  t = t.replaceAll(RegExp(r'[\(\)\[\]\{\}:,\.\-_/]'), ' ');
  t = t.replaceAll(RegExp(r'\s+'), ' ');

  // quick Vietnamese normalization (best-effort): strip common diacritics
  // Note: not perfect, but sufficient for matching “tuyến/biển số/tổng phí”.
  const map = {
    'áàảãạăắằẳẵặâấầẩẫậ': 'a',
    'éèẻẽẹêếềểễệ': 'e',
    'íìỉĩị': 'i',
    'óòỏõọôốồổỗộơớờởỡợ': 'o',
    'úùủũụưứừửữự': 'u',
    'ýỳỷỹỵ': 'y',
    'đ': 'd',
  };
  for (final e in map.entries) {
    for (final ch in e.key.split('')) {
      t = t.replaceAll(ch, e.value);
    }
  }
  return t;
}
