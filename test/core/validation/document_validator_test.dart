import 'package:flutter_test/flutter_test.dart';
import 'package:wms_pro_next/core/models/document.dart';
import 'package:wms_pro_next/core/validation/document_validator.dart';

void main() {
  Document doc({
    String type = 'OUT',
    List<DocumentLine> lines = const [],
  }) {
    return Document(
      id: 'doc-1',
      docType: type,
      docNo: 'DOC-1',
      status: 'DRAFT',
      warehouseCode: 'WH-A',
      createdAtIso: '2026-01-01T00:00:00Z',
      updatedAtIso: '2026-01-01T00:00:00Z',
      createdBy: 'u1',
      lines: lines,
    );
  }

  DocumentLine line({
    String skuId = 'SKU1',
    double qty = 1,
    String? fromLocationId,
    String? toLocationId,
    String? toStatus,
  }) {
    return DocumentLine(
      id: 'l1',
      skuId: skuId,
      uom: 'BASE',
      qtyInput: qty,
      qtyBase: qty,
      status: 'AVAILABLE',
      fromLocationId: fromLocationId,
      toLocationId: toLocationId,
      toStatus: toStatus,
    );
  }

  test('submit validation requires at least one line', () {
    final errors = DocumentValidator.validateForSubmit(doc());
    expect(errors, contains('Chứng từ phải có ít nhất 1 dòng hàng.'));
  });

  test('OUT requires from location', () {
    final errors = DocumentValidator.validateForSubmit(doc(lines: [line()]));
    expect(errors, contains('Dòng 1: OUT bắt buộc có From location.'));
  });

  test('TRF requires different from/to locations', () {
    final errors = DocumentValidator.validateForSubmit(
      doc(
        type: 'TRF',
        lines: [line(fromLocationId: 'A1', toLocationId: 'A1')],
      ),
    );
    expect(errors, contains('Dòng 1: From/To location không được trùng nhau.'));
  });

  test('STATUS_MOVE requires to status', () {
    final errors = DocumentValidator.validateForSubmit(
      doc(
        type: 'STATUS_MOVE',
        lines: [line(fromLocationId: 'A1')],
      ),
    );
    expect(errors, contains('Dòng 1: STATUS_MOVE bắt buộc có To status.'));
  });

  test('ADJ/REV posting requires attachment', () {
    final errors = DocumentValidator.validateForPost(
      doc(
        type: 'ADJ',
        lines: [line(toLocationId: 'A1')],
      ),
      hasAttachments: false,
    );
    expect(errors, contains('ADJ/REV bắt buộc có ít nhất 1 attachment trước khi POST.'));
  });
}
