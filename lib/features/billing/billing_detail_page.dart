import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pluto_grid/pluto_grid.dart';

import '../../core/providers.dart';
import 'billing_models.dart';
import 'billing_providers.dart';

class BillingDetailPage extends ConsumerStatefulWidget {
  final String importId;
  const BillingDetailPage({super.key, required this.importId});

  @override
  ConsumerState<BillingDetailPage> createState() => _BillingDetailPageState();
}

class _BillingDetailPageState extends ConsumerState<BillingDetailPage> {
  bool _deleting = false;

  @override
  Widget build(BuildContext context) {
    final wh = ref.watch(selectedWarehouseProvider);
    final session = ref.watch(sessionProvider);

    if (session == null || wh == null) {
      return const Center(child: Text('Đăng nhập + chọn kho để xem Billing.', style: TextStyle(color: Colors.black54)));
    }

    final repo = ref.watch(billingRepoProvider);

    return FutureBuilder(
      future: Future.wait([
        repo.getImportMeta(widget.importId),
        repo.summaryByRoute(widget.importId),
        repo.summaryByPlate(widget.importId),
      ]),
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(child: Text('Error: ${snapshot.error}', style: const TextStyle(color: Colors.red)));
        }

        final data = snapshot.data!;
        final meta = data[0] as BillingImportMeta;
        final byRoute = (data[1] as List).cast<Map<String, dynamic>>();
        final byPlate = (data[2] as List).cast<Map<String, dynamic>>();

        return DefaultTabController(
          length: 2,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text('Billing Detail', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                  ),
                  if (_deleting)
                    const Padding(
                      padding: EdgeInsets.only(right: 12),
                      child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                    ),
                  OutlinedButton.icon(
                    onPressed: _deleting ? null : () => _confirmDelete(context),
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('Xoá import'),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 420,
                    child: TabBar(
                      tabs: const [
                        Tab(text: 'Theo Route'),
                        Tab(text: 'Theo Plate'),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              _metaCard(meta),
              const SizedBox(height: 10),
              Expanded(
                child: TabBarView(
                  children: [
                    _summaryGrid(keyField: 'route', rows: byRoute),
                    _summaryGrid(keyField: 'plate', rows: byPlate),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _metaCard(BillingImportMeta meta) {
    final m = meta.mapping;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Mapping đã lưu', style: TextStyle(fontWeight: FontWeight.w900)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 10,
              runSpacing: 6,
              children: [
                _chip('Route: ${m.route ?? '—'}'),
                _chip('Plate: ${m.plate ?? '—'}'),
                _chip('Total fee: ${m.totalFee ?? '—'}'),
                _chip('From: ${m.from ?? '—'}'),
                _chip('To: ${m.to ?? '—'}'),
                _chip('Depart: ${m.departureDate ?? '—'}'),
                _chip('Arrive: ${m.arrivalDate ?? '—'}'),
              ],
            ),
            const SizedBox(height: 8),
            Text('Header row: ${meta.headerRowIndex + 1}', style: const TextStyle(color: Colors.black54)),
          ],
        ),
      ),
    );
  }

  Widget _chip(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.05),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(text, style: const TextStyle(fontSize: 12)),
    );
  }

  Widget _summaryGrid({required String keyField, required List<Map<String, dynamic>> rows}) {
    final cols = <PlutoColumn>[
      PlutoColumn(title: keyField.toUpperCase(), field: 'k', type: PlutoColumnType.text()),
      PlutoColumn(title: 'SUM total_fee', field: 'sum', type: PlutoColumnType.number()),
      PlutoColumn(title: 'COUNT', field: 'cnt', type: PlutoColumnType.number()),
    ];
    final gridRows = rows
        .map((r) => PlutoRow(cells: {
              'k': PlutoCell(value: (r[keyField] ?? '').toString()),
              'sum': PlutoCell(value: r['total_fee_sum'] ?? 0),
              'cnt': PlutoCell(value: r['rows_count'] ?? 0),
            }))
        .toList();

    return PlutoGrid(
      columns: cols,
      rows: gridRows,
      onLoaded: (e) {
        e.stateManager.setShowColumnFilter(true);
        e.stateManager.setSelectingMode(PlutoGridSelectingMode.row);
      },
      configuration: const PlutoGridConfiguration(),
    );
  }

  Future<void> _confirmDelete(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: const Text('Xoá Billing import?'),
          content: const Text('Hành động này sẽ xoá cả lines (ON DELETE CASCADE).'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Huỷ')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Xoá')),
          ],
        );
      },
    );
    if (ok != true) return;

    setState(() => _deleting = true);
    try {
      final repo = ref.read(billingRepoProvider);
      await repo.deleteImport(widget.importId);
      final wh = ref.read(selectedWarehouseProvider);
      if (wh != null) ref.invalidate(billingImportsProvider(wh));
      if (mounted) context.go('/billing');
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Delete error: $e')));
      }
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }
}
