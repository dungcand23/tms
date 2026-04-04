import '../../models/stop_model.dart';
import '../../models/vehicle_model.dart';
import '../../models/truck_option_model.dart';
import '../../services/routing_service.dart';
import '../../services/waypoints_sequence_service.dart';
import '../repositories/routing_repository.dart';

/// Concrete [RoutingRepository] backed by HERE Maps APIs.
///
/// Delegates to [RoutingService] (Routing v8) and
/// [WaypointsSequenceService] (Waypoints Sequence v8).
class HereRoutingRepository implements RoutingRepository {
  const HereRoutingRepository();

  @override
  Future<List<StopModel>> optimizeStopOrder({
    required List<StopModel> stops,
    required VehicleModel vehicle,
    required TruckOptionModel truck,
    bool trafficEnabled = false,
    String improveFor = 'time',
  }) {
    return WaypointsSequenceService.optimizeStops(
      stops: stops,
      vehicle: vehicle,
      truck: truck,
      trafficEnabled: trafficEnabled,
      improveFor: improveFor,
    );
  }

  @override
  Future<RoutingResult?> buildRoute({
    required List<StopModel> stops,
    required VehicleModel vehicle,
    required TruckOptionModel truck,
    bool trafficEnabled = false,
  }) {
    return RoutingService.buildRoute(
      stops: stops,
      vehicle: vehicle,
      truck: truck,
      trafficEnabled: trafficEnabled,
    );
  }

  @override
  Future<PlannedRoute?> optimizeAndRoute({
    required List<StopModel> stops,
    required VehicleModel vehicle,
    required TruckOptionModel truck,
    bool trafficEnabled = false,
  }) async {
    var usedStops = List<StopModel>.from(stops);
    bool wasReordered = false;

    // Optimize order for 3+ stops
    if (usedStops.length >= 3) {
      final optimized = await optimizeStopOrder(
        stops: usedStops,
        vehicle: vehicle,
        truck: truck,
        trafficEnabled: trafficEnabled,
      );
      if (optimized.length == usedStops.length) {
        final before = usedStops.map((e) => '${e.name}|${e.lat}|${e.lng}').toList();
        final after = optimized.map((e) => '${e.name}|${e.lat}|${e.lng}').toList();
        wasReordered = before.join('||') != after.join('||');
        usedStops = optimized;
      }
    }

    // Build route with (possibly reordered) stops
    final result = await buildRoute(
      stops: usedStops,
      vehicle: vehicle,
      truck: truck,
      trafficEnabled: trafficEnabled,
    );

    if (result == null) return null;

    return PlannedRoute(
      optimizedStops: usedStops,
      routingResult: result,
      wasReordered: wasReordered,
    );
  }
}
