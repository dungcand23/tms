import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'models/user.dart';
import 'storage/local_db.dart';
import 'supabase/wms_api.dart';
import 'supabase/wms_profile.dart';

final supabaseProvider = Provider<SupabaseClient>((ref) => Supabase.instance.client);

final authStateProvider = StreamProvider<AuthState>((ref) {
  final client = ref.watch(supabaseProvider);
  return client.auth.onAuthStateChange;
});

final sessionProvider = Provider<Session?>((ref) {
  // Recompute when auth state changes so routing/UI can react immediately.
  ref.watch(authStateProvider);
  return ref.watch(supabaseProvider).auth.currentSession;
});

bool _isOnline(List<ConnectivityResult> results) {
  // connectivity_plus 7 returns a list (e.g. [wifi], [mobile], or [none]).
  return !(results.length == 1 && results.first == ConnectivityResult.none);
}

final isOnlineProvider = StreamProvider<bool>((ref) async* {
  final connectivity = Connectivity();
  // Emit initial
  final initial = await connectivity.checkConnectivity();
  yield _isOnline(initial);

  await for (final results in connectivity.onConnectivityChanged) {
    yield _isOnline(results);
  }
});

final prefsProvider = FutureProvider<SharedPreferences>((ref) async {
  return SharedPreferences.getInstance();
});

final selectedWarehouseProvider = StateProvider<String?>((ref) => null);


final currentRoleProvider = FutureProvider<String>((ref) async {
  final api = ref.watch(wmsApiProvider);
  return api.currentRole();
});

final profileProvider = FutureProvider<WmsProfile>((ref) async {
  final api = ref.watch(wmsApiProvider);
  return api.getMyProfile();
});

final allowedWarehousesProvider = FutureProvider<List<String>>((ref) async {
  final api = ref.watch(wmsApiProvider);
  return api.allowedWarehouses();
});

final wmsApiProvider = Provider<WmsApi>((ref) {
  final client = ref.watch(supabaseProvider);
  return WmsApi(client);
});

/// Loads saved selected warehouse from SharedPreferences into [selectedWarehouseProvider].
final bootstrapWarehouseProvider = FutureProvider<void>((ref) async {
  final prefs = await ref.watch(prefsProvider.future);
  final saved = prefs.getString('selected_warehouse');
  ref.read(selectedWarehouseProvider.notifier).state = saved;
});

Future<void> persistSelectedWarehouse(WidgetRef ref, String wh) async {
  ref.read(selectedWarehouseProvider.notifier).state = wh;
  final prefs = await ref.read(prefsProvider.future);
  await prefs.setString('selected_warehouse', wh);
}

/// LocalDb provider - must be overridden in main() via ProviderScope overrides.
final localDbProvider = Provider<LocalDb>((ref) {
  throw StateError('localDbProvider not initialized. Override it in ProviderScope.');
});

/// Current logged-in user mapped to AppUser (null if not authenticated).
final currentUserProvider = Provider<AppUser?>((ref) {
  ref.watch(authStateProvider);
  final user = ref.watch(supabaseProvider).auth.currentUser;
  if (user == null) return null;
  return AppUser(id: user.id, name: user.email ?? user.id, role: 'Staff');
});

/// Alias for selectedWarehouseProvider for use in features.
final warehouseProvider = Provider<String?>((ref) {
  return ref.watch(selectedWarehouseProvider);
});

/// Sync manager placeholder - returns null (no sync manager implemented).
final syncManagerProvider = Provider<dynamic>((ref) => null);
