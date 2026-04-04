import '../../fleet_config.dart';
import 'auth_repository.dart';
import 'route_repository.dart';
import 'routing_repository.dart';
import 'here_routing_repository.dart';
import 'session_store.dart';
import 'share_repository.dart';
import 'team_repository.dart';
import 'local/local_auth_repository.dart';
import 'local/local_route_repository.dart';
import 'local/local_session_store.dart';
import 'local/local_share_repository.dart';
import 'local/local_team_repository.dart';
import 'remote/wms_auth_repository.dart';
import 'remote/wms_route_repository.dart';
import 'remote/wms_share_repository.dart';
import 'remote/wms_team_repository.dart';

/// Dependency injection container for all B2B repositories.
///
/// Provides a single place to swap between local (demo) and WMS (production)
/// implementations. Add new repository interfaces here as features grow.
class B2BContainer {
  final AuthRepository auth;
  final SessionStore session;
  final TeamRepository teams;
  final RouteRepository routes;
  final ShareRepository share;
  final RoutingRepository routing;

  const B2BContainer({
    required this.auth,
    required this.session,
    required this.teams,
    required this.routes,
    required this.share,
    required this.routing,
  });

  factory B2BContainer.create() {
    // Routing repo is always HERE-backed for now.
    // Future: could swap for offline/mock implementation.
    const routing = HereRoutingRepository();

    if (FleetConfig.useWmsBackend) {
      final auth = WmsAuthRepository();
      return B2BContainer(
        auth: auth,
        session: const LocalSessionStore(),
        teams: WmsTeamRepository(auth: auth),
        routes: WmsRouteRepository(auth: auth),
        share: WmsShareRepository(auth: auth),
        routing: routing,
      );
    }

    return const B2BContainer(
      auth: LocalAuthRepository(),
      session: LocalSessionStore(),
      teams: LocalTeamRepository(),
      routes: LocalRouteRepository(),
      share: LocalShareRepository(),
      routing: routing,
    );
  }
}

