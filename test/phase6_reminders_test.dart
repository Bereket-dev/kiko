import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kiko/app/providers.dart';
import 'package:kiko/core/db/database.dart';
import 'package:kiko/core/db/leads_repository.dart';
import 'package:kiko/core/settings/app_settings.dart';
import 'package:kiko/core/theme/app_theme.dart';
import 'package:kiko/core/widgets/app_card.dart';
import 'package:kiko/core/widgets/app_empty_state.dart';
import 'package:kiko/features/reminders/call_plan_screen.dart';
import 'package:kiko/features/reminders/create_call_plan_screen.dart';
import 'package:kiko/features/reminders/plans_hub_screen.dart';
import 'package:kiko/features/reminders/set_reminder_widget.dart';
import 'package:kiko/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late LeadsRepository leadsRepo;
  late AppSettings settings;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    settings = AppSettings(prefs: prefs);
    db = AppDatabase(openInMemoryDatabase());
    leadsRepo = LeadsRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  Widget buildTestApp({required Widget child}) {
    return ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        leadsRepositoryProvider.overrideWithValue(leadsRepo),
        appSettingsProvider.overrideWithValue(settings),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: child,
      ),
    );
  }

  group('Phase 6 — Reminders and Call Plans UI Tests', () {
    testWidgets('PlansHubScreen shows AppEmptyState when no plans exist',
        (tester) async {
      await tester.pumpWidget(buildTestApp(child: const PlansHubScreen()));
      await tester.pumpAndSettle();

      expect(find.byType(AppEmptyState), findsOneWidget);
      expect(find.text('No upcoming plans or reminders'), findsOneWidget);
      expect(find.text('Schedule Call Plan'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 50));
    });

    testWidgets(
        'CreateCallPlanScreen renders inputs and pickers with design tokens',
        (tester) async {
      await tester.pumpWidget(buildTestApp(child: const CreateCallPlanScreen()));
      await tester.pumpAndSettle();

      expect(find.text('New Call Plan'), findsOneWidget);
      expect(find.text('When'), findsOneWidget);
      expect(find.text('Date'), findsOneWidget);
      expect(find.text('Time'), findsOneWidget);
      expect(find.text('Leads (optional)'), findsOneWidget);
      expect(find.text('Choose Leads'), findsOneWidget);
      expect(find.text('Business-type filter (optional)'), findsOneWidget);
      expect(find.text('Schedule Call Plan'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 50));
    });

    testWidgets('SetReminderWidget modal bottom sheet renders correctly',
        (tester) async {
      await tester.pumpWidget(
        buildTestApp(
          child: Consumer(
            builder: (ctx, ref, _) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () {
                    showSetReminderSheet(
                      context: ctx,
                      ref: ref,
                      leadId: 'lead-123',
                      leadName: 'Sara Mengistu',
                    );
                  },
                  child: const Text('Open Sheet'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open Sheet'));
      await tester.pumpAndSettle();

      expect(find.text('Set Reminder'), findsNWidgets(2));
      expect(find.text('Sara Mengistu'), findsOneWidget);
      expect(find.text('Date'), findsOneWidget);
      expect(find.text('Time'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 50));
    });
  });
}
