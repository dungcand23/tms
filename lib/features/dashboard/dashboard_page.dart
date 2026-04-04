import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/app_colors.dart';
import '../../core/providers.dart';
import '../../ui/widgets/kpi_card.dart';

final dashboardCountsProvider = FutureProvider<Map<String, int>>((ref) async {
  final api = ref.watch(wmsApiProvider);
  final wh  = ref.watch(selectedWarehouseProvider);
  if (wh == null) return const {};
  final docs = await api.listDocuments(warehouseCode: wh, limit: 500);
  final counts = <String, int>{};
  for (final d in docs) {
    final s = (d['status'] as String?) ?? 'UNKNOWN';
    counts[s] = (counts[s] ?? 0) + 1;
  }
  return counts;
});

class DashboardPage extends ConsumerWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final counts  = ref.watch(dashboardCountsProvider);
    final profile = ref.watch(profileProvider);
    final wh      = ref.watch(selectedWarehouseProvider) ?? '--';

    final firstName = profile?.maybeWhen(
      data: (p) => (p.fullName ?? '').trim().split(' ').last,
      orElse: () => null,
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Greeting ────────────────────────────────────────────────────
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      firstName != null ? '${_greeting()}, $firstName!' : _greeting(),
                      style: GoogleFonts.dmSans(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                        letterSpacing: -0.5,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Warehouse $wh  ·  ${_todayLabel()}',
                      style: GoogleFonts.dmSans(fontSize: 13, color: AppColors.textSecondary),
                    ),
                  ],
                ),
              ),
              OutlinedButton.icon(
                onPressed: () => context.go('/documents'),
                icon: const Icon(Icons.list_alt_rounded, size: 15),
                label: const Text('Tất cả chứng từ'),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: () => context.go('/documents/new/IN'),
                icon: const Icon(Icons.add_rounded, size: 15),
                label: const Text('Tạo chứng từ'),
              ),
            ],
          ),

          const SizedBox(height: 24),

          // ── KPI grid ────────────────────────────────────────────────────
          counts.when(
            data: (c) => _KpiGrid(
              children: [
                KpiCard(
                  title: 'NHÁP',
                  value: '${c['DRAFT'] ?? 0}',
                  icon: Icons.edit_note_rounded,
                  color: AppColors.statusDraft,
                  subtitle: 'Chờ hoàn thiện',
                  onTap: () => context.go('/documents?status=DRAFT'),
                ),
                KpiCard(
                  title: 'CHỜ DUYỆT',
                  value: '${c['SUBMITTED'] ?? 0}',
                  icon: Icons.pending_actions_rounded,
                  color: AppColors.statusSubmitted,
                  subtitle: 'Cần xử lý ngay',
                  onTap: () => context.go('/documents?status=SUBMITTED'),
                ),
                KpiCard(
                  title: 'ĐÃ DUYỆT',
                  value: '${c['APPROVED'] ?? 0}',
                  icon: Icons.task_alt_rounded,
                  color: AppColors.statusApproved,
                  subtitle: 'Sẵn sàng POST',
                  onTap: () => context.go('/documents?status=APPROVED'),
                ),
                KpiCard(
                  title: 'ĐÃ POSTED',
                  value: '${c['POSTED'] ?? 0}',
                  icon: Icons.inventory_2_rounded,
                  color: AppColors.statusPosted,
                  subtitle: 'Hoàn thành',
                  onTap: () => context.go('/documents?status=POSTED'),
                ),
              ],
            ),
            loading: () => const _KpiSkeleton(),
            error:   (e, _) => _ErrorBanner(message: e.toString()),
          ),

          const SizedBox(height: 20),

          // ── Quick actions ───────────────────────────────────────────────
          Text(
            'Thao tác nhanh',
            style: GoogleFonts.dmSans(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary,
              letterSpacing: 0.3,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              _QuickAction(icon: Icons.arrow_downward_rounded, label: 'Nhập kho (IN)',   color: AppColors.statusApproved, onTap: () => context.go('/documents/new/IN')),
              _QuickAction(icon: Icons.arrow_upward_rounded,   label: 'Xuất kho (OUT)',  color: AppColors.statusSubmitted, onTap: () => context.go('/documents/new/OUT')),
              _QuickAction(icon: Icons.swap_horiz_rounded,     label: 'Điều chuyển (TRF)', color: AppColors.amber,          onTap: () => context.go('/documents/new/TRF')),
              _QuickAction(icon: Icons.inventory_rounded,      label: 'Xem tồn kho',    color: AppColors.indigo,          onTap: () => context.go('/inventory')),
              _QuickAction(icon: Icons.local_shipping_rounded, label: 'Vận chuyển',      color: AppColors.blue,            onTap: () => context.go('/transport')),
            ],
          ),

          const SizedBox(height: 20),

          // ── System info ─────────────────────────────────────────────────
          _InfoBanner(
            icon: Icons.shield_outlined,
            title: 'Online-first · Supabase RLS',
            body: 'Thao tác trực tiếp qua Supabase. Offline: chỉ xem cache. POST là server-side RPC đảm bảo toàn vẹn tồn kho.',
          ),
        ],
      ),
    );
  }

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Chào buổi sáng';
    if (h < 18) return 'Chào buổi chiều';
    return 'Chào buổi tối';
  }

  String _todayLabel() {
    final now = DateTime.now();
    const days = ['CN', 'T2', 'T3', 'T4', 'T5', 'T6', 'T7'];
    return '${days[now.weekday % 7]} ${now.day}/${now.month}/${now.year}';
  }
}

