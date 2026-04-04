import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pluto_grid/pluto_grid.dart';

import 'audit_repo.dart';

class AuditPage extends ConsumerWidget {
  const AuditPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final audit = ref.watch(auditProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Audit Log', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
        const SizedBox(height: 10),
        Expanded(
          child: audit.when(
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
      PlutoColumn(title: 'Time', field: 'ts_iso', type: PlutoColumnType.text(), width: 180),
      PlutoColumn(title: 'Actor', field: 'actor', type: PlutoColumnType.text(), width: 200),
      PlutoColumn(title: 'Action', field: 'action', type: PlutoColumnType.text(), width: 140),
      PlutoColumn(title: 'Entity', field: 'entity_type', type: PlutoColumnType.text(), width: 110),
      PlutoColumn(title: 'Entity ID', field: 'entity_id', type: PlutoColumnType.text(), width: 240),
      PlutoColumn(title: 'Note', field: 'note', type: PlutoColumnType.text()),
    ];

    final plutoRows = rows.map((r) {
      return PlutoRow(cells: {
        'ts_iso': PlutoCell(value: r['ts_iso']),
        'actor': PlutoCell(value: r['actor']),
        'action': PlutoCell(value: r['action']),
        'entity_type': PlutoCell(value: r['entity_type']),
        'entity_id': PlutoCell(value: r['entity_id']),
        'note': PlutoCell(value: r['note'] ?? ''),
      });
    }).toList();

    return PlutoGrid(columns: columns, rows: plutoRows, mode: PlutoGridMode.readOnly, configuration: const PlutoGridConfiguration());
  }
}
