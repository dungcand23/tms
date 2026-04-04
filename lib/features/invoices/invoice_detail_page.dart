import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import 'invoice_providers.dart';

class InvoiceDetailPage extends ConsumerStatefulWidget {
  final String invoiceId;
  const InvoiceDetailPage({super.key, required this.invoiceId});

  @override
  ConsumerState<InvoiceDetailPage> createState() => _InvoiceDetailPageState();
}

class _InvoiceDetailPageState extends ConsumerState<InvoiceDetailPage> {
  bool _saving = false;
  String? _error;
  final Map<String, TextEditingController> _skuCtrls = {};

  @override
  void dispose() {
    for (final c in _skuCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _saveSkuMappings(List<Map<String, dynamic>> items) async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final api = ref.read(wmsApiProvider);
      for (final it in items) {
        final id = it['id']?.toString() ?? '';
        final ctrl = _skuCtrls[id];
        if (ctrl == null) continue;
        final sku = ctrl.text.trim();
        final cur = (it['sku_id'] ?? '').toString().trim();
        if (sku != cur) {
          await api.updateInvoiceItemSku(itemId: id, skuId: sku.isEmpty ? null : sku);
        }
      }
      if (!mounted) return;
      ref.invalidate(invoiceItemsProvider(widget.invoiceId));
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Đã lưu mapping SKU.')));
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _createOutDoc() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final api = ref.read(wmsApiProvider);
      final docId = await api.createOutFromInvoice(widget.invoiceId);
      if (!mounted) return;
      context.go('/documents/$docId');
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final headerAsync = ref.watch(invoiceHeaderProvider(widget.invoiceId));
    final itemsAsync = ref.watch(invoiceItemsProvider(widget.invoiceId));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            IconButton(
              onPressed: _saving ? null : () => context.go('/invoices'),
              icon: const Icon(Icons.arrow_back),
              tooltip: 'Back',
            ),
            const SizedBox(width: 6),
            const Expanded(
              child: Text('Invoice Detail', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
            ),
          ],
        ),
        const SizedBox(height: 8),

        headerAsync.when(
          data: (h) {
            final no = (h['invoice_no'] ?? '').toString();
            final date = (h['invoice_date'] ?? '').toString();
            final seller = (h['seller_name'] ?? '').toString();
            final total = h['total'];
            final status = (h['status'] ?? '').toString();
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(no.isEmpty ? 'Invoice' : no, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    Text([date, seller, 'Status=$status'].where((e) => e.trim().isNotEmpty).join(' · '),
                        style: const TextStyle(color: Colors.black54)),
                    const SizedBox(height: 6),
                    if (total != null)
                      Text('Total: $total', style: const TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 6),
                    const Text('Bước tiếp theo: map SKU cho từng dòng → tạo chứng từ OUT (DRAFT).',
                        style: TextStyle(color: Colors.black54)),
                  ],
                ),
              ),
            );
          },
          loading: () => const Card(child: Padding(padding: EdgeInsets.all(12), child: LinearProgressIndicator())),
          error: (e, _) => Text('Error: $e', style: const TextStyle(color: Colors.red)),
        ),

        const SizedBox(height: 10),

        Expanded(
          child: itemsAsync.when(
            data: (items) {
              for (final it in items) {
                final id = it['id']?.toString() ?? '';
                _skuCtrls.putIfAbsent(id, () => TextEditingController(text: (it['sku_id'] ?? '').toString()));
              }

              final missing = items.where((it) => ((it['sku_id'] ?? '').toString().trim().isEmpty)).length;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Items (${items.length})' + (missing > 0 ? ' · Thiếu SKU: $missing' : ''),
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                      OutlinedButton.icon(
                        onPressed: _saving ? null : () => _saveSkuMappings(items),
                        icon: const Icon(Icons.save_outlined),
                        label: const Text('Save mapping'),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.icon(
                        onPressed: (_saving || missing > 0 || items.isEmpty) ? null : _createOutDoc,
                        icon: const Icon(Icons.playlist_add),
                        label: const Text('Tạo OUT (DRAFT)'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: ListView.separated(
                      itemCount: items.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, i) {
                        final it = items[i];
                        final id = it['id']?.toString() ?? '';
                        final desc = (it['description'] ?? '').toString();
                        final qty = it['qty'];
                        final amt = it['amount'];
                        final ctrl = _skuCtrls[id]!;
                        return ListTile(
                          title: Text(desc.isEmpty ? '(no description)' : desc),
                          subtitle: Text('Qty: ${qty ?? '-'} · Amount: ${amt ?? '-'}'),
                          trailing: SizedBox(
                            width: 190,
                            child: TextField(
                              controller: ctrl,
                              decoration: const InputDecoration(
                                labelText: 'SKU',
                                hintText: 'SKU code/id',
                                border: OutlineInputBorder(),
                                isDense: true,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, style: const TextStyle(color: Colors.red))),
                ],
              );
            },
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('Error: $e')),
          ),
        ),
      ],
    );
  }
}
