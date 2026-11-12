import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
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
import 'package:kiko/features/search/lead_filter.dart';
import 'package:kiko/features/search/lead_filter_sheet.dart';
import 'package:kiko/l10n/app_localizations.dart';

AppDatabase _openTestDb() => AppDatabase(openInMemoryDatabase());

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late LeadsRepository leadsRepo;
  final outputDir = Directory(
    '/home/bereket/.gemini/antigravity-cli/brain/4f0dab6c-ee61-466c-be34-0717f17c0bd4/screenshots',
  );

  setUp(() async {
    db = _openTestDb();
    leadsRepo = LeadsRepository(db);
    if (!outputDir.existsSync()) {
      outputDir.createSync(recursive: true);
    }
  });

  tearDown(() async {
    await db.close();
  });

  Future<void> captureWidget({
    required WidgetTester tester,
    required GlobalKey key,
    required String filename,
  }) async {
    await tester.runAsync(() async {
      final boundary = key.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return;
      final image = await boundary.toImage(pixelRatio: 2.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return;
      final file = File('${outputDir.path}/$filename');
      await file.writeAsBytes(byteData.buffer.asUint8List());
    });
  }

  testWidgets('Capture Phase 3 screenshots: Leads tab light, dark, and status sheet', (tester) async {
    tester.view.physicalSize = const Size(411 * 2, 891 * 2);
    tester.view.devicePixelRatio = 2.0;

    await leadsRepo.createLead(
      name: 'Bethlehem Tilahun',
      businessType: 'SoleRebels Footwear',
      status: LeadStatus.interested.dbValue,
      notes: 'Requested product catalog and international shipping rates to Nairobi.',
      phones: [
        (e164: '+251911445566', label: 'Mobile', isPrimary: true),
        (e164: '+251922334455', label: 'Office', isPrimary: false),
      ],
    );

    await leadsRepo.createLead(
      name: 'Dawit Mengistu & Sons PLC',
      businessType: 'Wholesale & Logistics',
      status: LeadStatus.newLead.dbValue,
      notes: 'Initial contact made during Addis Trade Fair 2026.',
      phones: [(e164: '+251933778899', label: 'Mobile', isPrimary: true)],
    );

    await leadsRepo.createLead(
      name: 'Sara Worku',
      businessType: 'Design Studio',
      status: LeadStatus.won.dbValue,
      notes: 'Contract signed for annual marketing campaign and print collateral.',
      phones: [
        (e164: '+251944112233', label: 'Mobile', isPrimary: true),
        (e164: '+251955667788', label: 'Studio', isPrimary: false),
        (e164: '+251966998877', label: 'Finance', isPrimary: false),
      ],
    );

    GoRouter createRouter() => GoRouter(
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
                      builder: (context, state) => const LeadsListScreen(),
                    ),
                  ],
                ),
                StatefulShellBranch(
                  routes: [
                    GoRoute(
                      path: '/calls',
                      builder: (context, state) => const Scaffold(body: Text('Calls')),
                    ),
                  ],
                ),
                StatefulShellBranch(
                  routes: [
                    GoRoute(
                      path: '/plans',
                      builder: (context, state) => const Scaffold(body: Text('Plans')),
                    ),
                  ],
                ),
                StatefulShellBranch(
                  routes: [
                    GoRoute(
                      path: '/settings',
                      builder: (context, state) => const Scaffold(body: Text('Settings')),
                    ),
                  ],
                ),
              ],
            ),
          ],
        );

    // 1. Light Mode Leads Screen
    final lightKey = GlobalKey();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          leadsRepositoryProvider.overrideWithValue(leadsRepo),
        ],
        child: RepaintBoundary(
          key: lightKey,
          child: MaterialApp.router(
            debugShowCheckedModeBanner: false,
            theme: AppTheme.light,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            routerConfig: createRouter(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await captureWidget(tester: tester, key: lightKey, filename: '01_leads_screen_light.png');

    // 2. Dark Mode Leads Screen
    final darkKey = GlobalKey();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          leadsRepositoryProvider.overrideWithValue(leadsRepo),
        ],
        child: RepaintBoundary(
          key: darkKey,
          child: MaterialApp.router(
            debugShowCheckedModeBanner: false,
            theme: AppTheme.dark,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            routerConfig: createRouter(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await captureWidget(tester: tester, key: darkKey, filename: '02_leads_screen_dark.png');

    // 3. Status Picker Sheet
    final statusKey = GlobalKey();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          leadsRepositoryProvider.overrideWithValue(leadsRepo),
        ],
        child: RepaintBoundary(
          key: statusKey,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: AppTheme.light,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const Scaffold(
              body: Center(
                child: AppStatusPickerSheet(currentStatus: LeadStatus.newLead),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await captureWidget(tester: tester, key: statusKey, filename: '03_status_picker_sheet.png');

    // 4. Advanced Filter Sheet
    final filterKey = GlobalKey();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          leadsRepositoryProvider.overrideWithValue(leadsRepo),
        ],
        child: RepaintBoundary(
          key: filterKey,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: AppTheme.light,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: Center(
                child: LeadFilterSheet(initial: const LeadFilter()),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await captureWidget(tester: tester, key: filterKey, filename: '04_lead_filter_sheet.png');

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  });
}
