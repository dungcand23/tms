import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import 'invoice_providers.dart';

class InvoicesPage extends ConsumerWidget {
  const InvoicesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    final wh = ref.watch(selectedWarehouseProvider);
    final data = ref.watch(invoicesProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Invoices (AI) · Nhập hoá đơn từ ảnh/PDF',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
              ),
            ),
            FilledButton.icon(
              onPressed: (session == null || wh == null) ? null : () => context.go('/invoices/new'),
              icon: const Icon(Icons.document_scanner_outlined),
              label: const Text('Thêm hoá đơn (AI)'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        const Text(
          'Luồng: Upload hoá đơn → AI đọc → map SKU → tạo chứng từ OUT (DRAFT).',
          style: TextStyle(color: Colors.black54),
        ),
        const SizedBox(height: 12),

        Expanded(
          child: data.when(
            data: (rows) {
              if (rows.isEmpty) {
                return const Center(child: Text('Chưa có hoá đơn nào. Nhấn "Thêm hoá đơn (AI)" để bắt đầu.'));
              }
              return ListView.separated(
                itemCount: rows.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (context, i) {
                  final r = rows[i];
                  final id = (r['id'] ?? '').toString();
                  final no = (r['invoice_no'] ?? '').toString();
                  final date = (r['invoice_date'] ?? '').toString();
                  final seller = (r['seller_name'] ?? '').toString();
                  final total = r['total'];
                  final status = (r['status'] ?? '').toString();
                  return ListTile(
                    leading: const Icon(Icons.receipt_long_outlined),
                    title: Text(no.isEmpty ? 'Invoice' : no, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text([date, seller, 'Status=$status'].where((e) => e.trim().isNotEmpty).join(' · ')),
                    trailing: Text(total == null ? '' : total.toString()),
                    onTap: () => context.go('/invoices/$id'),
                  );
                },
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
