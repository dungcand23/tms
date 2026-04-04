import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive/hive.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/cache/cache_boxes.dart';
import '../../core/providers.dart';
import '../../core/ui/app_feedback.dart';

class SettingsPage extends ConsumerStatefulWidget {
  final bool autoLoginGoogle;
  const SettingsPage({super.key, this.autoLoginGoogle = false});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  bool _autoTriggered = false;
  String? _error;
  bool _loading = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final session = ref.read(sessionProvider);
    if (!_autoTriggered && widget.autoLoginGoogle && session == null) {
      _autoTriggered = true;
      Future.microtask(() => _signInWithGoogle());
    }
  }

  Future<void> _signInWithGoogle() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await ref.read(supabaseProvider).auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: kIsWeb
            ? '${Uri.base.origin}/'
            : 'io.supabase.flutter://login-callback/',
      );
    } catch (e) {
      setState(() => _error = presentError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _signOut() async {
    await ref.read(supabaseProvider).auth.signOut();
    final prefs = await ref.read(prefsProvider.future);
    await prefs.remove('selected_warehouse');
    ref.read(selectedWarehouseProvider.notifier).state = null;
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    final wh = ref.watch(selectedWarehouseProvider) ?? '--';
    final profileAsync = session == null ? null : ref.watch(profileProvider);
    final roleAsync = session == null ? null : ref.watch(currentRoleProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Settings', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
        const SizedBox(height: 10),

        // Auth card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.person_outline),
                    const SizedBox(width: 8),
                    Text(
                      session == null ? 'Chưa đăng nhập' : 'Đã đăng nhập',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                if (session == null) ...[
                  const Text(
                    'Đăng nhập Google để dùng dữ liệu thật (Supabase Auth + RLS).',
                    style: TextStyle(color: Colors.black54),
                  ),
                  const SizedBox(height: 10),
                  FilledButton.icon(
                    onPressed: _loading ? null : _signInWithGoogle,
                    icon: const Icon(Icons.login),
                    label: Text(_loading ? 'Đang mở Google…' : 'Đăng nhập Google'),
                  ),
                ] else ...[
                  Text('Warehouse: $wh'),
                  const SizedBox(height: 6),
                  if (profileAsync != null)
                    profileAsync.when(
                      data: (p) => Text('User: ${p.fullName ?? p.userId}'),
                      loading: () => const Text('Loading profile…'),
                      error: (e, _) => Text('Profile error: $e',
                          style: const TextStyle(color: Colors.red)),
                    ),
                  if (roleAsync != null)
                    roleAsync.when(
                      data: (r) => Text('Role: $r'),
                      loading: () => const Text('Loading role…'),
                      error: (e, _) => Text('Role error: $e',
                          style: const TextStyle(color: Colors.red)),
                    ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () async {
                          final prefs = await ref.read(prefsProvider.future);
                          await prefs.remove('selected_warehouse');
                          ref.read(selectedWarehouseProvider.notifier).state = null;
                        },
                        icon: const Icon(Icons.warehouse_outlined),
                        label: const Text('Đổi kho'),
                      ),
                      FilledButton.icon(
                        onPressed: _signOut,
                        icon: const Icon(Icons.logout),
                        label: const Text('Đăng xuất'),
                      ),
                    ],
                  ),
                ],

                if (_error != null) ...[
                  const SizedBox(height: 10),
                  Text(_error!, style: const TextStyle(color: Colors.red)),
                ],
              ],
            ),
          ),
        ),

        const SizedBox(height: 12),

        // Cache tools
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Offline cache', style: TextStyle(fontWeight: FontWeight.w900)),
                const SizedBox(height: 6),
                const Text(
                  'Offline chỉ xem cache. Mọi thao tác tạo/duyệt/post cần online + login.',
                  style: TextStyle(color: Colors.black54),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () async {
                    await Future.wait([
                      Hive.box<String>(CacheBoxes.documents).clear(),
                      Hive.box<String>(CacheBoxes.balances).clear(),
                      Hive.box<String>(CacheBoxes.ledger).clear(),
                      Hive.box<String>(CacheBoxes.skus).clear(),
                      Hive.box<String>(CacheBoxes.locations).clear(),
                      Hive.box<String>(CacheBoxes.audit).clear(),
                      Hive.box<String>(CacheBoxes.tasks).clear(),
                    ]);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Đã xoá cache')),
                      );
                    }
                  },
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Xoá cache'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
