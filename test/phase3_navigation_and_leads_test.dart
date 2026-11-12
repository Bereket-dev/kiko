import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:kiko/app/providers.dart';
import 'package:kiko/core/db/database.dart';
import 'package:kiko/core/db/leads_repository.dart';
import 'package:kiko/core/models/lead_status.dart';
import 'package:kiko/core/theme/app_theme.dart';
import 'package:kiko/core/widgets/app_status_pill.dart';
import 'package:kiko/features/home/main_shell_screen.dart';
import 'package:kiko/features/leads/leads_list_screen.dart';
import 'package:kiko/l10n/app_localizations.dart';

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

  Widget buildTestApp({
    required Widget child,
    Locale locale = const Locale('en'),
    ThemeData? theme,
  }) {
    return ProviderScope(
      overrides: [
        leadsRepositoryProvider.overrideWithValue(leadsRepo),
      ],
      child: MaterialApp(
        theme: theme ?? AppTheme.light,
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: child,
      ),
    );
  }

  group('Phase 3 — Navigation Shell Tests', () {
    testWidgets('Renders all 4 navigation destinations and switches tabs', (tester) async {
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
      expect(find.text('Plans & Reminders'), findsOneWidget);
      expect(find.text('Settings'), findsOneWidget);

      // Tap on Calls destination
      await tester.tap(find.text('Recent Calls'));
      await tester.pumpAndSettle();
      expect(find.text('Calls Tab Content'), findsOneWidget);

      // Tap on Plans destination
      await tester.tap(find.text('Plans & Reminders'));
      await tester.pumpAndSettle();
      expect(find.text('Plans Tab Content'), findsOneWidget);

      // Tap on Settings destination
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      expect(find.text('Settings Tab Content'), findsOneWidget);
    });
  });

  group('Phase 3 — Leads List, Search Bar, and Status Picker Tests', () {
    testWidgets('Empty leads list shows AppEmptyState with Add and Paste actions', (tester) async {
      await tester.pumpWidget(buildTestApp(child: const LeadsListScreen()));
      await tester.pumpAndSettle();

      expect(find.text('No leads yet'), findsOneWidget);
      expect(find.text('Add Lead'), findsWidgets);
      expect(find.text('Paste Lead'), findsWidgets);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 50));
    });

    testWidgets('Renders persistent search bar, filter chips, and bento card with +N badge and note', (tester) async {
      // Create lead with multiple phones and notes
      await leadsRepo.createLead(
        name: 'Sara Tesfaye',
        businessType: 'Consulting',
        status: LeadStatus.newLead.dbValue,
        notes: 'Follow up about contract details on Monday morning.',
        phones: [
          (e164: '+251911223344', label: 'Primary', isPrimary: true),
          (e164: '+251922334455', label: 'Office', isPrimary: false),
          (e164: '+251933445566', label: 'Home', isPrimary: false),
        ],
      );

      await tester.pumpWidget(buildTestApp(child: const LeadsListScreen()));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();

      // Lead card content
      expect(find.text('Sara Tesfaye'), findsOneWidget);
      expect(find.text('+251911223344'), findsOneWidget);
      expect(find.text('+2'), findsOneWidget); // +2 extra phones badge
      expect(find.text('Consulting'), findsWidgets);
      expect(find.text('Follow up about contract details on Monday morning.'), findsOneWidget);
      expect(find.text('New'), findsWidgets); // Status pill and filter chip

      // Persistent search bar is visible
      expect(find.byType(TextField), findsOneWidget);

      // Type search query that matches
      await tester.enterText(find.byType(TextField), 'Sara');
      await tester.pumpAndSettle();
      expect(find.text('Sara Tesfaye'), findsOneWidget);

      // Type search query that does not match -> Designed empty state for search
      await tester.enterText(find.byType(TextField), 'NonExistentPerson');
      await tester.pumpAndSettle();
      expect(find.text('No matching leads'), findsOneWidget);
      expect(find.text('Clear search & filters'), findsOneWidget);

      // Tap clear search & filters
      await tester.tap(find.text('Clear search & filters'));
      await tester.pumpAndSettle();
      expect(find.text('Sara Tesfaye'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 50));
    });

    testWidgets('Tapping status pill opens AppStatusPickerSheet and updates lead status', (tester) async {
      final lead = await leadsRepo.createLead(
        name: 'Dawit Mengistu',
        businessType: 'Retail',
        status: LeadStatus.newLead.dbValue,
        phones: [(e164: '+251911889900', label: 'Mobile', isPrimary: true)],
      );

      await tester.pumpWidget(buildTestApp(child: const LeadsListScreen()));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();

      // Tap status pill on the card
      await tester.tap(find.byType(AppStatusPill).first);
      await tester.pumpAndSettle();

      // Status picker bottom sheet is open with the 6 fixed statuses
      expect(find.text('Change Status'), findsOneWidget);
      for (final s in LeadStatus.values) {
        expect(find.text(s.label), findsWidgets);
      }

      // Tap 'Won' status
      await tester.tap(find.text('Won'));
      await tester.pumpAndSettle();

      // Check lead status updated in DB
      final updated = await leadsRepo.getLeadById(lead.id);
      expect(updated?.status, LeadStatus.won.dbValue);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 50));
    });

    testWidgets('Swipe-to-delete shows Undo SnackBar and allows restoration', (tester) async {
      await leadsRepo.createLead(
        name: 'Abebe Bikila',
        businessType: 'Retail',
        status: LeadStatus.newLead.dbValue,
        phones: [(e164: '+251911223344', label: 'Mobile', isPrimary: true)],
      );

      await tester.pumpWidget(buildTestApp(child: const LeadsListScreen()));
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
      await tester.pump(const Duration(seconds: 6));

      // Lead is restored in repository
      final allAfterUndo = await leadsRepo.searchLeads('Abebe');
      expect(allAfterUndo.isNotEmpty, isTrue);
      expect(allAfterUndo.first.name, 'Abebe Bikila');

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 50));
    });
  });

  group('Phase 3 — Multi-Device, Text-Scale (1.0 - 2.0), 500+ Leads & Stress Tests', () {
    final deviceSizes = <String, Size>{
      'small_phone_320x568': const Size(320, 568),
      'standard_phone_411x891': const Size(411, 891),
      'tablet_800x1280': const Size(800, 1280),
    };

    final textScales = [1.0, 1.5, 2.0];

    testWidgets('Renders 500+ leads without lag and zero overflow', (tester) async {
      // Seed 500 leads
      for (var i = 1; i <= 500; i++) {
        await leadsRepo.createLead(
          name: 'Lead $i Long Organization and Trading Enterprise PLC',
          businessType: i % 2 == 0 ? 'Export Services' : 'Import Wholesaler',
          status: LeadStatus.values[i % LeadStatus.values.length].dbValue,
          notes: 'Important customer note for lead $i: Follow up with quotation and order delivery.',
          phones: [
            (e164: '+251911${(100000 + i).toString()}', label: 'Mobile', isPrimary: true),
            if (i % 3 == 0)
              (e164: '+251922${(200000 + i).toString()}', label: 'Office', isPrimary: false),
          ],
        );
      }

      for (final entry in deviceSizes.entries) {
        for (final scale in textScales) {
          tester.view.physicalSize = Size(entry.value.width, entry.value.height);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);

          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                leadsRepositoryProvider.overrideWithValue(leadsRepo),
              ],
              child: MaterialApp(
                theme: AppTheme.light,
                darkTheme: AppTheme.dark,
                locale: const Locale('am'), // Test in Amharic
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                home: MediaQuery(
                  data: MediaQueryData(
                    size: entry.value,
                    textScaler: TextScaler.linear(scale),
                  ),
                  child: const LeadsListScreen(),
                ),
              ),
            ),
          );

          await tester.pump();
          await tester.pump(const Duration(milliseconds: 100));
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull,
              reason: 'Zero overflow on ${entry.key} with textScale $scale in Amharic');

          // Scroll through 500 leads
          await tester.drag(find.byType(ListView).last, const Offset(0, -600));
          await tester.pump();
          expect(tester.takeException(), isNull);
        }
      }

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 50));
    });
  });
}
