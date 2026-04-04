import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pluto_grid/pluto_grid.dart';

import 'documents_repo.dart';

class DocumentsListPage extends ConsumerWidget {
  final String? initialStatus;
  const DocumentsListPage({super.key, this.initialStatus});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = initialStatus;
    final docs = ref.watch(documentsListProvider(status));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Text('Documents', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
            const Spacer(),
            OutlinedButton.icon(
              onPressed: () => context.go('/documents/new/IN'),
              icon: const Icon(Icons.add),
              label: const Text('New IN'),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: () => context.go('/documents/new/OUT'),
              icon: const Icon(Icons.add),
              label: const Text('New OUT'),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: () => context.go('/documents/new/TRF'),
              icon: const Icon(Icons.add),
              label: const Text('New TRF'),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: () => context.go('/documents/new/ADJ'),
              icon: const Icon(Icons.add),
              label: const Text('New ADJ'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (status != null && status.isNotEmpty)
          Text('Filter: status=$status', style: const TextStyle(color: Colors.black54)),
        const SizedBox(height: 10),
        Expanded(
          child: docs.when(
            data: (rows) => _grid(context, rows),
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Text('Lỗi: $e', style: const TextStyle(color: Colors.red)),
          ),
        ),
      ],
    );
  }

  Widget _grid(BuildContext context, List<Map<String, dynamic>> rows) {
    final columns = <PlutoColumn>[
      PlutoColumn(title: 'Doc No', field: 'doc_no', type: PlutoColumnType.text()),
      PlutoColumn(title: 'Type', field: 'doc_type', type: PlutoColumnType.text(), width: 90),
      PlutoColumn(title: 'Status', field: 'status', type: PlutoColumnType.text(), width: 110),
      PlutoColumn(title: 'Updated', field: 'updated_at_iso', type: PlutoColumnType.text(), width: 180),
      PlutoColumn(title: 'ID', field: 'id', type: PlutoColumnType.text(), width: 240),
    ];

    final plutoRows = rows.map((r) {
      return PlutoRow(
        cells: {
          'doc_no': PlutoCell(value: r['doc_no']),
          'doc_type': PlutoCell(value: r['doc_type']),
          'status': PlutoCell(value: r['status']),
          'updated_at_iso': PlutoCell(value: r['updated_at_iso']),
          'id': PlutoCell(value: r['id']),
        },
      );
    }).toList();

    return PlutoGrid(
      columns: columns,
      rows: plutoRows,
      mode: PlutoGridMode.readOnly,
      onRowDoubleTap: (event) {
        final id = event.row.cells['id']?.value?.toString();
        if (id != null) context.go('/documents/$id');
      },
      configuration: const PlutoGridConfiguration(),
    );
  }
}
