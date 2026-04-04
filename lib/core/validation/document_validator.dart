import '../models/document.dart';

class DocumentValidator {
  static List<String> validateDraft(Document doc) {
    final errors = <String>[];
    if (doc.warehouseCode.trim().isEmpty) {
      errors.add('Chưa chọn warehouse.');
    }
    if (doc.docType.trim().isEmpty) {
      errors.add('Thiếu loại chứng từ.');
    }
    if (doc.docNo.trim().isEmpty) {
      errors.add('Thiếu số chứng từ.');
    }
    return errors;
  }

  static List<String> validateForSubmit(Document doc) {
    final errors = [...validateDraft(doc)];
    if (doc.lines.isEmpty) {
      errors.add('Chứng từ phải có ít nhất 1 dòng hàng.');
    }
    errors.addAll(_validateLines(doc));
    return errors;
  }

  static List<String> validateForPost(Document doc, {required bool hasAttachments}) {
    final errors = [...validateForSubmit(doc)];
    if ((doc.docType == 'ADJ' || doc.docType == 'REV') && !hasAttachments) {
      errors.add('ADJ/REV bắt buộc có ít nhất 1 attachment trước khi POST.');
    }
    return errors;
  }

  static List<String> validateForTaskCreation(Document doc) {
    final errors = <String>[];
    if (doc.lines.isEmpty) {
      errors.add('Không có dòng hàng để tạo task.');
    }
    errors.addAll(_validateLines(doc, forTaskCreation: true));
    return errors;
  }

  static List<String> _validateLines(
    Document doc, {
    bool forTaskCreation = false,
  }) {
    final errors = <String>[];

    for (var i = 0; i < doc.lines.length; i++) {
      final line = doc.lines[i];
      final lineNo = i + 1;
      final sku = line.skuId.trim();
      final fromLoc = (line.fromLocationId ?? '').trim();
      final toLoc = (line.toLocationId ?? '').trim();
      final lot = (line.lotId ?? '').trim();
      final qty = line.qtyBase;

      if (sku.isEmpty) {
        errors.add('Dòng $lineNo: thiếu SKU.');
      }
      if (qty <= 0) {
        errors.add('Dòng $lineNo: số lượng phải lớn hơn 0.');
      }
      if (doc.docType == 'OUT' && fromLoc.isEmpty) {
        errors.add('Dòng $lineNo: OUT bắt buộc có From location.');
      }
      if (doc.docType == 'IN' && toLoc.isEmpty) {
        errors.add('Dòng $lineNo: IN bắt buộc có To location.');
      }
      if (doc.docType == 'TRF') {
        if (fromLoc.isEmpty) {
          errors.add('Dòng $lineNo: TRF bắt buộc có From location.');
        }
        if (toLoc.isEmpty) {
          errors.add('Dòng $lineNo: TRF bắt buộc có To location.');
        }
        if (fromLoc.isNotEmpty && toLoc.isNotEmpty && fromLoc == toLoc) {
          errors.add('Dòng $lineNo: From/To location không được trùng nhau.');
        }
      }
      if ((doc.docType == 'ADJ' || doc.docType == 'REV') && toLoc.isEmpty) {
        errors.add('Dòng $lineNo: ${doc.docType} bắt buộc có To location.');
      }
      if (doc.docType == 'STATUS_MOVE') {
        if (fromLoc.isEmpty) {
          errors.add('Dòng $lineNo: STATUS_MOVE bắt buộc có From location.');
        }
        if ((line.toStatus ?? '').trim().isEmpty) {
          errors.add('Dòng $lineNo: STATUS_MOVE bắt buộc có To status.');
        }
      }

      if (forTaskCreation && doc.docType == 'IN' && fromLoc.isEmpty) {
        // Kept aligned with current RPC behavior: IN can use receiving staging.
      }

      if (lot == 'NOLOT') {
        // Allowed, but no-op placeholder handled server-side.
      }
    }

    return errors;
  }
}
