import 'package:supabase_flutter/supabase_flutter.dart';
import '../storage/local_db.dart';

/// Minimal, safe sync manager stub.
/// The current repository contains offline-first boxes but did not include the sync implementation.
/// This implementation is intentionally conservative: it only exposes hooks the UI expects.
class SupabaseSyncManager {
  SupabaseSyncManager({required this.local, required this.client, required this.warehouseCode});

  final LocalDb local;
  final SupabaseClient client;
  final String warehouseCode;

  /// Call periodically or from a "Sync" button.
  Future<void> syncNow() async {
    // TODO: implement bidirectional sync for core WMS tables.
    // Keeping stub to avoid breaking the app; reconcile module uses Edge Functions instead.
    return;
  }
}
