import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pluto_grid/pluto_grid.dart';

import '../../core/providers.dart';
import 'task_walk_sheet.dart';
import 'tasks_repo.dart';

class TasksPage extends ConsumerWidget {
  const TasksPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tasks = ref.watch(tasksProvider);
    final roleAsync = ref.watch(currentRoleProvider);
    final role = roleAsync.value ?? 'viewer';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Tasks (Scan-first)', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
        const SizedBox(height: 10),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Double click một task để vào Task Walk (scan-first). Claim/Complete sẽ gọi RPC để tránh sửa trực tiếp task.',
                    style: TextStyle(color: Colors.black54),
                  ),
                ),
                const SizedBox(width: 12),
                _RoleChip(role: role, loading: roleAsync.isLoading),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Expanded(
          child: tasks.when(
            data: (rows) => _grid(context, ref, rows, role),
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Text('Lỗi: $e', style: const TextStyle(color: Colors.red)),
          ),
        ),
      ],
    );
  }

  Widget _grid(BuildContext context, WidgetRef ref, List<Map<String, dynamic>> rows, String role) {
    final columns = <PlutoColumn>[
      PlutoColumn(title: 'Kind', field: '_kind', type: PlutoColumnType.text(), width: 100),
      PlutoColumn(title: 'Status', field: 'status', type: PlutoColumnType.text(), width: 130),
      PlutoColumn(title: 'SKU', field: 'sku_id', type: PlutoColumnType.text(), width: 160),
      PlutoColumn(title: 'LOT', field: 'lot_id', type: PlutoColumnType.text(), width: 120),
      PlutoColumn(title: 'Qty', field: 'qty_base', type: PlutoColumnType.number(), width: 100),
      PlutoColumn(title: 'Location', field: '_loc', type: PlutoColumnType.text(), width: 220),
      PlutoColumn(title: 'ID', field: 'id', type: PlutoColumnType.text(), width: 240),
    ];

    final plutoRows = rows.map((r) {
      final kind = r['_kind'] ?? '';
      final loc = kind == 'PICK'
          ? (r['location_id'] ?? '')
          : '${r['from_location_id'] ?? ''} → ${r['to_location_id'] ?? ''}';
      return PlutoRow(cells: {
        '_kind': PlutoCell(value: kind),
        'status': PlutoCell(value: r['status']),
        'sku_id': PlutoCell(value: r['sku_id']),
        'lot_id': PlutoCell(value: r['lot_id']),
        'qty_base': PlutoCell(value: r['qty_base']),
        '_loc': PlutoCell(value: loc),
        'id': PlutoCell(value: r['id']),
      });
    }).toList();

    return PlutoGrid(
      columns: columns,
      rows: plutoRows,
      mode: PlutoGridMode.readOnly,
      onRowDoubleTap: (event) async {
        final taskId = event.row.cells['id']?.value?.toString();
        final kind = event.row.cells['_kind']?.value?.toString();
        if (taskId == null || kind == null) return;

        final idx = rows.indexWhere((e) => (e['id'] ?? '').toString() == taskId);
        if (idx < 0) return;

        final api = ref.read(wmsApiProvider);

        await showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          builder: (ctx) {
            return TaskWalkSheet(
              task: rows[idx],
              kind: kind,
              role: role,
              api: api,
              onChanged: () => ref.invalidate(tasksProvider),
            );
          },
        );
      },
      configuration: const PlutoGridConfiguration(),
    );
  }
}

class _RoleChip extends StatelessWidget {
  final String role;
  final bool loading;

  const _RoleChip({required this.role, required this.loading});

  @override
  Widget build(BuildContext context) {
    final text = loading ? 'role: ...' : 'role: $role';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.blueGrey.withOpacity(0.08),
        border: Border.all(color: Colors.blueGrey.withOpacity(0.25)),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(text, style: const TextStyle(fontWeight: FontWeight.w800)),
    );
  }
}
