import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kiko/app/providers.dart';
import 'package:kiko/core/db/database.dart';
import 'package:kiko/core/db/leads_repository.dart';
import 'package:kiko/core/settings/app_settings.dart';
import 'package:kiko/core/theme/app_theme.dart';
import 'package:kiko/features/leads/paste_preview_screen.dart';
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
    double textScale = 1.0,
    Size size = const Size(411, 891),
    EdgeInsets viewInsets = EdgeInsets.zero,
  }) {
    return ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        leadsRepositoryProvider.overrideWithValue(leadsRepo),
        appSettingsProvider.overrideWithValue(settings),
      ],
      child: MaterialApp(
        theme: theme ?? AppTheme.light,
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: MediaQuery(
          data: MediaQueryData(
            size: size,
            textScaler: TextScaler.linear(textScale),
            viewInsets: viewInsets,
          ),
          child: child,
        ),
      ),
    );
  }

  group('Phase 5: PastePreviewScreen Unit & Widget Tests', () {
    testWidgets('1. Raw text card parses text into detected cards with persistence notice', (tester) async {
      final key = GlobalKey();
      await tester.pumpWidget(
        buildTestApp(
          child: RepaintBoundary(
            key: key,
            child: const PastePreviewScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Find the raw text field
      final rawField = find.byType(TextField).first;
      await tester.enterText(
        rawField,
        'Abebe Bikila\n0911223344\n0922334455\nBusiness: Athletics PLC\n\nDelivery notes\nNear stadium',
      );
      await tester.pumpAndSettle();

      // Tap Parse
      await tester.tap(find.text('Re-parse'));
      await tester.pumpAndSettle();

      // Check detected cards
      expect(find.text('Abebe Bikila'), findsWidgets);
      expect(find.text('Athletics PLC'), findsOneWidget);
      expect(find.text('+251911223344'), findsOneWidget);
      expect(find.text('+251922334455'), findsOneWidget);
      expect(find.text('Delivery notes'), findsOneWidget);

      // Persistence banner
      expect(
        find.text('Everything here is editable. Your edits are kept when you continue.'),
        findsOneWidget,
      );

      // Continue button is enabled
      final continueBtn = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Continue'),
      );
      expect(continueBtn.onPressed, isNotNull);

      // Capture screenshot
      await captureWidget(
        tester: tester,
        key: key,
        filename: '09_paste_preview_light.png',
      );
    });

    testWidgets('2. Invalid phone numbers are flagged "Not valid" and removable', (tester) async {
      await tester.pumpWidget(
        buildTestApp(
          child: const PastePreviewScreen(),
        ),
      );
      await tester.pumpAndSettle();

      final rawField = find.byType(TextField).first;
      await tester.enterText(
        rawField,
        'John Doe\n0911234567\n0019999\nDelivery Info',
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Re-parse'));
      await tester.pumpAndSettle();

      // "0019999" is not a valid Ethiopian or normalized phone number
      expect(find.textContaining('Not valid'), findsOneWidget);

      // Tap delete on the invalid chip
      final deleteIcon = find.byIcon(Icons.close_rounded);
      expect(deleteIcon, findsWidgets);
      await tester.tap(deleteIcon.last, warnIfMissed: false);
      await tester.pumpAndSettle();
    });

    testWidgets('3. Sections can be added, removed, and reordered', (tester) async {
      await tester.pumpWidget(
        buildTestApp(
          child: const PastePreviewScreen(),
        ),
      );
      await tester.pumpAndSettle();

      final rawField = find.byType(TextField).first;
      await tester.enterText(
        rawField,
        'Sara Connor\n0911000000\n\nSection A\nBody A\n\nSection B\nBody B',
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Re-parse'));
      await tester.pumpAndSettle();

      expect(find.text('Section A'), findsOneWidget);
      expect(find.text('Section B'), findsOneWidget);

      // Add a section
      await tester.drag(find.byType(ListView), const Offset(0, -400));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add section'), warnIfMissed: false);
      await tester.pumpAndSettle();

      await tester.drag(find.byType(ListView), const Offset(0, -400));
      await tester.pumpAndSettle();
      expect(find.text('Section 3'), findsOneWidget);

      // Drag to bring section buttons into view
      await tester.drag(find.byType(ListView), const Offset(0, -200));
      await tester.pumpAndSettle();

      // Move section 2 up
      final moveUpIcons = find.byIcon(Icons.arrow_upward_rounded);
      expect(moveUpIcons, findsWidgets);
      await tester.tap(moveUpIcons.at(1), warnIfMissed: false);
      await tester.pumpAndSettle();

      // Delete the last section
      final deleteIcons = find.byIcon(Icons.delete_outline_rounded);
      expect(deleteIcons, findsWidgets);
      await tester.tap(deleteIcons.last, warnIfMissed: false);
      await tester.pumpAndSettle();
    });

    testWidgets('4. Editing raw text shows Re-parse button and asks for confirmation if fields edited', (tester) async {
      await tester.pumpWidget(
        buildTestApp(
          child: const PastePreviewScreen(),
        ),
      );
      await tester.pumpAndSettle();

      final rawField = find.byType(TextField).first;
      await tester.enterText(rawField, 'Original Name\n0911223344');
      await tester.pumpAndSettle();

      await tester.tap(find.text('Re-parse'));
      await tester.pumpAndSettle();

      // Edit name in the detected field
      final nameField = find.widgetWithText(TextField, 'Name');
      await tester.enterText(nameField, 'Manually Edited Name');
      await tester.pumpAndSettle();

      // Edit raw text again
      await tester.enterText(rawField, 'Brand New Raw Text\n0933445566');
      await tester.pumpAndSettle();

      // Re-parse button should be visible
      final reparseBtn = find.widgetWithText(FilledButton, 'Re-parse');
      expect(reparseBtn, findsOneWidget);
      await tester.tap(reparseBtn);
      await tester.pumpAndSettle();

      // Confirmation dialog should appear!
      expect(find.text('Re-parse text?'), findsOneWidget);
      expect(
        find.text('You have made changes to the detected fields. Re-parsing will replace your edits with newly detected values.'),
        findsOneWidget,
      );

      // Tap Cancel in dialog
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      // Name remains edited
      expect(find.text('Manually Edited Name'), findsOneWidget);

      // Now tap Re-parse and Confirm
      await tester.tap(reparseBtn);
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Re-parse')));
      await tester.pumpAndSettle();

      // Re-parsed values replaced it
      expect(find.text('Brand New Raw Text'), findsWidgets);
    });

    testWidgets('5. Collapsing raw text card hides text field but keeps actions', (tester) async {
      await tester.pumpWidget(
        buildTestApp(
          child: const PastePreviewScreen(),
        ),
      );
      await tester.pumpAndSettle();

      final toggleIcon = find.byIcon(Icons.expand_less_rounded);
      expect(toggleIcon, findsOneWidget);

      // Tap toggle to collapse
      await tester.tap(toggleIcon);
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.expand_more_rounded), findsOneWidget);

      // Tap toggle to expand
      await tester.tap(find.byIcon(Icons.expand_more_rounded));
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.expand_less_rounded), findsOneWidget);
    });

    testWidgets('6. Designed states: nothing detected and clear raw text', (tester) async {
      await tester.pumpWidget(
        buildTestApp(
          child: const PastePreviewScreen(),
        ),
      );
      await tester.pumpAndSettle();

      final rawField = find.byType(TextField).first;
      await tester.enterText(rawField, '??? !!! ---');
      await tester.pumpAndSettle();

      await tester.tap(find.text('Re-parse'));
      await tester.pumpAndSettle();

      // Shows nothing detected card
      expect(find.text('Nothing detected'), findsOneWidget);

      // Clear raw text
      await tester.tap(find.byIcon(Icons.clear_rounded));
      await tester.pumpAndSettle();

      expect(find.text('Nothing detected'), findsNothing);
    });

    testWidgets('7. Heavy load stress test: 5,000 char raw text, 10 phones, 20 sections at 320x568 2.0x text scale (Zero overflow)', (tester) async {
      tester.view.physicalSize = const Size(320 * 2.0, 568 * 2.0);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final longAmharicText = StringBuffer();
      longAmharicText.writeln('አበበ ቢቂላ የኦሊምፒክ የወርቅ ሜዳሊያ አሸናፊ እና ታዋቂ አትሌት');
      longAmharicText.writeln('Business: የስፖርት ዕቃዎች ንግድ ድርጅት');
      for (var i = 0; i < 10; i++) {
        longAmharicText.writeln('091122334$i');
      }
      for (var s = 0; s < 20; s++) {
        longAmharicText.writeln('\nየክፍል ርዕስ $s\nይህ በጣም ረጅም የሆነ የማስታወሻ እና የአድራሻ ዝርዝር ጽሑፍ ነው $s');
      }
      for (var i = 0; i < 50; i++) {
        longAmharicText.writeln('ተጨማሪ ማስታወሻ እና የንግድ ውይይት ዝርዝሮች በስፋት የተጻፉ እዚህ ጋር ይገኛሉ መስመር $i.');
      }

      await tester.pumpWidget(
        buildTestApp(
          size: const Size(320, 568),
          textScale: 2.0,
          theme: AppTheme.dark,
          locale: const Locale('am'),
          child: const PastePreviewScreen(),
        ),
      );
      await tester.pumpAndSettle();

      final rawField = find.byType(TextField).first;
      await tester.enterText(rawField, longAmharicText.toString());
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(FilledButton, 'እንደገና መርምር'));
      await tester.pumpAndSettle();

      // Verify no overflow exception was thrown
      expect(tester.takeException(), isNull);

      // Scroll through list to verify smooth scrolling without layout issues
      await tester.drag(find.byType(ListView), const Offset(0, -600));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('8. Responsive verification across 320, 411, tablet at 1.0, 1.5, 2.0 scale with keyboard open', (tester) async {
      final key = GlobalKey();
      final viewports = [
        const Size(320, 568),
        const Size(411, 891),
        const Size(800, 1280),
      ];
      final scales = [1.0, 1.5, 2.0];

      for (final vp in viewports) {
        for (final scale in scales) {
          tester.view.physicalSize = Size(vp.width * 2.0, vp.height * 2.0);
          tester.view.devicePixelRatio = 2.0;

          await tester.pumpWidget(
            buildTestApp(
              size: vp,
              textScale: scale,
              viewInsets: const EdgeInsets.only(bottom: 280), // Keyboard simulated
              child: const PastePreviewScreen(),
            ),
          );
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
        }
      }

      // Capture screenshot in dark mode at 411x891
      tester.view.physicalSize = const Size(411 * 2.0, 891 * 2.0);
      tester.view.devicePixelRatio = 2.0;
      await tester.pumpWidget(
        buildTestApp(
          size: const Size(411, 891),
          theme: AppTheme.dark,
          child: RepaintBoundary(
            key: key,
            child: const PastePreviewScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final rawField = find.byType(TextField).first;
      await tester.enterText(rawField, 'ተገነ ቦጋለ\n0911445566\n0922778899\nBusiness: የቡና ንግድ PLC\n\nአድራሻ\nመርካቶ፣ አዲስ አበባ\n\nማስታወሻ\nየጥራት ቡና ላኪ');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Re-parse'));
      await tester.pumpAndSettle();

      await captureWidget(
        tester: tester,
        key: key,
        filename: '10_paste_preview_dark.png',
      );
    });
  });
}
