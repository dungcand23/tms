import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pluto_grid/pluto_grid.dart';

import 'ledger_repo.dart';

class LedgerPage extends ConsumerWidget {
  const LedgerPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ledger = ref.watch(ledgerProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Ledger (Read-only)', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
        const SizedBox(height: 10),
        Expanded(
          child: ledger.when(
            data: (rows) => _grid(rows),
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Text('Lỗi: $e', style: const TextStyle(color: Colors.red)),
          ),
        ),
      ],
    );
  }

  Widget _grid(List<Map<String, dynamic>> rows) {
    final columns = <PlutoColumn>[
      PlutoColumn(title: 'ts', field: 'ts_iso', type: PlutoColumnType.text(), width: 180),
      PlutoColumn(title: 'Doc No', field: 'doc_no', type: PlutoColumnType.text(), width: 160),
      PlutoColumn(title: 'Type', field: 'doc_type', type: PlutoColumnType.text(), width: 90),
      PlutoColumn(title: 'Loc', field: 'location_id', type: PlutoColumnType.text(), width: 140),
      PlutoColumn(title: 'SKU', field: 'sku_id', type: PlutoColumnType.text(), width: 160),
      PlutoColumn(title: 'LOT', field: 'lot_id', type: PlutoColumnType.text(), width: 120),
      PlutoColumn(title: 'Status', field: 'status', type: PlutoColumnType.text(), width: 110),
      PlutoColumn(title: 'Delta', field: 'delta_base', type: PlutoColumnType.number()),
      PlutoColumn(title: 'Line', field: 'line_id', type: PlutoColumnType.text(), width: 220),
    ];

    final plutoRows = rows.map((r) {
      return PlutoRow(cells: {
        'ts_iso': PlutoCell(value: r['ts_iso']),
        'doc_no': PlutoCell(value: r['doc_no']),
        'doc_type': PlutoCell(value: r['doc_type']),
        'location_id': PlutoCell(value: r['location_id']),
        'sku_id': PlutoCell(value: r['sku_id']),
        'lot_id': PlutoCell(value: r['lot_id']),
        'status': PlutoCell(value: r['status']),
        'delta_base': PlutoCell(value: r['delta_base']),
        'line_id': PlutoCell(value: r['line_id']),
      });
    }).toList();

    return PlutoGrid(
      columns: columns,
      rows: plutoRows,
      mode: PlutoGridMode.readOnly,
      configuration: const PlutoGridConfiguration(),
    );
  }
}
