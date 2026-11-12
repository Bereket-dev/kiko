import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:kiko/app/providers.dart';
import 'package:kiko/core/db/call_events_repository.dart';
import 'package:kiko/core/db/database.dart';
import 'package:kiko/core/db/leads_repository.dart';
import 'package:kiko/core/db/reminders_repository.dart';
import 'package:kiko/core/models/lead_status.dart';
import 'package:kiko/core/settings/app_settings.dart';
import 'package:kiko/core/theme/app_theme.dart';
import 'package:kiko/core/widgets/app_status_pill.dart';
import 'package:kiko/features/leads/add_edit_lead_screen.dart';
import 'package:kiko/features/leads/lead_detail_screen.dart';
import 'package:kiko/features/leads/leads_list_screen.dart';
import 'package:kiko/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

AppDatabase _openTestDb() => AppDatabase(openInMemoryDatabase());

Future<void> _loadRealFonts() async {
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

  final iconFile = File('/home/bereket/develop/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (iconFile.existsSync()) {
    final fontLoaderIcons = FontLoader('MaterialIcons');
    fontLoaderIcons.addFont(Future.value(ByteData.sublistView(iconFile.readAsBytesSync())));
    await fontLoaderIcons.load();
  }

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
  late CallEventsRepository callEventsRepo;
  late RemindersRepository remindersRepo;
  late AppSettings settings;

  final outputDirs = [
    Directory('/home/bereket/.gemini/antigravity-cli/brain/6388e6f0-58ff-4929-ade1-a5c84942d5fd/screenshots'),
  ];

  setUpAll(() async {
    await _loadRealFonts();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    settings = AppSettings(prefs: prefs);
    db = _openTestDb();
    leadsRepo = LeadsRepository(db);
    callEventsRepo = CallEventsRepository(db);
    remindersRepo = RemindersRepository(db);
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

  Widget buildTestApp({
    required Widget child,
    ThemeData? theme,
    Locale locale = const Locale('en'),
  }) {
    return ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        leadsRepositoryProvider.overrideWithValue(leadsRepo),
        callEventsRepositoryProvider.overrideWithValue(callEventsRepo),
        remindersRepositoryProvider.overrideWithValue(remindersRepo),
        appSettingsProvider.overrideWithValue(settings),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: theme ?? AppTheme.light,
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: child,
      ),
    );
  }

  group('Follow-up 1 & 4 — Search Bar FTS and Card Overflow Menu', () {
    testWidgets('Search bar finds lead by phone number and section text', (tester) async {
      await leadsRepo.createLead(
        name: 'Tsegaye Gebremedhin',
        businessType: 'Publishing House',
        status: LeadStatus.contacted.dbValue,
        phones: [(e164: '+251911998877', label: 'Mobile', isPrimary: true)],
        sections: [(title: 'Shipping Details', body: 'Nairobi airfreight warehouse delivery')],
      );

      await tester.pumpWidget(buildTestApp(child: const LeadsListScreen()));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();

      expect(find.text('Tsegaye Gebremedhin'), findsOneWidget);

      // Search by phone number
      await tester.enterText(find.byType(TextField).first, '+251911998877');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pumpAndSettle();

      expect(find.text('Tsegaye Gebremedhin'), findsOneWidget);

      // Clear search
      await tester.tap(find.byTooltip('Clear search'));
      await tester.pumpAndSettle();

      // Search by section text
      await tester.enterText(find.byType(TextField).first, 'Nairobi');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pumpAndSettle();

      expect(find.text('Tsegaye Gebremedhin'), findsOneWidget);

      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 100));
    });

    testWidgets('Lead card has overflow popup menu with Call, Change status, Delete', (tester) async {
      await leadsRepo.createLead(
        name: 'Almaz Ayana',
        businessType: 'Athletics Club',
        status: LeadStatus.newLead.dbValue,
        phones: [(e164: '+251922114455', label: 'Mobile', isPrimary: true)],
      );

      await tester.pumpWidget(buildTestApp(child: const LeadsListScreen()));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();

      // Tap 3-dots overflow button on lead card
      expect(find.byTooltip('More actions'), findsOneWidget);
      await tester.tap(find.byTooltip('More actions'));
      await tester.pumpAndSettle();

      // Verify menu items
      expect(find.text('Call'), findsOneWidget);
      expect(find.text('Change status'), findsOneWidget);
      expect(find.text('Delete'), findsOneWidget);

      // Tap Change status
      await tester.tap(find.text('Change status'));
      await tester.pumpAndSettle();

      expect(find.text('Change Status'), findsOneWidget);
      await tester.tap(find.text('Won'));
      await tester.pumpAndSettle();

      final updated = await leadsRepo.searchLeads('Almaz');
      expect(updated.first.status, LeadStatus.won.dbValue);

      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 100));
    });
  });

  group('Phase 4 — Lead Detail Screen Tests', () {
    testWidgets('Lead Detail renders Bento cards, action hierarchy, and updates status inline', (tester) async {
      final lead = await leadsRepo.createLead(
        name: 'Bethlehem Tilahun',
        businessType: 'SoleRebels Footwear',
        status: LeadStatus.interested.dbValue,
        notes: 'High volume wholesale inquiry for Addis Ababa and regional export.',
        phones: [
          (e164: '+251911445566', label: 'Mobile', isPrimary: true),
          (e164: '+251922334455', label: 'Office', isPrimary: false),
        ],
        sections: [
          (title: 'Tax Information', body: 'TIN: 0012345678, VAT: 99887766'),
          (title: 'Warehouse Address', body: 'Bole Subcity, Woreda 03, House 1024'),
        ],
      );

      // Seed a call event with a linked recording
      final callEvent = await callEventsRepo.createCallEvent(
        leadId: lead.id,
        e164: '+251911445566',
        callType: 'OUTGOING',
        startedAtMs: DateTime.now().subtract(const Duration(hours: 2)).millisecondsSinceEpoch,
        durationSec: 135,
      );

      await callEventsRepo.attachRecording(
        callEventId: callEvent.id,
        uri: 'content://media/external/audio/media/1001',
        displayName: 'rec_20261112_soleRebels.m4a',
        durationMs: 135000,
        sizeBytes: 2450000,
      );

      await remindersRepo.createReminder(
        leadId: lead.id,
        dueAtMs: DateTime.now().add(const Duration(days: 2)).millisecondsSinceEpoch,
        notes: 'Follow up on wholesale order contract',
      );

      await tester.pumpWidget(buildTestApp(child: LeadDetailScreen(leadId: lead.id)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();

      // Header Bento Card
      expect(find.text('Bethlehem Tilahun'), findsWidgets);
      expect(find.text('SoleRebels Footwear'), findsOneWidget);
      expect(find.text('Interested'), findsOneWidget);

      // Primary Call button & Secondary Remind & Edit buttons
      expect(find.text('Call'), findsWidgets);
      expect(find.text('Remind'), findsOneWidget);
      expect(find.text('Edit'), findsOneWidget);

      // Phone Numbers Card with Primary Badge
      expect(find.text('+251911445566'), findsWidgets);
      expect(find.text('PRIMARY'), findsOneWidget);
      expect(find.text('+251922334455'), findsOneWidget);

      // Custom Sections as Cards with Titles
      await tester.scrollUntilVisible(find.text('Tax Information'), 150, scrollable: find.byType(Scrollable).first);
      expect(find.text('Tax Information'), findsOneWidget);
      expect(find.text('TIN: 0012345678, VAT: 99887766'), findsOneWidget);
      expect(find.text('Warehouse Address'), findsOneWidget);

      // Call History with Duration and Status
      await tester.scrollUntilVisible(find.text('Call History (1)'), 150, scrollable: find.byType(Scrollable).first);
      expect(find.text('Call History (1)'), findsOneWidget);
      expect(find.textContaining('2m 15s'), findsOneWidget);

      // Expandable Call Recording Player
      expect(find.text('rec_20261112_soleRebels.m4a'), findsOneWidget);
      expect(find.byTooltip('Expand player'), findsOneWidget);

      // Expand recording player
      await tester.tap(find.byTooltip('Expand player'));
      await tester.pumpAndSettle();

      // Seek slider and speed chips are visible
      expect(find.byType(Slider), findsOneWidget);
      expect(find.text('1.0x'), findsOneWidget);
      expect(find.text('1.5x'), findsOneWidget);

      // Tap 1.5x speed chip
      await tester.tap(find.text('1.5x'));
      await tester.pumpAndSettle();

      // Change status directly via Status Pill & AppStatusPickerSheet without navigating to Edit
      await tester.drag(find.byType(Scrollable).first, const Offset(0, 600));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(AppStatusPill).first);
      await tester.pumpAndSettle();

      expect(find.text('Change Status'), findsOneWidget);
      await tester.tap(find.text('Won'));
      await tester.pumpAndSettle();

      final updatedLead = await leadsRepo.getLeadById(lead.id);
      expect(updatedLead?.status, LeadStatus.won.dbValue);

      // Delete triggers confirmation dialog
      await tester.tap(find.byTooltip('Delete lead'));
      await tester.pumpAndSettle();

      expect(find.text('Delete Lead?'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      // Lead is still present
      final stillExists = await leadsRepo.getLeadById(lead.id);
      expect(stillExists, isNotNull);

      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 100));
    });

    testWidgets('Lead Detail multi-device and text-scale (1.0, 1.5, 2.0) zero overflow', (tester) async {
      final lead = await leadsRepo.createLead(
        name: 'W/ro Selamawit G/Medhin Very Long Name Enterprise Ethiopia PLC',
        businessType: 'Manufacturing, Textile, Industrial Garments and Export Trade Group',
        status: LeadStatus.followUp.dbValue,
        notes: 'Extended detailed notes on trade agreements, shipment manifests, and container scheduling for East Africa region.',
        phones: [
          (e164: '+251911000001', label: 'Primary Mobile', isPrimary: true),
          (e164: '+251922000002', label: 'Factory Dispatch', isPrimary: false),
          (e164: '+251933000003', label: 'Headquarters Reception', isPrimary: false),
          (e164: '+251944000004', label: 'Customer Relations', isPrimary: false),
        ],
        sections: [
          (title: 'Corporate Headquarters', body: 'Addis Ababa, Kirkos Subcity, Commercial Bank of Ethiopia Tower, 14th Floor'),
          (title: 'Production Facility', body: 'Hawassa Industrial Park, Shed 12B, Sidama Regional State'),
          (title: 'Customs & Port Agent', body: 'Modjo Dry Port Logistics Hub, Office Suite 44'),
        ],
      );

      final callEvent = await callEventsRepo.createCallEvent(
        leadId: lead.id,
        e164: '+251911000001',
        callType: 'INCOMING',
        startedAtMs: DateTime.now().millisecondsSinceEpoch,
        durationSec: 320,
      );

      await callEventsRepo.attachRecording(
        callEventId: callEvent.id,
        uri: 'content://media/external/audio/media/2002',
        displayName: 'long_call_recording_export_negotiation_2026.m4a',
        durationMs: 320000,
        sizeBytes: 5200000,
      );

      final deviceSizes = <String, Size>{
        'small_phone_320x568': const Size(320, 568),
        'standard_phone_411x891': const Size(411, 891),
        'tablet_800x1280': const Size(800, 1280),
      };

      for (final entry in deviceSizes.entries) {
        for (final scale in [1.0, 1.5, 2.0]) {
          tester.view.physicalSize = entry.value;
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);

          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                appDatabaseProvider.overrideWithValue(db),
                leadsRepositoryProvider.overrideWithValue(leadsRepo),
                callEventsRepositoryProvider.overrideWithValue(callEventsRepo),
                remindersRepositoryProvider.overrideWithValue(remindersRepo),
                appSettingsProvider.overrideWithValue(settings),
              ],
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: AppTheme.light,
                darkTheme: AppTheme.dark,
                locale: const Locale('am'), // Real Amharic strings
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                home: MediaQuery(
                  data: MediaQueryData(
                    size: entry.value,
                    textScaler: TextScaler.linear(scale),
                  ),
                  child: LeadDetailScreen(leadId: lead.id),
                ),
              ),
            ),
          );

          await tester.pump();
          await tester.pump(const Duration(milliseconds: 100));
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull,
              reason: 'Zero overflow on LeadDetail at ${entry.key} with textScale $scale');

          // Scroll through detail screen
          await tester.drag(find.byType(ListView), const Offset(0, -300));
          await tester.pump();
          expect(tester.takeException(), isNull);
        }
      }

      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 100));
    });
  });

  group('Phase 4 — Add/Edit Lead Screen Tests', () {
    testWidgets('Add/Edit Lead has sticky bottom save bar, inline sections, and survives 320dp', (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(buildTestApp(child: const AddEditLeadScreen()));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);

      // Verify Sticky Bottom Save Bar
      expect(find.text('Save Lead'), findsOneWidget);

      // Verify Phone Row: Primary chip and overflow popup menu
      expect(find.text('Primary Phone *'), findsOneWidget);
      expect(find.text('Primary'), findsOneWidget);
      expect(find.byTooltip('Phone options'), findsOneWidget);

      // Add second phone
      await tester.tap(find.text('Add Phone'));
      await tester.pumpAndSettle();

      expect(find.text('Phone 2'), findsOneWidget);

      // Make second phone primary via overflow menu
      await tester.tap(find.byTooltip('Phone options').last);
      await tester.pumpAndSettle();

      expect(find.text('Make primary'), findsOneWidget);
      await tester.tap(find.text('Make primary'));
      await tester.pumpAndSettle();

      // Verify Custom Section edited inline (NO nested dialogs)
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(find.text('Add Section'), findsOneWidget);
      await tester.tap(find.text('Add Section'));
      await tester.pumpAndSettle();

      // Scroll down to newly added Section Title field
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -200));
      await tester.pumpAndSettle();
      expect(find.text('Section Title'), findsOneWidget);
      expect(find.text('Content'), findsOneWidget);

      await tester.enterText(find.widgetWithText(TextFormField, 'Section Title').first, 'Tax TIN');
      await tester.enterText(find.widgetWithText(TextFormField, 'Content').first, 'TIN 123456789');
      await tester.pumpAndSettle();

      // Drag back up to top to enter Name and Primary Phone
      await tester.drag(find.byType(Scrollable).first, const Offset(0, 600));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextFormField, 'Name *'), 'Dawit Haile');
      await tester.enterText(find.widgetWithText(TextField, 'Primary Phone *'), '+251911223344');
      await tester.pumpAndSettle();

      // Tap Sticky Save Lead button (always fixed at bottom, above keyboard)
      expect(find.text('Save Lead'), findsOneWidget);
      await tester.tap(find.text('Save Lead'));
      await tester.pumpAndSettle();

      final saved = await leadsRepo.searchLeads('Dawit');
      expect(saved, isNotEmpty);
      expect(saved.first.name, 'Dawit Haile');

      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 100));
    });

    testWidgets('Warns about unsaved changes when leaving Add/Edit Lead', (tester) async {
      final router = GoRouter(
        initialLocation: '/',
        routes: [
          GoRoute(
            path: '/',
            builder: (context, _) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => context.push('/add'),
                  child: const Text('Go to Add'),
                ),
              ),
            ),
          ),
          GoRoute(path: '/add', builder: (_, _) => const AddEditLeadScreen()),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            leadsRepositoryProvider.overrideWithValue(leadsRepo),
            appSettingsProvider.overrideWithValue(settings),
          ],
          child: MaterialApp.router(
            theme: AppTheme.light,
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Navigate to /add
      await tester.tap(find.text('Go to Add'));
      await tester.pumpAndSettle();

      // Type some unsaved changes
      await tester.enterText(find.widgetWithText(TextFormField, 'Name *'), 'Draft Lead Unsaved');
      await tester.pumpAndSettle();

      // Tap AppBar back button
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();

      // Confirmation dialog is shown
      expect(find.text('Discard changes?'), findsOneWidget);
      expect(find.text('Keep Editing'), findsOneWidget);
      expect(find.text('Discard'), findsOneWidget);

      // Tap Keep Editing
      await tester.tap(find.text('Keep Editing'));
      await tester.pumpAndSettle();

      expect(find.text('Draft Lead Unsaved'), findsOneWidget);

      // Tap AppBar back button again and Discard
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();

      expect(find.text('Go to Add'), findsOneWidget);

      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 100));
    });
  });

  group('Capture Phase 4 Screenshots', () {
    testWidgets('Capture Lead Detail and Add/Edit Lead screenshots with real fonts', (tester) async {
      tester.view.physicalSize = const Size(411 * 2, 891 * 2);
      tester.view.devicePixelRatio = 2.0;

      final lead = await leadsRepo.createLead(
        name: 'ቤተልሔም ጥላሁን (Bethlehem Tilahun)',
        businessType: 'SoleRebels Footwear',
        status: LeadStatus.interested.dbValue,
        notes: 'የናይሮቢ ምርት ካታሎግ እና ዓለም አቀፍ የመላኪያ ዋጋዎች ተጠይቀዋል።',
        phones: [
          (e164: '+251911445566', label: 'ሞባይል', isPrimary: true),
          (e164: '+251922334455', label: 'ቢሮ', isPrimary: false),
        ],
        sections: [
          (title: 'የግብር መረጃ (Tax Info)', body: 'TIN: 0012345678, VAT: 99887766'),
          (title: 'የመጋዘን አድራሻ (Warehouse)', body: 'ቦሌ ክፍለ ከተማ፣ ወረዳ 03፣ የቤት ቁጥር 1024'),
        ],
      );

      final call = await callEventsRepo.createCallEvent(
        leadId: lead.id,
        e164: '+251911445566',
        callType: 'OUTGOING',
        startedAtMs: DateTime.now().subtract(const Duration(hours: 1)).millisecondsSinceEpoch,
        durationSec: 145,
      );

      await callEventsRepo.attachRecording(
        callEventId: call.id,
        uri: 'content://media/external/audio/media/3003',
        displayName: 'soleRebels_order_call.m4a',
        durationMs: 145000,
        sizeBytes: 2500000,
      );

      await remindersRepo.createReminder(
        leadId: lead.id,
        dueAtMs: DateTime.now().add(const Duration(days: 1)).millisecondsSinceEpoch,
        notes: 'የውል ስምምነት ዝርዝሮችን በድጋሚ መከታተል',
      );

      final overrides = [
        appDatabaseProvider.overrideWithValue(db),
        leadsRepositoryProvider.overrideWithValue(leadsRepo),
        callEventsRepositoryProvider.overrideWithValue(callEventsRepo),
        remindersRepositoryProvider.overrideWithValue(remindersRepo),
        appSettingsProvider.overrideWithValue(settings),
        businessTypesProvider.overrideWith((ref) => ['SoleRebels Footwear', 'Wholesale', 'Design Studio']),
      ];

      // 1. Lead Detail Light
      final detailLightKey = GlobalKey();
      await tester.pumpWidget(
        ProviderScope(
          overrides: overrides,
          child: RepaintBoundary(
            key: detailLightKey,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: AppTheme.light,
              locale: const Locale('am'),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: LeadDetailScreen(leadId: lead.id),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();

      // Expand recording player for screenshot
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -350));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Expand player'));
      await tester.pumpAndSettle();

      await captureWidget(tester: tester, key: detailLightKey, filename: '05_lead_detail_light.png');

      await tester.pumpWidget(const SizedBox());
      await tester.pump();

      // 2. Lead Detail Dark
      final detailDarkKey = GlobalKey();
      await tester.pumpWidget(
        ProviderScope(
          overrides: overrides,
          child: RepaintBoundary(
            key: detailDarkKey,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: AppTheme.dark,
              locale: const Locale('en'),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: LeadDetailScreen(leadId: lead.id),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();
      await captureWidget(tester: tester, key: detailDarkKey, filename: '06_lead_detail_dark.png');

      await tester.pumpWidget(const SizedBox());
      await tester.pump();

      // 3. Add/Edit Lead Screen Light (with Sticky Save bar & Primary phone)
      final addLightKey = GlobalKey();
      await tester.pumpWidget(
        ProviderScope(
          overrides: overrides,
          child: RepaintBoundary(
            key: addLightKey,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: AppTheme.light,
              locale: const Locale('am'),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: AddEditLeadScreen(editLeadId: lead.id),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pumpAndSettle();
      await captureWidget(tester: tester, key: addLightKey, filename: '07_add_edit_lead_light.png');

      await tester.pumpWidget(const SizedBox());
      await tester.pump();

      // 4. Add/Edit Lead Screen 320dp small screen
      tester.view.physicalSize = const Size(320 * 2, 568 * 2);
      final add320Key = GlobalKey();
      await tester.pumpWidget(
        ProviderScope(
          overrides: overrides,
          child: RepaintBoundary(
            key: add320Key,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: AppTheme.light,
              locale: const Locale('en'),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: AddEditLeadScreen(editLeadId: lead.id),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pumpAndSettle();
      await captureWidget(tester: tester, key: add320Key, filename: '08_add_edit_lead_320dp.png');

      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 100));
    });
  });
}
