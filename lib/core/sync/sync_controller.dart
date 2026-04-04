import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers.dart';

class SyncStatus {
  final bool isSyncing;
  final String? lastSyncIso;
  final String? lastError;

  const SyncStatus({required this.isSyncing, this.lastSyncIso, this.lastError});

  SyncStatus copyWith({bool? isSyncing, String? lastSyncIso, String? lastError}) {
    return SyncStatus(
      isSyncing: isSyncing ?? this.isSyncing,
      lastSyncIso: lastSyncIso ?? this.lastSyncIso,
      lastError: lastError,
    );
  }
}

class SyncController extends StateNotifier<SyncStatus> {
  SyncController(this.ref) : super(const SyncStatus(isSyncing: false));

  final Ref ref;

  Future<void> runOnce() async {
    final mgr = ref.read(syncManagerProvider);
    if (mgr == null) return;

    state = state.copyWith(isSyncing: true, lastError: null);
    try {
      await mgr.syncNow();
      state = state.copyWith(isSyncing: false, lastSyncIso: DateTime.now().toIso8601String(), lastError: null);
    } catch (e) {
      state = state.copyWith(isSyncing: false, lastError: e.toString());
    }
  }
}

final syncStatusProvider = StateNotifierProvider<SyncController, SyncStatus>((ref) => SyncController(ref));
