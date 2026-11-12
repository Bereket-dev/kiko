import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kiko/app/providers.dart';
import 'package:kiko/core/db/call_events_repository.dart';
import 'package:kiko/core/db/database.dart';
import 'package:kiko/core/db/leads_repository.dart';
import 'package:kiko/core/db/reminders_repository.dart';
import 'package:kiko/core/models/lead_status.dart';
import 'package:kiko/core/settings/app_settings.dart';
import 'package:kiko/core/theme/app_theme.dart';
import 'package:kiko/core/utils/lookup_index_service.dart';
import 'package:kiko/features/leads/leads_list_controller.dart';
import 'package:kiko/features/leads/leads_list_screen.dart';
import 'package:kiko/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SpyLookupIndexService extends LookupIndexService {
  final List<List<String>> removedCalls = [];

  @override
  Future<void> removeLead(List<String> e164Numbers) async {
    removedCalls.add(List.from(e164Numbers));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late LeadsRepository leadsRepo;
  late CallEventsRepository callEventsRepo;
  late RemindersRepository remindersRepo;
  late SpyLookupIndexService spyLookup;
  late AppSettings settings;
  late Directory tempDir;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    settings = AppSettings(prefs: prefs);
    db = AppDatabase(NativeDatabase.memory());
    leadsRepo = LeadsRepository(db);
    callEventsRepo = CallEventsRepository(db);
    remindersRepo = RemindersRepository(db);
    spyLookup = SpyLookupIndexService();
    tempDir = Directory.systemTemp.createTempSync('kiko_test_');
  });

  tearDown(() async {
    await db.close();
    if (tempDir.existsSync()) {
      try {
        tempDir.deleteSync(recursive: true);
      } catch (_) {}
    }
  });

  Widget buildTestApp({required Widget child}) {
    return ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        leadsRepositoryProvider.overrideWithValue(leadsRepo),
        callEventsRepositoryProvider.overrideWithValue(callEventsRepo),
        remindersRepositoryProvider.overrideWithValue(remindersRepo),
        lookupIndexServiceProvider.overrideWithValue(spyLookup),
        appSettingsProvider.overrideWithValue(settings),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: child,
      ),
    );
  }

  group('Task A: Deferred delete with real Undo', () {
    testWidgets('1. Undo restores all related data with the exact same ID', (tester) async {
      // Create lead with phones and sections
      final lead = await leadsRepo.createLead(
        name: 'Tegene Bogale',
        businessType: 'Export Trading',
        status: LeadStatus.interested.dbValue,
        notes: 'Important wholesale client',
        phones: [(e164: '+251911887766', label: 'Mobile', isPrimary: true)],
        sections: [(title: 'TIN', body: '0011223344')],
      );

      final imageFile = File('${tempDir.path}/test_lead_img.jpg');
      imageFile.writeAsStringSync('fake_image_bytes');
      await leadsRepo.addImage(lead.id, imageFile.path);

      final call = await callEventsRepo.createCallEvent(
        leadId: lead.id,
        e164: '+251911887766',
        callType: 'OUTGOING',
        startedAtMs: DateTime.now().millisecondsSinceEpoch,
        durationSec: 120,
      );
      final recordingFile = File('${tempDir.path}/test_audio.m4a');
      recordingFile.writeAsStringSync('fake_audio_bytes');
      await callEventsRepo.attachRecording(
        callEventId: call.id,
        uri: recordingFile.path,
        displayName: 'test_audio.m4a',
      );

      await remindersRepo.createReminder(
        leadId: lead.id,
        dueAtMs: DateTime.now().add(const Duration(days: 1)).millisecondsSinceEpoch,
        notes: 'Follow up on order',
      );

      final scheduleId = 'sched_01';
      await db.into(db.callPlanSchedules).insert(
        CallPlanSchedulesCompanion.insert(
          id: scheduleId,
          alarmId: 'alarm_01',
          triggerAt: DateTime.now().millisecondsSinceEpoch,
          createdAt: DateTime.now().millisecondsSinceEpoch,
        ),
      );
      await db.into(db.callPlanLeads).insert(
        CallPlanLeadsCompanion.insert(
          scheduleId: scheduleId,
          leadId: lead.id,
          position: const Value(0),
        ),
      );

      await tester.pumpWidget(buildTestApp(child: const LeadsListScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Tegene Bogale'), findsOneWidget);

      // Swipe left to trigger deferred delete
      await tester.drag(find.text('Tegene Bogale'), const Offset(-500, 0));
      await tester.pumpAndSettle();

      // Lead is hidden in UI immediately
      expect(find.text('Tegene Bogale'), findsNothing);
      expect(find.text('Deleted "Tegene Bogale"'), findsOneWidget);
      expect(find.text('Undo'), findsOneWidget);

      // Tap Undo
      await tester.tap(find.text('Undo'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 750));

      // Lead is visible again
      expect(find.text('Tegene Bogale'), findsOneWidget);

      // Verify the lead, ID, and ALL related records are 100% preserved
      final restored = await leadsRepo.getLeadById(lead.id);
      expect(restored, isNotNull);
      expect(restored!.id, equals(lead.id));

      final phones = await leadsRepo.getPhonesForLead(lead.id);
      expect(phones.length, equals(1));
      expect(phones.first.e164, '+251911887766');

      final sections = await leadsRepo.getSectionsForLead(lead.id);
      expect(sections.length, equals(1));
      expect(sections.first.title, 'TIN');

      final images = await leadsRepo.getImagesForLead(lead.id);
      expect(images.length, equals(1));
      expect(imageFile.existsSync(), isTrue);

      final calls = await callEventsRepo.getCallsForLead(lead.id);
      expect(calls.length, equals(1));
      expect(calls.first.id, equals(call.id));

      final recordings = await callEventsRepo.getRecordingsForCall(call.id);
      expect(recordings.length, equals(1));
      expect(recordingFile.existsSync(), isTrue);

      final reminder = await remindersRepo.getPendingReminderForLead(lead.id);
      expect(reminder, isNotNull);

      final planLeads = await (db.select(db.callPlanLeads)..where((t) => t.leadId.equals(lead.id))).get();
      expect(planLeads.length, equals(1));

      // Native lookup was NOT removed
      expect(spyLookup.removedCalls, isEmpty);

      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 100));
    });

    testWidgets('2. Commit removes everything and the native index entry, but preserves recording file', (tester) async {
      final lead = await leadsRepo.createLead(
        name: 'Marta Hailu',
        phones: [(e164: '+251922334455', label: 'Work', isPrimary: true)],
      );

      final imageFile = File('${tempDir.path}/marta_img.jpg');
      imageFile.writeAsStringSync('image');
      await leadsRepo.addImage(lead.id, imageFile.path);

      final call = await callEventsRepo.createCallEvent(
        leadId: lead.id,
        e164: '+251922334455',
        callType: 'INCOMING',
        startedAtMs: DateTime.now().millisecondsSinceEpoch,
      );
      final recordingFile = File('${tempDir.path}/marta_audio.m4a');
      recordingFile.writeAsStringSync('recording');
      await callEventsRepo.attachRecording(
        callEventId: call.id,
        uri: recordingFile.path,
        displayName: 'marta_audio.m4a',
      );

      final controller = LeadsListController(
        leadsRepo: leadsRepo,
        lookupIndexService: spyLookup,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () {
                  controller.startDelete(
                    lead,
                    scaffoldMessenger: ScaffoldMessenger.of(context),
                  );
                },
                child: const Text('Delete Marta'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Delete Marta'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 750));

      expect(controller.isPendingDelete(lead.id), isTrue);
      // Wait for SnackBar 5s timeout to trigger automatic commit
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();

      expect(controller.isPendingDelete(lead.id), isFalse);

      // Lead and cascades deleted
      expect(await leadsRepo.getLeadById(lead.id), isNull);
      expect(await leadsRepo.getPhonesForLead(lead.id), isEmpty);
      expect(await leadsRepo.getImagesForLead(lead.id), isEmpty);
      expect(await callEventsRepo.getCallsForLead(lead.id), isEmpty);
      expect(await callEventsRepo.getRecordingsForCall(call.id), isEmpty);

      // Image file on disk deleted
      expect(imageFile.existsSync(), isFalse);

      // Audio recording file on disk MUST NOT be deleted
      expect(recordingFile.existsSync(), isTrue);

      // Native lookup index entry removed
      expect(spyLookup.removedCalls.any((call) => call.contains('+251922334455')), isTrue);

      controller.dispose();
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 100));
    });

    testWidgets('3. Two deletes in a row commits the first delete immediately', (tester) async {
      final leadA = await leadsRepo.createLead(
        name: 'Lead One',
        phones: [(e164: '+251911000001', label: null, isPrimary: true)],
      );
      final leadB = await leadsRepo.createLead(
        name: 'Lead Two',
        phones: [(e164: '+251911000002', label: null, isPrimary: true)],
      );

      final controller = LeadsListController(
        leadsRepo: leadsRepo,
        lookupIndexService: spyLookup,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Column(
                children: [
                  ElevatedButton(
                    onPressed: () => controller.startDelete(
                      leadA,
                      scaffoldMessenger: ScaffoldMessenger.of(context),
                    ),
                    child: const Text('Delete A'),
                  ),
                  ElevatedButton(
                    onPressed: () => controller.startDelete(
                      leadB,
                      scaffoldMessenger: ScaffoldMessenger.of(context),
                    ),
                    child: const Text('Delete B'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Delete Lead A
      await tester.tap(find.text('Delete A'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 750));

      expect(controller.activePendingLeadId, equals(leadA.id));
      expect(await leadsRepo.getLeadById(leadA.id), isNotNull); // not yet deleted in DB

      // Delete Lead B immediately (before A's timeout)
      await tester.tap(find.text('Delete B'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 750));

      // Lead A must be committed now!
      expect(await leadsRepo.getLeadById(leadA.id), isNull);
      expect(spyLookup.removedCalls.any((call) => call.contains('+251911000001')), isTrue);

      // Lead B is now the active pending delete
      expect(controller.activePendingLeadId, equals(leadB.id));
      expect(await leadsRepo.getLeadById(leadB.id), isNotNull);

      controller.dispose();
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 100));
    });

    testWidgets('4. Delete then leave screen commits the pending delete on dispose', (tester) async {
      final lead = await leadsRepo.createLead(
        name: 'Leaving Lead',
        phones: [(e164: '+251933445566', label: null, isPrimary: true)],
      );

      final controller = LeadsListController(
        leadsRepo: leadsRepo,
        lookupIndexService: spyLookup,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => controller.startDelete(
                  lead,
                  scaffoldMessenger: ScaffoldMessenger.of(context),
                ),
                child: const Text('Delete'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Delete'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 750));

      expect(await leadsRepo.getLeadById(lead.id), isNotNull);

      // User leaves the screen -> dispose controller
      controller.dispose();
      await tester.pump(const Duration(milliseconds: 100));

      // Deletion was committed upon dispose
      expect(await leadsRepo.getLeadById(lead.id), isNull);
      expect(spyLookup.removedCalls.any((call) => call.contains('+251933445566')), isTrue);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 100));
    });

    testWidgets('5. Kill-during-window simulation preserves the lead completely', (tester) async {
      final lead = await leadsRepo.createLead(
        name: 'Uncommitted Survivor',
        notes: 'Process killed while snackbar visible',
        phones: [(e164: '+251988776655', label: 'Primary', isPrimary: true)],
        sections: [(title: 'Notes', body: 'Survival info')],
      );

      final controller = LeadsListController(
        leadsRepo: leadsRepo,
        lookupIndexService: spyLookup,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => controller.startDelete(
                  lead,
                  scaffoldMessenger: ScaffoldMessenger.of(context),
                ),
                child: const Text('Delete'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();

      // Process killed during the window:
      // In-memory controller is abandoned/discarded without calling commit or dispose.
      // Database row was never deleted, so on next launch the lead is 100% intact.
      final newController = LeadsListController(leadsRepo: leadsRepo);
      expect(newController.isPendingDelete(lead.id), isFalse);

      final dbLead = await leadsRepo.getLeadById(lead.id);
      expect(dbLead, isNotNull);
      expect(dbLead!.name, 'Uncommitted Survivor');

      final phones = await leadsRepo.getPhonesForLead(lead.id);
      expect(phones.length, 1);
      expect(phones.first.e164, '+251988776655');

      // Cancel the simulated abandoned timer to satisfy test invariant
      controller.cancelPendingTimerForTesting();

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 100));
    });

    testWidgets('6. Delete confirmation dialog text informs about permanent cascades and recording retention', (tester) async {
      await leadsRepo.createLead(
        name: 'Dialog Test Lead',
        phones: [(e164: '+251911223344', label: 'Mobile', isPrimary: true)],
      );

      await tester.pumpWidget(buildTestApp(child: const LeadsListScreen()));
      await tester.pumpAndSettle();

      // Open 3-dots menu on lead card
      await tester.tap(find.byTooltip('More actions'));
      await tester.pumpAndSettle();

      // Tap Delete in menu
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();

      // Verify the updated dialog text
      expect(find.text('Delete Lead?'), findsOneWidget);
      expect(
        find.textContaining('This permanently deletes call history, images, reminders and recording links, but not the recording files.'),
        findsOneWidget,
      );

      // Cancel dialog
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(find.text('Dialog Test Lead'), findsOneWidget);

      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 100));
    });
  });
}
