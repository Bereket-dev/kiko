import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../features/calls/recent_calls_screen.dart';
import '../features/calls/unregistered_call_screen.dart';
import '../features/cloud/backup_screen.dart';
import '../features/cloud/devices_screen.dart';
import '../features/cloud/onboarding_screen.dart';
import '../features/home/main_shell_screen.dart';
import '../features/importexport/export_screen.dart';
import '../features/importexport/import_wizard_screen.dart';
import '../features/leads/add_edit_lead_screen.dart';
import '../features/leads/lead_detail_screen.dart';
import '../features/leads/leads_list_screen.dart';
import '../features/leads/merge_lead_screen.dart';
import '../features/leads/paste_preview_screen.dart';
import '../features/reminders/call_plan_screen.dart';
import '../features/reminders/create_call_plan_screen.dart';
import '../features/reminders/plans_hub_screen.dart';
import '../features/search/lead_filter.dart';
import '../features/search/search_screen.dart';
import '../features/security/pin_setup_screen.dart';
import '../features/settings/permissions_wizard_screen.dart';
import '../features/settings/settings_screen.dart';

/// A [GlobalKey] for the app's root Navigator.
///
/// Used by [KikoApp] to push first-launch PIN setup screen and overlays.
final appNavigatorKey = GlobalKey<NavigatorState>();

// ─────────────────────────────────────────────────────────────────────────────
// MergeRouteArgs — typed extras for /leads/merge
// ─────────────────────────────────────────────────────────────────────────────

class MergeRouteArgs {
  const MergeRouteArgs({
    required this.screen,
  });

  /// Pre-built MergeLeadScreen instance passed via GoRouter extra.
  final MergeLeadScreen screen;
}

// ─────────────────────────────────────────────────────────────────────────────
// App Router
// ─────────────────────────────────────────────────────────────────────────────

final appRouter = GoRouter(
  initialLocation: '/',
  debugLogDiagnostics: false,
  navigatorKey: appNavigatorKey,
  routes: [
    // ── Main Shell with Bottom Navigation Bar ───────────────────────────────
    StatefulShellRoute.indexedStack(
      builder: (context, state, navigationShell) {
        return MainShellScreen(navigationShell: navigationShell);
      },
      branches: [
        // Tab 0: Leads List
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/',
              builder: (context, state) => const LeadsListScreen(),
            ),
          ],
        ),

        // Tab 1: Recent Calls
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/recent-calls',
              builder: (context, state) => const RecentCallsScreen(),
            ),
          ],
        ),

        // Tab 2: Call Plans & Reminders
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/plans',
              builder: (context, state) => const PlansHubScreen(),
            ),
          ],
        ),

        // Tab 3: Settings
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/settings',
              builder: (context, state) => const SettingsScreen(),
            ),
          ],
        ),
      ],
    ),

    // ── Fullscreen Sub-routes (parentNavigatorKey: appNavigatorKey) ──────────
    GoRoute(
      path: '/leads/add',
      parentNavigatorKey: appNavigatorKey,
      builder: (_, state) {
        final phone = state.uri.queryParameters['phone'];
        final name = state.uri.queryParameters['name'];
        return AddEditLeadScreen(
          prefillPhone: phone,
          prefillName: name,
        );
      },
    ),
    GoRoute(
      path: '/recent-calls/unregistered',
      parentNavigatorKey: appNavigatorKey,
      builder: (_, state) {
        final phone = state.uri.queryParameters['phone'] ?? '';
        final name = state.uri.queryParameters['name'];
        return UnregisteredCallScreen(
          phone: phone,
          commonName: name,
        );
      },
    ),
    GoRoute(
      path: '/leads/paste',
      parentNavigatorKey: appNavigatorKey,
      builder: (context, state) => const PastePreviewScreen(),
    ),
    GoRoute(
      path: '/leads/merge',
      parentNavigatorKey: appNavigatorKey,
      builder: (_, state) {
        final args = state.extra as MergeRouteArgs?;
        if (args == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Merge Lead')),
            body: const Center(child: Text('Missing merge data.')),
          );
        }
        return args.screen;
      },
    ),
    GoRoute(
      path: '/leads/:id',
      parentNavigatorKey: appNavigatorKey,
      builder: (_, state) {
        final id = state.pathParameters['id']!;
        return LeadDetailScreen(leadId: id);
      },
      routes: [
        GoRoute(
          path: 'edit',
          parentNavigatorKey: appNavigatorKey,
          builder: (_, state) {
            final id = state.pathParameters['id']!;
            return AddEditLeadScreen(editLeadId: id);
          },
        ),
      ],
    ),
    GoRoute(
      path: '/permissions-wizard',
      parentNavigatorKey: appNavigatorKey,
      builder: (_, _) => const PermissionsWizardScreen(),
    ),
    GoRoute(
      path: '/call-plan/new',
      parentNavigatorKey: appNavigatorKey,
      builder: (_, _) => const CreateCallPlanScreen(),
    ),
    GoRoute(
      path: '/call-plan/:scheduleId',
      parentNavigatorKey: appNavigatorKey,
      builder: (_, state) {
        final scheduleId = state.pathParameters['scheduleId']!;
        return CallPlanScreen(scheduleId: scheduleId);
      },
    ),
    // Redirect /call-plans to /plans
    GoRoute(
      path: '/call-plans',
      redirect: (_, _) => '/plans',
    ),
    GoRoute(
      path: '/search',
      parentNavigatorKey: appNavigatorKey,
      builder: (_, _) => const SearchScreen(),
    ),
    GoRoute(
      path: '/export',
      parentNavigatorKey: appNavigatorKey,
      builder: (_, state) {
        final filter = state.extra as LeadFilter?;
        return ExportScreen(activeFilter: filter);
      },
    ),
    GoRoute(
      path: '/import',
      parentNavigatorKey: appNavigatorKey,
      builder: (_, _) => const ImportWizardScreen(),
    ),
    GoRoute(
      path: '/pin-setup',
      parentNavigatorKey: appNavigatorKey,
      builder: (_, state) {
        final isChanging = state.uri.queryParameters['mode'] == 'change';
        return PinSetupScreen(
          isChanging: isChanging,
          onComplete: () {},
          allowSkip: !isChanging,
        );
      },
    ),
    GoRoute(
      path: '/onboarding',
      parentNavigatorKey: appNavigatorKey,
      builder: (context, _) => OnboardingScreen(
        // Called after end-of-frame deferral in _DoneStep._finish.
        onComplete: () => context.go('/'),
      ),
    ),
    GoRoute(
      path: '/devices',
      parentNavigatorKey: appNavigatorKey,
      builder: (_, _) => const DevicesScreen(),
    ),
    GoRoute(
      path: '/backup',
      parentNavigatorKey: appNavigatorKey,
      builder: (_, _) => const BackupScreen(),
    ),
  ],
  errorBuilder: (_, state) => Scaffold(
    appBar: AppBar(title: const Text('Not Found')),
    body: Center(child: Text('Route not found: ${state.uri}')),
  ),
);
