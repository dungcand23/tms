import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import '../inventory/inventory_excel_analyzer.dart';
import 'billing_providers.dart';

class BillingPage extends ConsumerWidget {
  const BillingPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    final wh = ref.watch(selectedWarehouseProvider);

    return DefaultTabController(
      length: 2,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Billing (Xuất/Nhập theo tháng)',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                ),
              ),
              FilledButton.icon(
                onPressed: (session == null || wh == null) ? null : () => context.go('/billing/import'),
                icon: const Icon(Icons.playlist_add),
                label: const Text('Nhập & Lưu Billing'),
              ),
              const SizedBox(width: 10),
              SizedBox(
                width: 360,
                child: TabBar(
                  tabs: const [
                    Tab(text: 'Phân tích file'),
                    Tab(text: 'Lịch sử'),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (session == null)
            _hintCard(
              icon: Icons.info_outline,
              text: 'Bạn đang ở chế độ Demo/Chưa đăng nhập. Có thể phân tích file, nhưng không thể lưu Billing lên Supabase.',
              action: TextButton.icon(
                onPressed: () => context.go('/settings?autoLogin=google'),
                icon: const Icon(Icons.login),
                label: const Text('Đăng nhập'),
              ),
            )
          else if (wh == null)
            _hintCard(
              icon: Icons.warehouse_outlined,
              text: 'Chưa chọn kho. Vào Settings để chọn kho trước khi lưu Billing.',
              action: TextButton(
                onPressed: () => context.go('/settings'),
                child: const Text('Mở Settings'),
              ),
            ),
          const SizedBox(height: 6),
          Expanded(
            child: TabBarView(
              children: [
                const InventoryExcelAnalyzer(),
                _BillingHistoryTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BillingHistoryTab extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    final wh = ref.watch(selectedWarehouseProvider);
    if (session == null || wh == null) {
      return const Center(
        child: Text('Đăng nhập + chọn kho để xem lịch sử Billing.', style: TextStyle(color: Colors.black54)),
      );
    }

    final async = ref.watch(billingImportsProvider(wh));
    return async.when(
      data: (items) {
        if (items.isEmpty) {
          return const Center(
            child: Text('Chưa có Billing nào được lưu.', style: TextStyle(color: Colors.black54)),
          );
        }
        return ListView.separated(
          itemCount: items.length,
          separatorBuilder: (_, __) => const Divider(height: 1),
          itemBuilder: (context, i) {
            final it = items[i];
            return ListTile(
              leading: const Icon(Icons.receipt_long_outlined),
              title: Text('${it.monthIso} • ${it.sheetName}'),
              subtitle: Text('${it.sourceFileName} • ${it.rowsCount} dòng • Tổng phí: ${it.totalFeeSum}'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.go('/billing/${it.id}'),
            );
          },
        );
      },
      error: (e, _) => Center(child: Text('Error: $e', style: const TextStyle(color: Colors.red))),
      loading: () => const Center(child: CircularProgressIndicator()),
    );
  }
}

Widget _hintCard({required IconData icon, required String text, Widget? action}) {
  return Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          Icon(icon, color: Colors.black54),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(color: Colors.black54))),
          if (action != null) action,
        ],
      ),
    ),
  );
}
