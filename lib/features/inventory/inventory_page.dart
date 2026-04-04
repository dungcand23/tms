import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pluto_grid/pluto_grid.dart';

import 'inventory_repo.dart';
import 'inventory_excel_analyzer.dart';

class InventoryPage extends ConsumerStatefulWidget {
  final String? initialSku;
  final String? initialLoc;
  const InventoryPage({super.key, this.initialSku, this.initialLoc});

  @override
  ConsumerState<InventoryPage> createState() => _InventoryPageState();
}

class _InventoryPageState extends ConsumerState<InventoryPage> {
  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _InventoryHeader(),
          SizedBox(height: 8),
          Expanded(
            child: TabBarView(
              children: [
                _BalancesTab(),
                InventoryExcelAnalyzer(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _InventoryHeader extends StatelessWidget {
  const _InventoryHeader();

  @override
  Widget build(BuildContext context) {
    return Row(
      children: const [
        Expanded(
          child: Text(
            'Inventory',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
        ),
        SizedBox(
          width: 360,
          child: TabBar(
            isScrollable: false,
            tabs: [
              Tab(text: 'Tồn kho'),
              Tab(text: 'Excel'),
            ],
          ),
        ),
      ],
    );
  }
}

class _BalancesTab extends ConsumerStatefulWidget {
  final String? initialSku;
  final String? initialLoc;
  const _BalancesTab({this.initialSku, this.initialLoc});

  @override
  ConsumerState<_BalancesTab> createState() => _BalancesTabState();
}

class _BalancesTabState extends ConsumerState<_BalancesTab> {
  late final TextEditingController _sku;
  late final TextEditingController _loc;

  PlutoGridStateManager? _state;

  @override
  void initState() {
    super.initState();
    _sku = TextEditingController(text: widget.initialSku ?? '');
    _loc = TextEditingController(text: widget.initialLoc ?? '');
  }

  @override
  void dispose() {
    _sku.dispose();
    _loc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final balances = ref.watch(balancesProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          runSpacing: 10,
          children: [
            SizedBox(
              width: 220,
              child: TextField(
                controller: _sku,
                decoration: const InputDecoration(labelText: 'Filter SKU'),
                onSubmitted: (_) => setState(() {}),
              ),
            ),
            SizedBox(
              width: 220,
              child: TextField(
                controller: _loc,
                decoration: const InputDecoration(labelText: 'Filter Location'),
                onSubmitted: (_) => setState(() {}),
              ),
            ),
            FilledButton(
              onPressed: () => setState(() {}),
              child: const Text('Apply'),
            ),
            if (_state != null) ...[
              OutlinedButton.icon(
                onPressed: () => _state!.setShowColumnFilter(!(_state!.showColumnFilter ?? false)),
                icon: const Icon(Icons.filter_alt_outlined),
                label: Text((_state!.showColumnFilter ?? false) ? 'Ẩn Filter' : 'Hiện Filter'),
              ),
              OutlinedButton.icon(
                onPressed: () {
                  _state!.setFilter(null);
                  _state!.setShowColumnFilter(false);
                  _state!.resetCurrentState();
                },
                icon: const Icon(Icons.refresh),
                label: const Text('Reset Grid'),
              ),
            ]
          ],
        ),
        const SizedBox(height: 10),
        Expanded(
          child: balances.when(
            data: (rows) => _grid(rows),
            error: (e, _) => Center(child: Text('Error: $e')),
            loading: () => const Center(child: CircularProgressIndicator()),
          ),
        ),
      ],
    );
  }

  Widget _grid(List<Map<String, dynamic>> rows) {
    final skuFilter = _sku.text.trim().toLowerCase();
    final locFilter = _loc.text.trim().toLowerCase();

    final filtered = rows.where((r) {
      final sku = (r['sku_id'] as String?)?.toLowerCase() ?? '';
      final loc = (r['location_id'] as String?)?.toLowerCase() ?? '';
      if (skuFilter.isNotEmpty && !sku.contains(skuFilter)) return false;
      if (locFilter.isNotEmpty && !loc.contains(locFilter)) return false;
      return true;
    }).toList();

    final columns = <PlutoColumn>[
      PlutoColumn(title: 'Location', field: 'location_id', type: PlutoColumnType.text(), width: 140, enableFilterMenuItem: true),
      PlutoColumn(title: 'SKU', field: 'sku_id', type: PlutoColumnType.text(), width: 170, enableFilterMenuItem: true),
      PlutoColumn(title: 'LOT', field: 'lot_id', type: PlutoColumnType.text(), width: 140, enableFilterMenuItem: true),
      PlutoColumn(title: 'Status', field: 'status', type: PlutoColumnType.text(), width: 120, enableFilterMenuItem: true),
      PlutoColumn(title: 'Qty', field: 'qty_base', type: PlutoColumnType.number(), width: 120, enableFilterMenuItem: true),
      PlutoColumn(title: 'Updated', field: 'updated_at_iso', type: PlutoColumnType.text(), width: 160),
    ];

    final plutoRows = filtered.map((r) {
      return PlutoRow(cells: {
        'location_id': PlutoCell(value: r['location_id']),
        'sku_id': PlutoCell(value: r['sku_id']),
        'lot_id': PlutoCell(value: r['lot_id']),
        'status': PlutoCell(value: r['status']),
        'qty_base': PlutoCell(value: r['qty_base']),
        'updated_at_iso': PlutoCell(value: r['updated_at_iso']),
      });
    }).toList();

    return PlutoGrid(
      columns: columns,
      rows: plutoRows,
      onLoaded: (e) {
        _state = e.stateManager;
        e.stateManager.setShowColumnFilter(false);
        e.stateManager.setSelectingMode(PlutoGridSelectingMode.row);
      },
      configuration: const PlutoGridConfiguration(),
    );
  }
}
