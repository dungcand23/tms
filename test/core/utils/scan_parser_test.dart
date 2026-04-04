import 'package:flutter_test/flutter_test.dart';
import 'package:wms_pro_next/core/utils/scan_parser.dart';

void main() {
  group('parseScanToken', () {
    test('parses known prefixes', () {
      expect(parseScanToken('LOC:A-01').kind, ScanKind.location);
      expect(parseScanToken('SKU:ABC').kind, ScanKind.sku);
      expect(parseScanToken('LOT:LOT01').kind, ScanKind.lot);
      expect(parseScanToken('Q:5').kind, ScanKind.qty);
      expect(parseScanToken('DOC:OUT-001').kind, ScanKind.doc);
    });

    test('is case-insensitive and trims spaces', () {
      final token = parseScanToken('  s:  sku-001  ');
      expect(token.kind, ScanKind.sku);
      expect(token.value, 'sku-001');
    });

    test('returns unknown for raw strings', () {
      final token = parseScanToken('warehouse-random');
      expect(token.kind, ScanKind.unknown);
      expect(token.value, 'warehouse-random');
    });
  });
}
