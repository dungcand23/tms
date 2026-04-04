import 'package:flutter/material.dart';

import '../../core/supabase/wms_api.dart';
import '../../core/utils/scan_parser.dart';
import '../../ui/widgets/scan_input.dart';

class TaskWalkSheet extends StatefulWidget {
  final Map<String, dynamic> task;
  final String kind; // 'PICK' | 'PUTAWAY'
  final String role;
  final WmsApi api;
  final VoidCallback onChanged;

  const TaskWalkSheet({
    super.key,
    required this.task,
    required this.kind,
    required this.role,
    required this.api,
    required this.onChanged,
  });

  @override
  State<TaskWalkSheet> createState() => _TaskWalkSheetState();
}

class _TaskWalkSheetState extends State<TaskWalkSheet> {
  bool _busy = false;
  String? _error;

  String? _scanLoc;
  String? _scanSku;
  String? _scanQty;

  String get _status => (widget.task['status'] ?? '').toString();

  bool get _canWork {
    // You can tighten rules later. For now: staff/supervisor/admin can do tasks.
    return widget.role == 'admin' || widget.role == 'supervisor' || widget.role == 'staff';
  }

  void _onScan(String raw) {
    setState(() => _error = null);
    final tok = parseScanToken(raw);

    // Step order depends on kind
    if (widget.kind == 'PICK') {
      final expectedLoc = (widget.task['location_id'] ?? '').toString();
      final expectedSku = (widget.task['sku_id'] ?? '').toString();
      if (_scanLoc == null) {
        final val = tok.kind == ScanKind.location ? tok.value : tok.value;
        if (val != expectedLoc) {
          setState(() => _error = 'Sai LOC. Expected: $expectedLoc, got: $val');
          return;
        }
        setState(() => _scanLoc = val);
        return;
      }
      if (_scanSku == null) {
        final val = tok.kind == ScanKind.sku ? tok.value : tok.value;
        if (val != expectedSku) {
          setState(() => _error = 'Sai SKU. Expected: $expectedSku, got: $val');
          return;
        }
        setState(() => _scanSku = val);
        return;
      }
      // qty optional
      if (_scanQty == null) {
        final val = tok.kind == ScanKind.qty ? tok.value : tok.value;
        setState(() => _scanQty = val);
        return;
      }
    } else {
      // PUTAWAY
      final expectedTo = (widget.task['to_location_id'] ?? '').toString();
      final expectedSku = (widget.task['sku_id'] ?? '').toString();
      if (_scanLoc == null) {
        final val = tok.kind == ScanKind.location ? tok.value : tok.value;
        if (expectedTo.isNotEmpty && val != expectedTo) {
          setState(() => _error = 'Sai TO LOC. Expected: $expectedTo, got: $val');
          return;
        }
        setState(() => _scanLoc = val);
        return;
      }
      if (_scanSku == null) {
        final val = tok.kind == ScanKind.sku ? tok.value : tok.value;
        if (val != expectedSku) {
          setState(() => _error = 'Sai SKU. Expected: $expectedSku, got: $val');
          return;
        }
        setState(() => _scanSku = val);
        return;
      }
      if (_scanQty == null) {
        final val = tok.kind == ScanKind.qty ? tok.value : tok.value;
        setState(() => _scanQty = val);
        return;
      }
    }
  }

