import 'package:flutter/material.dart';

import '../../fleet_config.dart';

class ConfigDiagnosticsSheet extends StatelessWidget {
  const ConfigDiagnosticsSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final textTheme = theme.textTheme;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Trạng thái cấu hình', style: textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(
              'Bản này đã được tối ưu để mở lên chạy ngay. App vẫn ưu tiên cấu hình truyền qua env nếu bạn muốn đổi môi trường sau này.',
              style: textTheme.bodyMedium?.copyWith(color: Colors.black87),
            ),
            const SizedBox(height: 16),
            _ConfigRow(
              icon: Icons.key_rounded,
              title: 'HERE API key',
              value: FleetConfig.hasHereApiKey
                  ? 'Đã cấu hình • ${FleetConfig.maskSecret(FleetConfig.hereApiKey)}'
                  : 'Chưa cấu hình',
              subtitle: 'Nguồn: ${FleetConfig.hereKeySourceLabel}',
              ok: FleetConfig.hasHereApiKey,
            ),
            _ConfigRow(
              icon: Icons.language_rounded,
              title: 'APP_BASE_URL',
              value: FleetConfig.safeBaseUrl,
              subtitle: FleetConfig.hasConfiguredAppBaseUrl
                  ? 'Dùng để tạo share link cho tuyến.'
                  : 'Đang fallback về localhost.',
              ok: FleetConfig.hasConfiguredAppBaseUrl,
            ),
            _ConfigRow(
              icon: Icons.storage_rounded,
              title: 'Backend mode',
              value: FleetConfig.useWmsBackend ? 'wms' : 'local',
              subtitle: FleetConfig.useWmsBackend
                  ? (FleetConfig.hasConfiguredWmsBaseUrl
                        ? 'WMS: ${FleetConfig.safeWmsBaseUrl}'
                        : 'Bạn đang bật WMS nhưng chưa cấu hình WMS_BASE_URL.')
                  : 'Đang dùng local/offline-first để demo và pilot.',
              ok: !FleetConfig.useWmsBackend || FleetConfig.hasConfiguredWmsBaseUrl,
            ),
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFF5F7FA),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                'Mẹo chạy nhanh:\n'
                '• Android: flutter run\n'
                '• Web: flutter run -d chrome\n'
                '• Nếu muốn đổi key hoặc backend: dùng env.dev.json / --dart-define-from-file',
                style: textTheme.bodyMedium,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ConfigRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String value;
  final String subtitle;
  final bool ok;

  const _ConfigRow({
    required this.icon,
    required this.title,
    required this.value,
    required this.subtitle,
    required this.ok,
  });

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        color: Colors.white,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: ok ? const Color(0xFFE8F5E9) : const Color(0xFFFFEBEE),
            ),
            child: Icon(
              icon,
              size: 20,
              color: ok ? const Color(0xFF2E7D32) : const Color(0xFFC62828),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: textTheme.titleMedium),
                const SizedBox(height: 4),
                Text(value, style: textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: textTheme.bodySmall?.copyWith(color: Colors.black54),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

