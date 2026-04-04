import 'package:flutter_test/flutter_test.dart';
import 'package:wms_pro_next/core/models/document.dart';

void main() {
  test('DocumentLine copyWith updates selected fields', () {
    final line = DocumentLine(
      id: 'l1',
      skuId: 'SKU1',
      uom: 'BASE',
      qtyInput: 1,
      qtyBase: 1,
      status: 'AVAILABLE',
      fromLocationId: 'A1',
    );

    final updated = line.copyWith(
      skuId: 'SKU2',
      qtyBase: 5,
      qtyInput: 5,
      toLocationId: 'B1',
    );

    expect(updated.id, 'l1');
    expect(updated.skuId, 'SKU2');
    expect(updated.qtyBase, 5);
    expect(updated.toLocationId, 'B1');
    expect(updated.fromLocationId, 'A1');
  });
}
