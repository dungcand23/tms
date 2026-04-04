enum ScanKind {
  location,
  sku,
  lot,
  qty,
  doc,
  unknown,
}

class ScanToken {
  final ScanKind kind;
  final String value;
  const ScanToken(this.kind, this.value);
}

/// Parse a single scan string from a barcode/QR scanner.
///
/// Supported prefixes (case-insensitive):
/// - LOC: / L:
/// - SKU: / S:
/// - LOT:
/// - QTY: / Q:
/// - DOC:
///
/// If no prefix is found, returns [ScanKind.unknown] with raw value.
ScanToken parseScanToken(String raw) {
  final s = raw.trim();
  if (s.isEmpty) return const ScanToken(ScanKind.unknown, '');

  final idx = s.indexOf(':');
  if (idx > 0) {
    final prefix = s.substring(0, idx).trim().toUpperCase();
    final val = s.substring(idx + 1).trim();
    switch (prefix) {
      case 'LOC':
      case 'L':
        return ScanToken(ScanKind.location, val);
      case 'SKU':
      case 'S':
        return ScanToken(ScanKind.sku, val);
      case 'LOT':
        return ScanToken(ScanKind.lot, val);
      case 'QTY':
      case 'Q':
        return ScanToken(ScanKind.qty, val);
      case 'DOC':
        return ScanToken(ScanKind.doc, val);
      default:
        return ScanToken(ScanKind.unknown, s);
    }
  }

  // No prefix
  return ScanToken(ScanKind.unknown, s);
}