  Future<void> _claim() async {
    if (!_canWork) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (widget.kind == 'PICK') {
        await widget.api.claimPickTask(widget.task['id'].toString());
      } else {
        await widget.api.claimPutawayTask(widget.task['id'].toString());
      }
      widget.onChanged();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Claimed')));
      Navigator.of(context).pop();
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      setState(() => _busy = false);
    }
  }

  Future<void> _complete() async {
    if (!_canWork) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final id = widget.task['id'].toString();
      if (widget.kind == 'PICK') {
        final loc = _scanLoc ?? '';
        final sku = _scanSku ?? '';
        final qtyStr = _scanQty;
        final qty = qtyStr == null || qtyStr.trim().isEmpty ? null : num.tryParse(qtyStr.trim());
        await widget.api.completePickTask(
          taskId: id,
          scannedLocation: loc,
          scannedSku: sku,
          pickedQtyBase: qty,
        );
      } else {
        final toLoc = _scanLoc ?? '';
        final sku = _scanSku ?? '';
        final qtyStr = _scanQty;
        final qty = qtyStr == null || qtyStr.trim().isEmpty ? null : num.tryParse(qtyStr.trim());
        await widget.api.completePutawayTask(
          taskId: id,
          scannedToLocation: toLoc,
          scannedSku: sku,
          qtyBase: qty,
        );
      }
      widget.onChanged();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Completed')));
      Navigator.of(context).pop();
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      setState(() => _busy = false);
    }
  }

  Future<void> _skip() async {
    if (!_canWork) return;
    if (widget.kind != 'PICK') return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.api.skipPickTask(widget.task['id'].toString(), note: 'SKIPPED from app');
      widget.onChanged();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Skipped')));
      Navigator.of(context).pop();
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.kind == 'PICK' ? 'Pick Walk' : 'Putaway Walk';

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                const Spacer(),
                _pill(_status),
              ],
            ),
            const SizedBox(height: 10),
            _expectedCard(),
            const SizedBox(height: 10),
            ScanInput(
              label: 'Scan input',
              hint: widget.kind == 'PICK' ? 'LOC:... / SKU:... / QTY:...' : 'LOC:... / SKU:... / QTY:...',
              enabled: !_busy && _canWork,
              onScan: _onScan,
            ),
            const SizedBox(height: 10),
            _progressRow(),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: const TextStyle(color: Colors.red)),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                OutlinedButton.icon(
                  onPressed: _busy ? null : _claim,
                  icon: const Icon(Icons.lock_open),
                  label: const Text('Claim'),
                ),
                const SizedBox(width: 8),
                if (widget.kind == 'PICK')
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _skip,
                    icon: const Icon(Icons.skip_next),
                    label: const Text('Skip'),
                  ),
                const Spacer(),
                FilledButton.icon(
                  onPressed: _busy ? null : _complete,
                  icon: const Icon(Icons.check),
                  label: const Text('Complete'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _expectedCard() {
    if (widget.kind == 'PICK') {
      final loc = (widget.task['location_id'] ?? '').toString();
      final sku = (widget.task['sku_id'] ?? '').toString();
      final lot = (widget.task['lot_id'] ?? '').toString();
      final qty = (widget.task['qty_base'] ?? '').toString();
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Expected', style: TextStyle(fontWeight: FontWeight.w900)),
              const SizedBox(height: 6),
              Text('LOC: $loc'),
              Text('SKU: $sku'),
              Text('LOT: $lot'),
              Text('QTY: $qty'),
            ],
          ),
        ),
      );
    }

    final fromLoc = (widget.task['from_location_id'] ?? '').toString();
    final toLoc = (widget.task['to_location_id'] ?? '').toString();
    final sku = (widget.task['sku_id'] ?? '').toString();
    final lot = (widget.task['lot_id'] ?? '').toString();
    final qty = (widget.task['qty_base'] ?? '').toString();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Expected', style: TextStyle(fontWeight: FontWeight.w900)),
            const SizedBox(height: 6),
            Text('FROM: $fromLoc'),
            Text('TO: $toLoc'),
            Text('SKU: $sku'),
            Text('LOT: $lot'),
            Text('QTY: $qty'),
          ],
        ),
      ),
    );
  }

  Widget _progressRow() {
    final items = <Widget>[];
    items.add(_check('LOC', _scanLoc != null && _scanLoc!.isNotEmpty));
    items.add(const SizedBox(width: 8));
    items.add(_check('SKU', _scanSku != null && _scanSku!.isNotEmpty));
    items.add(const SizedBox(width: 8));
    items.add(_check('QTY', _scanQty != null && _scanQty!.isNotEmpty));

    return Row(children: items);
  }

  Widget _check(String label, bool ok) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: ok ? Colors.green.withOpacity(0.1) : Colors.grey.withOpacity(0.1),
        border: Border.all(color: ok ? Colors.green : Colors.grey),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(ok ? Icons.check_circle : Icons.radio_button_unchecked, size: 16, color: ok ? Colors.green : Colors.grey),
          const SizedBox(width: 6),
          Text(label, style: TextStyle(fontWeight: FontWeight.w800, color: ok ? Colors.green : Colors.grey)),
        ],
      ),
    );
  }

  Widget _pill(String s) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.blueGrey.withOpacity(0.08),
        border: Border.all(color: Colors.blueGrey.withOpacity(0.25)),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(s, style: const TextStyle(fontWeight: FontWeight.w800)),
    );
  }
}
