import '../../models/stop_model.dart';
import '../../models/vehicle_model.dart';
import '../../models/truck_option_model.dart';
import '../../services/routing_service.dart';
import '../../services/api_exceptions.dart';

/// Contract for route planning operations.
///
/// Abstracts HERE Maps API calls so UI never touches HTTP directly.
/// Flow: UI → Notifier → RoutingRepository → RoutingService / WaypointsSequenceService.
abstract class RoutingRepository {
  /// Optimize stop order using TSP (Travelling Salesman Problem) solver.
  ///
  /// Returns reordered stops. If fewer than 3 stops, returns input unchanged.
  /// Throws [ApiException] on network or service errors.
  Future<List<StopModel>> optimizeStopOrder({
    required List<StopModel> stops,
    required VehicleModel vehicle,
    required TruckOptionModel truck,
    bool trafficEnabled = false,
    String improveFor = 'time',
  });

  /// Build a route through the given stops in order.
  ///
  /// Returns null if no route can be calculated (e.g., unreachable stops).
  /// Throws [ApiException] on network or service errors.
  Future<RoutingResult?> buildRoute({
    required List<StopModel> stops,
    required VehicleModel vehicle,
    required TruckOptionModel truck,
    bool trafficEnabled = false,
  });

  /// Convenience: optimize stop order then build route in one call.
  ///
  /// Returns a [PlannedRoute] with the optimized stops and routing result,
  /// or null if routing fails after optimization.
  Future<PlannedRoute?> optimizeAndRoute({
    required List<StopModel> stops,
    required VehicleModel vehicle,
    required TruckOptionModel truck,
    bool trafficEnabled = false,
  });
}

/// Result of a full plan-and-route operation.
class PlannedRoute {
  /// Stops in optimized order (may differ from input order).
  final List<StopModel> optimizedStops;

  /// Routing result with polylines, distance, duration.
  final RoutingResult routingResult;

  /// Whether stop order was changed by TSP optimization.
  final bool wasReordered;

  const PlannedRoute({
    required this.optimizedStops,
    required this.routingResult,
    required this.wasReordered,
  });
}
