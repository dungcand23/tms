import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pluto_grid/pluto_grid.dart';
import 'package:uuid/uuid.dart';

import '../../core/providers.dart';
import 'master_repo.dart';

class MasterPage extends ConsumerStatefulWidget {
  const MasterPage({super.key});

  @override
  ConsumerState<MasterPage> createState() => _MasterPageState();
}

class _MasterPageState extends ConsumerState<MasterPage> with SingleTickerProviderStateMixin {
  late final TabController _tabs;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  bool _canWrite(String role) => role == 'admin' || role == 'supervisor';

  @override
  Widget build(BuildContext context) {
    final roleAsync = ref.watch(currentRoleProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Text('Master Data', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
            const Spacer(),
            roleAsync.when(
              data: (role) => Text('Role: $role', style: const TextStyle(color: Colors.black54)),
              loading: () => const SizedBox.shrink(),
              error: (_, __) => const SizedBox.shrink(),
            ),
          ],
        ),
        const SizedBox(height: 10),
        TabBar(
          controller: _tabs,
          tabs: const [
            Tab(text: 'SKUs'),
            Tab(text: 'Locations'),
          ],
        ),
        const SizedBox(height: 10),
        Expanded(
          child: TabBarView(
            controller: _tabs,
            children: [
              _skuTab(context),
              _locationTab(context),
            ],
          ),
        ),
      ],
    );
  }

  Widget _skuTab(BuildContext context) {
    final skus = ref.watch(skusProvider);
    final role = ref.watch(currentRoleProvider).value ?? 'viewer';
    final canWrite = _canWrite(role);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Spacer(),
            if (canWrite)
              FilledButton.icon(
                onPressed: () => _showCreateSku(context),
                icon: const Icon(Icons.add),
                label: const Text('New SKU'),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Expanded(
          child: skus.when(
            data: (rows) => _gridSkus(rows),
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Text('Lỗi: $e', style: const TextStyle(color: Colors.red)),
          ),
        ),
      ],
    );
  }

  Widget _locationTab(BuildContext context) {
    final locations = ref.watch(locationsProvider);
    final role = ref.watch(currentRoleProvider).value ?? 'viewer';
    final canWrite = _canWrite(role);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Spacer(),
            if (canWrite)
              FilledButton.icon(
                onPressed: () => _showCreateLocation(context),
                icon: const Icon(Icons.add),
                label: const Text('New Location'),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Expanded(
          child: locations.when(
            data: (rows) => _gridLocations(rows),
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Text('Lỗi: $e', style: const TextStyle(color: Colors.red)),
          ),
        ),
      ],
    );
  }

  Widget _gridSkus(List<Map<String, dynamic>> rows) {
    final columns = <PlutoColumn>[
      PlutoColumn(title: 'SKU ID', field: 'id', type: PlutoColumnType.text(), width: 180),
      PlutoColumn(title: 'Name', field: 'name', type: PlutoColumnType.text()),
      PlutoColumn(title: 'Base UOM', field: 'base_uom', type: PlutoColumnType.text(), width: 120),
      PlutoColumn(title: 'Serial', field: 'tracking_serial', type: PlutoColumnType.text(), width: 90),
    ];

    final plutoRows = rows.map((r) {
      final payload = (r['payload'] as Map?)?.cast<String, dynamic>() ?? {};
      return PlutoRow(cells: {
        'id': PlutoCell(value: r['id']),
        'name': PlutoCell(value: payload['name'] ?? ''),
        'base_uom': PlutoCell(value: payload['base_uom'] ?? 'BASE'),
        'tracking_serial': PlutoCell(value: (payload['tracking_serial'] ?? false).toString()),
      });
    }).toList();

    return PlutoGrid(columns: columns, rows: plutoRows, mode: PlutoGridMode.readOnly, configuration: const PlutoGridConfiguration());
  }

  Widget _gridLocations(List<Map<String, dynamic>> rows) {
    final columns = <PlutoColumn>[
      PlutoColumn(title: 'Code', field: 'code', type: PlutoColumnType.text(), width: 160),
      PlutoColumn(title: 'Type', field: 'type', type: PlutoColumnType.text(), width: 120),
      PlutoColumn(title: 'Name', field: 'name', type: PlutoColumnType.text()),
      PlutoColumn(title: 'ID', field: 'id', type: PlutoColumnType.text(), width: 240),
    ];

    final plutoRows = rows.map((r) {
      final payload = (r['payload'] as Map?)?.cast<String, dynamic>() ?? {};
      return PlutoRow(cells: {
        'code': PlutoCell(value: r['code']),
        'type': PlutoCell(value: payload['type'] ?? ''),
        'name': PlutoCell(value: payload['name'] ?? ''),
        'id': PlutoCell(value: r['id']),
      });
    }).toList();

    return PlutoGrid(columns: columns, rows: plutoRows, mode: PlutoGridMode.readOnly, configuration: const PlutoGridConfiguration());
  }

  Future<void> _showCreateSku(BuildContext context) async {
    final wh = ref.read(selectedWarehouseProvider);
    if (wh == null) return;
    final idCtrl = TextEditingController();
    final nameCtrl = TextEditingController();
    bool serial = false;

    await showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('New SKU'),
        content: StatefulBuilder(
          builder: (context, setSt) {
            return SizedBox(
              width: 420,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(controller: idCtrl, decoration: const InputDecoration(labelText: 'SKU ID')),
                  const SizedBox(height: 10),
                  TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Name')),
                  const SizedBox(height: 10),
                  CheckboxListTile(
                    value: serial,
                    onChanged: (v) => setSt(() => serial = v ?? false),
                    title: const Text('Tracking serial'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ],
              ),
            );
          },
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              final api = ref.read(wmsApiProvider);
              final skuId = idCtrl.text.trim();
              if (skuId.isEmpty) return;
              await api.upsertSku(
                id: skuId,
                warehouseCode: wh,
                payload: {'name': nameCtrl.text.trim(), 'base_uom': 'BASE', 'tracking_serial': serial},
              );
              if (context.mounted) Navigator.pop(context);
              ref.invalidate(skusProvider);
            },
            child: const Text('Create'),
          ),
        ],
      ),
    );
  }

  Future<void> _showCreateLocation(BuildContext context) async {
    final wh = ref.read(selectedWarehouseProvider);
    if (wh == null) return;
    final codeCtrl = TextEditingController();
    final nameCtrl = TextEditingController();
    final typeCtrl = TextEditingController(text: 'PICK');

    await showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('New Location'),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: codeCtrl, decoration: const InputDecoration(labelText: 'Code (unique in warehouse)')),
              const SizedBox(height: 10),
              TextField(controller: typeCtrl, decoration: const InputDecoration(labelText: 'Type (RCV/STG/PICK/BULK/DOCK)')),
              const SizedBox(height: 10),
              TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Name')),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              final api = ref.read(wmsApiProvider);
              final code = codeCtrl.text.trim();
              if (code.isEmpty) return;
              await api.upsertLocation(
                id: const Uuid().v4(),
                warehouseCode: wh,
                code: code,
                payload: {'type': typeCtrl.text.trim(), 'name': nameCtrl.text.trim()},
              );
              if (context.mounted) Navigator.pop(context);
              ref.invalidate(locationsProvider);
            },
            child: const Text('Create'),
          ),
        ],
      ),
    );
  }
}
