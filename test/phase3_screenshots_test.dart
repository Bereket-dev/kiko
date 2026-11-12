import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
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

Future<void> _loadRealFonts() async {
  // 1. Noto Sans Ethiopic
  final fontLoaderEthiopic = FontLoader('NotoSansEthiopic');
  for (final path in [
    'assets/fonts/NotoSansEthiopic-Regular.ttf',
    'assets/fonts/NotoSansEthiopic-Medium.ttf',
    'assets/fonts/NotoSansEthiopic-Bold.ttf',
  ]) {
    final file = File(path);
    if (file.existsSync()) {
      fontLoaderEthiopic.addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())));
    }
  }
  await fontLoaderEthiopic.load();

  // 2. MaterialIcons
  final iconFile = File('/home/bereket/develop/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (iconFile.existsSync()) {
    final fontLoaderIcons = FontLoader('MaterialIcons');
    fontLoaderIcons.addFont(Future.value(ByteData.sublistView(iconFile.readAsBytesSync())));
    await fontLoaderIcons.load();
  }

  // 3. Roboto
  final robotoFile = File('/home/bereket/develop/flutter/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf');
  if (robotoFile.existsSync()) {
    final fontLoaderRoboto = FontLoader('Roboto');
    fontLoaderRoboto.addFont(Future.value(ByteData.sublistView(robotoFile.readAsBytesSync())));
    await fontLoaderRoboto.load();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late LeadsRepository leadsRepo;
  final outputDirs = [
    Directory('/home/bereket/.gemini/antigravity-cli/brain/6388e6f0-58ff-4929-ade1-a5c84942d5fd/screenshots'),
    Directory('/home/bereket/.gemini/antigravity-cli/brain/4f0dab6c-ee61-466c-be34-0717f17c0bd4/screenshots'),
  ];

  setUpAll(() async {
    await _loadRealFonts();
  });

  setUp(() async {
    db = _openTestDb();
    leadsRepo = LeadsRepository(db);
    for (final dir in outputDirs) {
      if (!dir.existsSync()) {
        dir.createSync(recursive: true);
      }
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
      final bytes = byteData.buffer.asUint8List();
      for (final dir in outputDirs) {
        final file = File('${dir.path}/$filename');
        await file.writeAsBytes(bytes);
      }
    });
  }

  testWidgets('Capture Phase 3 screenshots with real fonts (Noto Sans Ethiopic)', (tester) async {
    tester.view.physicalSize = const Size(411 * 2, 891 * 2);
    tester.view.devicePixelRatio = 2.0;

    await leadsRepo.createLead(
      name: 'ቤተልሔም ጥላሁን (Bethlehem Tilahun)',
      businessType: 'SoleRebels Footwear',
      status: LeadStatus.interested.dbValue,
      notes: 'የናይሮቢ ምርት ካታሎግ እና ዓለም አቀፍ የመላኪያ ዋጋዎች ተጠይቀዋል።',
      phones: [
        (e164: '+251911445566', label: 'ሞባይል', isPrimary: true),
        (e164: '+251922334455', label: 'ቢሮ', isPrimary: false),
      ],
    );

    await leadsRepo.createLead(
      name: 'ዳዊት መንግስቱ እና ልጆቹ (Dawit Mengistu & Sons PLC)',
      businessType: 'Wholesale & Logistics',
      status: LeadStatus.newLead.dbValue,
      notes: 'በአዲስ አበባ የንግድ ትርኢት 2026 የተጀመረ የመጀመሪያ ግንኙነት።',
      phones: [(e164: '+251933778899', label: 'ሞባይል', isPrimary: true)],
    );

    await leadsRepo.createLead(
      name: 'ሳራ ወርቁ (Sara Worku)',
      businessType: 'Design Studio',
      status: LeadStatus.won.dbValue,
      notes: 'ለዓመታዊ የግብይት ዘመቻ እና የህትመት ስራዎች ውል ተፈርሟል።',
      phones: [
        (e164: '+251944112233', label: 'ሞባይል', isPrimary: true),
        (e164: '+251955667788', label: 'ስቱዲዮ', isPrimary: false),
        (e164: '+251966998877', label: 'ፋይናንስ', isPrimary: false),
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

    // 1. Light Mode Leads Screen (Amharic + English)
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
            locale: const Locale('am'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            routerConfig: createRouter(),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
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
            locale: const Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            routerConfig: createRouter(),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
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
