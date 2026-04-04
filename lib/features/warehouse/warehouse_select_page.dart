import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';

class WarehouseSelectPage extends ConsumerWidget {
  const WarehouseSelectPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final warehousesAsync = ref.watch(allowedWarehousesProvider);
    final profileAsync = ref.watch(profileProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Chọn kho'),
        actions: [
          TextButton.icon(
            onPressed: () async {
              await ref.read(supabaseProvider).auth.signOut();
              ref.read(selectedWarehouseProvider.notifier).state = null;
            },
            icon: const Icon(Icons.logout),
            label: const Text('Đăng xuất'),
          )
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  profileAsync.when(
                    data: (p) => Text('Role: ${p.role}', style: const TextStyle(fontWeight: FontWeight.w800)),
                    loading: () => const Text('Đang tải profile…'),
                    error: (e, _) => Text('Lỗi profile: $e', style: const TextStyle(color: Colors.red)),
                  ),
                  const SizedBox(height: 12),
                  const Text('Bạn chỉ thấy các kho đã được cấp quyền (wms_user_warehouses).'),
                  const SizedBox(height: 12),
                  warehousesAsync.when(
                    data: (warehouses) {
                      if (warehouses.isEmpty) {
                        return const Text(
                          'Tài khoản chưa được gán kho. Hãy nhờ Admin add vào bảng wms_user_warehouses.',
                          style: TextStyle(color: Colors.red),
                        );
                      }
                      return Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          for (final wh in warehouses)
                            FilledButton(
                              onPressed: () async {
                                await persistSelectedWarehouse(ref, wh);
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Đã chọn kho $wh')));
                                }
                              },
                              child: Text(wh),
                            ),
                        ],
                      );
                    },
                    loading: () => const Center(child: CircularProgressIndicator()),
                    error: (e, _) => Text('Lỗi: $e', style: const TextStyle(color: Colors.red)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
