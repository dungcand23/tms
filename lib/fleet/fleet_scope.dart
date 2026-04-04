import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' hide ChangeNotifierProvider, Provider;
import 'package:provider/provider.dart';

import 'fleet_config.dart' show FleetConfig;
import 'theme/fleet_theme.dart';
import 'b2b/b2b_notifier.dart';
import 'b2b/repositories/b2b_container.dart';
import 'services/analytics_service.dart';
import 'state/app_notifier.dart';

/// Wraps Fleet App screens with the Provider context they expect.
///
/// This lets Fleet's ChangeNotifier-based widgets live inside WMS Pro's
/// Riverpod tree. Both state systems are independent and do not conflict.
///
/// Usage:
///   FleetScope(child: HomeScreen())
class FleetScope extends ConsumerStatefulWidget {
  final Widget child;
  const FleetScope({super.key, required this.child});

  @override
  ConsumerState<FleetScope> createState() => _FleetScopeState();
}

class _FleetScopeState extends ConsumerState<FleetScope> {
  late final B2BContainer _b2b;
  late final AppNotifier _appNotifier;
  late final B2BNotifier _b2bNotifier;

  @override
  void initState() {
    super.initState();
    _b2b         = B2BContainer.create();
    _appNotifier = AppNotifier();
    _b2bNotifier = B2BNotifier(_b2b);

    // Fire-and-forget analytics — safe to ignore errors here.
    AnalyticsService.init().then((_) {
      AnalyticsService.track('fleet_module_opened', {
        'backend_mode': FleetConfig.b2bBackendMode,
      });
    });
  }

  @override
  void dispose() {
    _appNotifier.dispose();
    _b2bNotifier.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<AppNotifier>.value(value: _appNotifier),
        Provider<B2BContainer>.value(value: _b2b),
        ChangeNotifierProvider<B2BNotifier>.value(value: _b2bNotifier),
      ],
      // Apply Fleet's own theme so Fleet screens keep their Google Maps aesthetic.
      child: Theme(data: FleetTheme.lightTheme, child: widget.child),
    );
  }
}
