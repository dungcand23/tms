import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/app_colors.dart';
import '../../core/providers.dart';
import '../../core/ui/ui_state.dart';

class _NavItem {
  final IconData icon;
  final String label;
  final String route;
  final bool dividerBefore;
  const _NavItem({required this.icon, required this.label, required this.route, this.dividerBefore = false});
}

const _navItems = <_NavItem>[
  _NavItem(icon: Icons.grid_view_rounded,             label: 'Dashboard',  route: '/dashboard'),
  _NavItem(icon: Icons.receipt_long_rounded,           label: 'Chứng từ',   route: '/documents'),
  _NavItem(icon: Icons.inventory_2_rounded,            label: 'Tồn kho',    route: '/inventory'),
  _NavItem(icon: Icons.show_chart_rounded,             label: 'Sổ cái',     route: '/ledger'),
  _NavItem(icon: Icons.task_alt_rounded,               label: 'Tác vụ',     route: '/tasks'),
  _NavItem(icon: Icons.local_shipping_rounded,         label: 'Vận chuyển', route: '/transport'),
  _NavItem(icon: Icons.map_rounded,                    label: 'Fleet TMS',   route: '/fleet'),
  _NavItem(icon: Icons.account_balance_wallet_rounded, label: 'Billing',    route: '/billing'),
  _NavItem(icon: Icons.auto_awesome_rounded,           label: 'Hoá đơn AI', route: '/invoices'),
  _NavItem(icon: Icons.hub_rounded,      label: 'Danh mục', route: '/master',   dividerBefore: true),
  _NavItem(icon: Icons.history_rounded,  label: 'Audit',    route: '/audit'),
  _NavItem(icon: Icons.settings_rounded, label: 'Cài đặt',  route: '/settings'),
];

class Sidebar extends ConsumerStatefulWidget {
  const Sidebar({super.key});

  @override
  ConsumerState<Sidebar> createState() => _SidebarState();
}

class _SidebarState extends ConsumerState<Sidebar> {
  String? _hoveredRoute;