// ── KPI responsive grid ───────────────────────────────────────────────────────

class _KpiGrid extends StatelessWidget {
  final List<Widget> children;
  const _KpiGrid({required this.children});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final cols  = c.maxWidth > 900 ? 4 : c.maxWidth > 580 ? 2 : 1;
      final width = (c.maxWidth - (cols - 1) * 14) / cols;
      return Wrap(
        spacing: 14,
        runSpacing: 14,
        children: children.map((w) => SizedBox(width: width, child: w)).toList(),
      );
    });
  }
}

// ── Skeleton loader ───────────────────────────────────────────────────────────

class _KpiSkeleton extends StatefulWidget {
  const _KpiSkeleton();
  @override State<_KpiSkeleton> createState() => _KpiSkeletonState();
}

class _KpiSkeletonState extends State<_KpiSkeleton> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _shimmer;

  @override
  void initState() {
    super.initState();
    _ctrl    = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..repeat(reverse: true);
    _shimmer = Tween<double>(begin: 0.5, end: 1.0).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _shimmer,
      builder: (_, __) => Wrap(
        spacing: 14, runSpacing: 14,
        children: List.generate(4, (_) => Container(
          width: 220, height: 88,
          decoration: BoxDecoration(
            color: AppColors.border.withOpacity(_shimmer.value),
            borderRadius: BorderRadius.circular(12),
          ),
        )),
      ),
    );
  }
}

// ── Quick action chip ─────────────────────────────────────────────────────────

class _QuickAction extends StatefulWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  const _QuickAction({required this.icon, required this.label, required this.color, required this.onTap});

  @override
  State<_QuickAction> createState() => _QuickActionState();
}

class _QuickActionState extends State<_QuickAction> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit:  (_) => setState(() => _hovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 130),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            color: _hovered ? widget.color.withOpacity(0.08) : AppColors.surface,
            border: Border.all(color: _hovered ? widget.color.withOpacity(0.4) : AppColors.border),
            borderRadius: BorderRadius.circular(9),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(widget.icon, size: 15, color: _hovered ? widget.color : AppColors.textSecondary),
              const SizedBox(width: 7),
              Text(
                widget.label,
                style: GoogleFonts.dmSans(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: _hovered ? widget.color : AppColors.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Banners ───────────────────────────────────────────────────────────────────

class _ErrorBanner extends StatelessWidget {
  final String message;
  const _ErrorBanner({required this.message});

  @override
  Widget build(BuildContext context) => _Banner(
    icon: Icons.error_outline_rounded,
    color: AppColors.red,
    title: 'Không thể tải dữ liệu',
    body: message,
  );
}

class _InfoBanner extends StatelessWidget {
  final IconData icon;
  final String title;
  final String body;
  const _InfoBanner({required this.icon, required this.title, required this.body});

  @override
  Widget build(BuildContext context) => _Banner(icon: icon, color: AppColors.blue, title: title, body: body);
}

class _Banner extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String body;
  const _Banner({required this.icon, required this.color, required this.title, required this.body});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      decoration: BoxDecoration(
        color: color.withOpacity(0.04),
        border: Border.all(color: color.withOpacity(0.18)),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 17),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: GoogleFonts.dmSans(fontSize: 12.5, fontWeight: FontWeight.w600, color: color)),
                const SizedBox(height: 2),
                Text(body, style: GoogleFonts.dmSans(fontSize: 12, color: AppColors.textSecondary, height: 1.5)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
