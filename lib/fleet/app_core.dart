/// Barrel export — re-exports all public symbols from the restructured lib.
///
/// Existing code that does `import 'app_core.dart'` will continue to work.
/// New code should import individual files directly for clarity.
///
/// This file can be removed once all imports are migrated to specific paths.
library app_core;

// Models
export 'models/fuel_model.dart';
export 'models/stop_model.dart';
export 'models/truck_option_model.dart';
export 'models/vehicle_model.dart';
export 'models/saved_route_model.dart';

// Theme
export 'theme/fleet_theme.dart';

// Utils
export 'utils/format_utils.dart';
export 'utils/polyline_utils.dart';

// Services
export 'services/api_exceptions.dart';
export 'services/analytics_service.dart';
export 'services/storage_utils.dart';
export 'services/location_service.dart';
export 'services/nearby_service.dart';
export 'services/search_service.dart';
export 'services/waypoints_sequence_service.dart';
export 'services/routing_service.dart';

// State
export 'state/app_state.dart';
export 'state/app_notifier.dart';

// B2B models
export 'b2b/models/b2b_role.dart';
export 'b2b/models/user_profile_model.dart';
export 'b2b/models/team_model.dart';
export 'b2b/models/team_member_model.dart';
export 'b2b/models/team_route_model.dart';
export 'b2b/models/route_share_payload.dart';

// B2B repositories (interfaces)
export 'b2b/repositories/auth_repository.dart';
export 'b2b/repositories/route_repository.dart';
export 'b2b/repositories/routing_repository.dart';
export 'b2b/repositories/session_store.dart';
export 'b2b/repositories/share_repository.dart';
export 'b2b/repositories/team_repository.dart';
export 'b2b/repositories/b2b_container.dart';

// B2B notifier
export 'b2b/b2b_notifier.dart';

// B2B utils
export 'b2b/utils/share_utils.dart';

// App root

