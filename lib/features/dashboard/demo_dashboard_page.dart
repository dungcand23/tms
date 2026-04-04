import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Dashboard shown when user is unauthenticated but entered Demo mode.
class DemoDashboardPage extends StatelessWidget {
  const DemoDashboardPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Dashboard (Demo)', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
        const SizedBox(height: 10),
        const Card(
          child: Padding(
            padding: EdgeInsets.all(14),
            child: Text(
              'Bạn đang ở chế độ Demo (read-only).\n'
              '- Không hiển thị dữ liệu Supabase thật\n'
              '- Không thể tạo/duyệt/post chứng từ\n'
              '- Không thể upload attachment\n\n'
              'Đăng nhập để sử dụng WMS đầy đủ (Supabase Auth + RLS).',
              style: TextStyle(color: Colors.black54, height: 1.35),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            FilledButton.icon(
              onPressed: () => context.go('/settings?autoLogin=google'),
              icon: const Icon(Icons.login),
              label: const Text('Đăng nhập'),
            ),
            OutlinedButton.icon(
              onPressed: () => context.go('/settings'),
              icon: const Icon(Icons.settings_outlined),
              label: const Text('Mở Settings'),
            ),
          ],
        ),
      ],
    );
  }
}
