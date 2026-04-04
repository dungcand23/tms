import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import 'transport_repo.dart';
import 'transport_models.dart';

final transportRepoProvider = Provider<TransportRepo>((ref) {
  final client = ref.watch(supabaseProvider);
  return TransportRepo(client);
});

final transportVehiclesProvider = FutureProvider.family<List<TransportVehicle>, String>((ref, warehouseCode) async {
  final repo = ref.watch(transportRepoProvider);
  return repo.listVehicles(warehouseCode: warehouseCode);
});

final transportDriversProvider = FutureProvider.family<List<TransportDriver>, String>((ref, warehouseCode) async {
  final repo = ref.watch(transportRepoProvider);
  return repo.listDrivers(warehouseCode: warehouseCode);
});

final transportTripsProvider = FutureProvider.family<List<TransportTrip>, String>((ref, warehouseCode) async {
  final repo = ref.watch(transportRepoProvider);
  return repo.listTrips(warehouseCode: warehouseCode);
});

final transportTripProvider = FutureProvider.family<TransportTrip, String>((ref, tripId) async {
  final repo = ref.watch(transportRepoProvider);
  return repo.getTrip(tripId);
});

final transportTripDocsProvider = FutureProvider.family<List<TransportTripDoc>, String>((ref, tripId) async {
  final repo = ref.watch(transportRepoProvider);
  return repo.listTripDocs(tripId);
});
