import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/auth/login_gate_page.dart';
import '../features/warehouse/warehouse_select_page.dart';
import '../features/dashboard/dashboard_page.dart';
import '../features/documents/documents_list_page.dart';
import '../features/documents/document_editor_page.dart';
import '../features/inventory/inventory_page.dart';
import '../features/ledger/ledger_page.dart';
import '../features/master/master_page.dart';
import '../features/tasks/tasks_page.dart';
import '../features/audit/audit_page.dart';
import '../features/settings/settings_page.dart';
import '../features/transport/transport_page.dart';
import '../features/transport/trip_detail_page.dart';
import '../features/billing/billing_page.dart';
import '../features/billing/billing_import_wizard_page.dart';
import '../features/billing/billing_detail_page.dart';
import '../features/invoices/invoices_page.dart';
import '../features/invoices/invoice_import_page.dart';
import '../features/invoices/invoice_detail_page.dart';
import '../ui/shell/app_shell.dart';
import '../features/transport/fleet_map_page.dart';
import 'providers.dart';

final routerProvider = Provider<GoRouter>((ref) {
  // Refresh router on auth changes + warehouse selection changes.
  final authListenable = GoRouterRefreshStream(ref.watch(supabaseProvider).auth.onAuthStateChange);
  // notifyListeners() is a protected member of ChangeNotifier; expose a safe public trigger.
  ref.listen<String?>(selectedWarehouseProvider, (prev, next) {
    authListenable.refresh();
  });

  return GoRouter(
    initialLocation: '/dashboard',
    refreshListenable: authListenable,
    redirect: (context, state) {
      // No forced login — all routes are accessible without authentication.
      // Only redirect away from /login and /warehouse if already logged in.
      final session = ref.read(sessionProvider);
      final goingToLogin = state.matchedLocation == '/login';
      final goingToWarehouse = state.matchedLocation == '/warehouse';
      if (session != null && (goingToLogin || goingToWarehouse)) {
        return '/dashboard';
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/login',
        builder: (context, state) => const LoginGatePage(),
      ),
      GoRoute(
        path: '/warehouse',
        builder: (context, state) => const WarehouseSelectPage(),
      ),
      ShellRoute(
        builder: (context, state, child) => AppShell(child: child),
        routes: [
          GoRoute(path: '/dashboard', builder: (_, __) => const DashboardPage()),
          GoRoute(
            path: '/documents',
            builder: (_, state) => DocumentsListPage(initialStatus: state.uri.queryParameters['status']),
          ),
          GoRoute(
            path: '/documents/new/:type',
            builder: (_, state) => DocumentEditorPage.newDoc(docType: state.pathParameters['type'] ?? 'IN'),
          ),
          GoRoute(
            path: '/documents/:id',
            builder: (_, state) => DocumentEditorPage(docId: state.pathParameters['id']!),
          ),
          GoRoute(
            path: '/inventory',
            builder: (_, state) => InventoryPage(
              initialSku: state.uri.queryParameters['sku'],
              initialLoc: state.uri.queryParameters['loc'],
            ),
          ),
          GoRoute(path: '/ledger', builder: (_, __) => const LedgerPage()),
          GoRoute(path: '/master', builder: (_, __) => const MasterPage()),
          GoRoute(path: '/tasks', builder: (_, __) => const TasksPage()),
          GoRoute(path: '/audit', builder: (_, __) => const AuditPage()),
          GoRoute(
            path: '/billing',
            builder: (_, __) => const BillingPage(),
            routes: [
              GoRoute(path: 'import', builder: (_, __) => const BillingImportWizardPage()),
              GoRoute(
                path: ':id',
                builder: (_, state) => BillingDetailPage(importId: state.pathParameters['id']!),
              ),
            ],
          ),
          GoRoute(
            path: '/transport',
            builder: (_, __) => const TransportPage(),
            routes: [
              GoRoute(
                path: 'trip/:id',
                builder: (_, state) => TripDetailPage(tripId: state.pathParameters['id']!),
              ),
            ],
          ),
          GoRoute(path: '/fleet', builder: (_, __) => const FleetMapPage()),
          GoRoute(
            path: '/invoices',
            builder: (_, __) => const InvoicesPage(),
            routes: [
              GoRoute(path: 'new', builder: (_, __) => const InvoiceImportPage()),
              GoRoute(
                path: ':id',
                builder: (_, state) => InvoiceDetailPage(invoiceId: state.pathParameters['id']!),
              ),
            ],
          ),
          GoRoute(
            path: '/settings',
            builder: (_, state) => SettingsPage(autoLoginGoogle: state.uri.queryParameters['autoLogin'] == 'google'),
          ),
        ],
      ),
    ],
  );
});

class GoRouterRefreshStream extends ChangeNotifier {
  GoRouterRefreshStream(Stream<dynamic> stream) {
    _subscription = stream.asBroadcastStream().listen((_) => notifyListeners());
  }
  late final StreamSubscription<dynamic> _subscription;

  void refresh() => notifyListeners();

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }
}
