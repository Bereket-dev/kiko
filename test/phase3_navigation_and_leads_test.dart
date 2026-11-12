import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kiko/app/providers.dart';
import 'package:kiko/core/db/database.dart';
import 'package:kiko/core/db/leads_repository.dart';
import 'package:kiko/core/models/lead_status.dart';
import 'package:kiko/core/theme/app_theme.dart';
import 'package:kiko/features/home/main_shell_screen.dart';
import 'package:kiko/features/leads/leads_list_screen.dart';
import 'package:kiko/l10n/app_localizations.dart';
import 'package:go_router/go_router.dart';

AppDatabase _openTestDb() => AppDatabase(openInMemoryDatabase());

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late LeadsRepository leadsRepo;

  setUp(() async {
    db = _openTestDb();
    leadsRepo = LeadsRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  Widget buildTestApp({required Widget child}) {
    return ProviderScope(
      overrides: [
        leadsRepositoryProvider.overrideWithValue(leadsRepo),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: child,
      ),
    );
  }

  group('Phase 3 — Navigation Shell Tests', () {
    testWidgets('Renders all 4 navigation destinations', (tester) async {
      final router = GoRouter(
        initialLocation: '/',
        routes: [
          StatefulShellRoute.indexedStack(
            builder: (context, state, navigationShell) {
              return MainShellScreen(navigationShell: navigationShell);
            },
            branches: [
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: '/',
                    builder: (context, state) => const Scaffold(body: Text('Leads Tab Content')),
                  ),
                ],
              ),
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: '/recent-calls',
                    builder: (context, state) => const Scaffold(body: Text('Calls Tab Content')),
                  ),
                ],
              ),
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: '/plans',
                    builder: (context, state) => const Scaffold(body: Text('Plans Tab Content')),
                  ),
                ],
              ),
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: '/settings',
                    builder: (context, state) => const Scaffold(body: Text('Settings Tab Content')),
                  ),
                ],
              ),
            ],
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp.router(
          theme: AppTheme.light,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: router,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Leads Tab Content'), findsOneWidget);
      expect(find.text('Leads'), findsOneWidget);
      expect(find.text('Recent Calls'), findsOneWidget);
      expect(find.text('Call Plan'), findsOneWidget);
      expect(find.text('Settings'), findsOneWidget);

      // Tap on Calls destination
      await tester.tap(find.text('Recent Calls'));
      await tester.pumpAndSettle();
      expect(find.text('Calls Tab Content'), findsOneWidget);

      // Tap on Plans destination
      await tester.tap(find.text('Call Plan'));
      await tester.pumpAndSettle();
      expect(find.text('Plans Tab Content'), findsOneWidget);

      // Tap on Settings destination
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      expect(find.text('Settings Tab Content'), findsOneWidget);
    });
  });

  group('Phase 3 — Leads List and Swipe-to-Delete Undo Tests', () {
    testWidgets('Empty leads list shows AppEmptyState', (tester) async {
      await tester.pumpWidget(buildTestApp(child: const LeadsListScreen()));
      await tester.pumpAndSettle();

      expect(find.text('No leads yet'), findsOneWidget);
      expect(find.text('Add Lead'), findsWidgets);

      // Clean up widget tree and advance timers to flush Drift's stream debounce Timer.run
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 50));
    });

    testWidgets('Swipe-to-delete shows Undo SnackBar and allows restoration', (tester) async {
      // Create a test lead
      await leadsRepo.createLead(
        name: 'Abebe Bikila',
        businessType: 'Retail',
        status: LeadStatus.newLead.dbValue,
        phones: [(e164: '+251911223344', label: 'Mobile', isPrimary: true)],
      );

      await tester.pumpWidget(buildTestApp(child: const LeadsListScreen()));
      // Let stream emit initial leads
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();

      expect(find.text('Abebe Bikila'), findsOneWidget);

      // Swipe left (endToStart) to trigger delete
      await tester.drag(find.text('Abebe Bikila'), const Offset(-500.0, 0.0));
      await tester.pumpAndSettle();

      // Verify the Undo SnackBar appears
      expect(find.text('Deleted "Abebe Bikila"'), findsOneWidget);
      expect(find.text('Undo'), findsOneWidget);

      // Tap Undo
      await tester.tap(find.text('Undo'));
      await tester.pump();
      // Advance past SnackBar duration (5 seconds) so no pending timers remain
      await tester.pump(const Duration(seconds: 6));

      // Lead is restored in repository
      final allAfterUndo = await leadsRepo.searchLeads('Abebe');
      expect(allAfterUndo.isNotEmpty, isTrue);
      expect(allAfterUndo.first.name, 'Abebe Bikila');

      // Clean up widget tree and advance timers to flush Drift's stream debounce Timer.run
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 50));
    });
  });
}
