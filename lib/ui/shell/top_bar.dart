import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/app_colors.dart';
import '../../core/providers.dart';

class TopBar extends ConsumerWidget {
  const TopBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    final wh      = session == null ? '--' : (ref.watch(selectedWarehouseProvider) ?? '--');
    final online  = ref.watch(isOnlineProvider).value ?? false;
    final role    = session == null
        ? 'No Auth'
        : ref.watch(currentRoleProvider).maybeWhen(data: (r) => r, orElse: () => '…');

    final currentRoute = GoRouterState.of(context).matchedLocation;
    final pageTitle = _titleForRoute(currentRoute);

    return Container(
      height: 60,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          // Page title
          Text(
            pageTitle,
            style: GoogleFonts.dmSans(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
              letterSpacing: -0.2,
            ),
          ),
          const Spacer(),
          // Online indicator
          _OnlinePill(online: online),
          const SizedBox(width: 8),
          // Warehouse chip
          _Chip(icon: Icons.warehouse_rounded,  label: wh,               color: AppColors.blue),
          const SizedBox(width: 6),
          // Role chip
          _Chip(icon: Icons.badge_rounded, label: role.toUpperCase(), color: _roleColor(role)),
          const SizedBox(width: 16),
          const _Divider(),
          const SizedBox(width: 16),
          // Actions
          OutlinedButton.icon(
            onPressed: () => context.go('/documents/new/IN'),
            icon: const Icon(Icons.arrow_downward_rounded, size: 15),
            label: const Text('Nhập kho'),
          ),
          const SizedBox(width: 8),
          FilledButton.icon(
            onPressed: () => context.go('/documents/new/OUT'),
            icon: const Icon(Icons.arrow_upward_rounded, size: 15),
            label: const Text('Xuất kho'),
          ),
        ],
      ),
    );
  }

  String _titleForRoute(String route) => switch (route) {
    String r when r.startsWith('/dashboard')  => 'Dashboard',
    String r when r.startsWith('/documents')  => 'Quản lý chứng từ',
    String r when r.startsWith('/inventory')  => 'Tồn kho',
    String r when r.startsWith('/ledger')     => 'Sổ cái',
    String r when r.startsWith('/tasks')      => 'Tác vụ kho',
    String r when r.startsWith('/transport')  => 'Vận chuyển',
    String r when r.startsWith('/billing')    => 'Billing',
    String r when r.startsWith('/invoices')   => 'Hoá đơn AI',
    String r when r.startsWith('/master')     => 'Danh mục',
    String r when r.startsWith('/audit')      => 'Audit',
    String r when r.startsWith('/settings')   => 'Cài đặt',
    _                                         => 'WMS Pro',
  };

  Color _roleColor(String role) => switch (role.toLowerCase()) {
    'admin'   => AppColors.red,
    'owner'   => AppColors.amber,
    'manager' => AppColors.blue,
    _         => AppColors.textSecondary,
  };
}

// ── Online / offline pulsing indicator ───────────────────────────────────────

class _OnlinePill extends StatefulWidget {
  final bool online;
  const _OnlinePill({required this.online});

  @override
  State<_OnlinePill> createState() => _OnlinePillState();
}

class _OnlinePillState extends State<_OnlinePill> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _pulse;

  @override
  void initState() {
    super.initState();
    _ctrl  = AnimationController(vsync: this, duration: const Duration(seconds: 2))..repeat(reverse: true);
    _pulse = Tween<double>(begin: 0.4, end: 1.0).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final color = widget.online ? AppColors.green : AppColors.orange;
    final label = widget.online ? 'Online' : 'Offline';

    return Tooltip(
      message: widget.online ? 'Kết nối Supabase tốt' : 'Ngoại tuyến — đang dùng cache',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedBuilder(
            animation: _pulse,
            builder: (_, __) => Container(
              width: 7, height: 7,
              decoration: BoxDecoration(
                color: widget.online ? color.withOpacity(_pulse.value) : color,
                shape: BoxShape.circle,
              ),
            ),
          ),
          const SizedBox(width: 5),
          Text(label, style: GoogleFonts.dmSans(fontSize: 12, fontWeight: FontWeight.w500, color: color)),
        ],
      ),
    );
  }
}

// ── Tag chip ─────────────────────────────────────────────────────────────────

class _Chip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  const _Chip({required this.icon, required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withOpacity(0.06),
        border: Border.all(color: color.withOpacity(0.22)),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 5),
          Text(label, style: GoogleFonts.dmSans(fontWeight: FontWeight.w600, color: color, fontSize: 12)),
        ],
      ),
    );
  }
}

class _Divider extends StatelessWidget {
  const _Divider();

  @override
  Widget build(BuildContext context) => Container(width: 1, height: 22, color: AppColors.border);
}