  @override
  Widget build(BuildContext context) {
    final collapsed = ref.watch(sidebarCollapsedProvider);
    final session   = ref.watch(sessionProvider);
    final wh        = session == null ? '--' : (ref.watch(selectedWarehouseProvider) ?? '--');
    final profile   = session == null ? null : ref.watch(profileProvider);
    final pending   = session == null ? null : ref.watch(pendingCountsProvider);

    final userName = session == null
        ? 'Guest'
        : profile?.maybeWhen(data: (p) => p.fullName ?? 'User', orElse: () => '…') ?? '…';
    final userRole = session == null
        ? 'Guest'
        : profile?.maybeWhen(data: (p) => p.role, orElse: () => '…') ?? '…';

    final totalPending = (pending?.value?.pendingApprove ?? 0) + (pending?.value?.pendingPost ?? 0);
    final currentRoute = GoRouterState.of(context).matchedLocation;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeInOut,
      width: collapsed ? 66 : 248,
      decoration: const BoxDecoration(
        color: AppColors.sidebarBg,
        border: Border(right: BorderSide(color: AppColors.sidebarBorder)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildBrand(collapsed),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              child: Column(
                children: [
                  for (final item in _navItems) ...[
                    if (item.dividerBefore)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: const Divider(height: 1, color: AppColors.sidebarBorder),
                      ),
                    _buildNavTile(
                      context,
                      item: item,
                      collapsed: collapsed,
                      isActive: _isActive(currentRoute, item.route),
                      isHovered: _hoveredRoute == item.route,
                      badge: item.route == '/documents' ? totalPending : 0,
                    ),
                  ],
                ],
              ),
            ),
          ),
          _buildFooter(collapsed, wh: wh, name: userName, role: userRole),
        ],
      ),
    );
  }

  bool _isActive(String current, String route) {
    if (route == '/dashboard') return current == route;
    return current.startsWith(route.split('?').first);
  }

  Widget _buildBrand(bool collapsed) {
    return Container(
      height: 60,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.sidebarBorder)),
      ),
      child: Row(
        children: [
          Container(
            width: 34, height: 34,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [AppColors.amber, Color(0xFFEF4444)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(9),
            ),
            child: const Center(child: Icon(Icons.warehouse_rounded, color: Colors.white, size: 17)),
          ),
          if (!collapsed) ...[
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('WMS Pro', style: GoogleFonts.dmSans(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14, letterSpacing: -0.3)),
                  Text('Next Generation', style: GoogleFonts.dmSans(color: AppColors.sidebarText, fontSize: 10.5)),
                ],
              ),
            ),
          ] else
            const Spacer(),
          GestureDetector(
            onTap: () => ref.read(sidebarCollapsedProvider.notifier).state = !collapsed,
            child: Container(
              width: 26, height: 26,
              decoration: BoxDecoration(
                color: AppColors.sidebarSurface,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: AppColors.sidebarBorder),
              ),
              child: Icon(collapsed ? Icons.chevron_right_rounded : Icons.chevron_left_rounded, color: AppColors.sidebarText, size: 15),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNavTile(
    BuildContext context, {
    required _NavItem item,
    required bool collapsed,
    required bool isActive,
    required bool isHovered,
    int badge = 0,
  }) {
    final iconColor = isActive ? Colors.white : isHovered ? AppColors.sidebarTextHover : AppColors.sidebarText;

    return MouseRegion(
      onEnter: (_) => setState(() => _hoveredRoute = item.route),
      onExit:  (_) => setState(() => _hoveredRoute = null),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () => context.go(item.route),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          margin: const EdgeInsets.symmetric(vertical: 1),
          height: 38,
          decoration: BoxDecoration(
            color: isActive
                ? AppColors.sidebarSurface
                : isHovered ? AppColors.sidebarSurface.withOpacity(0.45) : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: 3, height: 18,
                decoration: BoxDecoration(
                  color: isActive ? AppColors.amber : Colors.transparent,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 9),
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Icon(item.icon, size: 18, color: iconColor),
                  if (badge > 0 && collapsed)
                    Positioned(
                      right: -5, top: -4,
                      child: Container(
                        width: 14, height: 14,
                        decoration: const BoxDecoration(color: AppColors.red, shape: BoxShape.circle),
                        child: Center(
                          child: Text(
                            badge > 9 ? '9+' : '$badge',
                            style: const TextStyle(color: Colors.white, fontSize: 8, fontWeight: FontWeight.w800),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              if (!collapsed) ...[
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    item.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.dmSans(fontSize: 13, fontWeight: isActive ? FontWeight.w600 : FontWeight.w500, color: iconColor),
                  ),
                ),
                if (badge > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                    margin: const EdgeInsets.only(right: 10),
                    decoration: BoxDecoration(
                      color: AppColors.red.withOpacity(0.18),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      badge > 99 ? '99+' : '$badge',
                      style: GoogleFonts.dmSans(color: AppColors.red, fontSize: 10, fontWeight: FontWeight.w700),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFooter(bool collapsed, {required String wh, required String name, required String role}) {
    final initial = name.isNotEmpty ? name[0].toUpperCase() : '?';
    final avatar = Container(
      width: 34, height: 34,
      decoration: BoxDecoration(
        color: AppColors.amber.withOpacity(0.12),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: AppColors.amber.withOpacity(0.3)),
      ),
      child: Center(
        child: Text(initial, style: GoogleFonts.dmSans(color: AppColors.amber, fontWeight: FontWeight.w800, fontSize: 14)),
      ),
    );

    return Container(
      padding: EdgeInsets.symmetric(horizontal: collapsed ? 10 : 14, vertical: 12),
      decoration: BoxDecoration(
        border: const Border(top: BorderSide(color: AppColors.sidebarBorder)),
        color: AppColors.sidebarSurface.withOpacity(0.35),
      ),
      child: collapsed
          ? Tooltip(message: '$name · $role · $wh', child: Center(child: avatar))
          : Row(
              children: [
                avatar,
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.dmSans(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13)),
                      Text('$role · $wh', maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.dmSans(color: AppColors.sidebarText, fontSize: 11)),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}
