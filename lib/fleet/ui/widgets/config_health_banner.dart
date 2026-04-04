import 'package:flutter/material.dart';

import '../../fleet_config.dart';

class ConfigHealthBanner extends StatelessWidget {
  final EdgeInsetsGeometry margin;

  const ConfigHealthBanner({
    super.key,
    this.margin = const EdgeInsets.all(12),
  });

  @override
  Widget build(BuildContext context) {
    final issues = FleetConfig.blockingIssues;
    if (issues.isEmpty) return const SizedBox.shrink();

    final theme = Theme.of(context);

    return Container(
      margin: margin,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFFCE8E6),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFD93025).withOpacity(0.35)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 16,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.error_outline, color: Color(0xFFD93025)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Cấu hình chưa hoàn chỉnh',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF202124),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  issues.join('\n'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    height: 1.35,
                    color: const Color(0xFF3C4043),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  FleetConfig.runtimeConfigSummary,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: const Color(0xFF5F6368),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

