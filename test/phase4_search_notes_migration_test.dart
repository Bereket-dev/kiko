import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kiko/core/db/call_events_repository.dart';
import 'package:kiko/core/db/database.dart';
import 'package:kiko/core/db/leads_repository.dart';
import 'package:kiko/core/db/reminders_repository.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Task B: Search indexes call notes and reminder notes', () {
    late AppDatabase db;
    late LeadsRepository leadsRepo;
    late CallEventsRepository callEventsRepo;
    late RemindersRepository remindersRepo;

    setUp(() async {
      db = AppDatabase(NativeDatabase.memory());
      leadsRepo = LeadsRepository(db);
      callEventsRepo = CallEventsRepository(db);
      remindersRepo = RemindersRepository(db);
    });

    tearDown(() async {
      await db.close();
    });

    test('1. Word from a call note finds the owning lead', () async {
      final leadA = await leadsRepo.createLead(
        name: 'Dawit Mengistu',
        phones: [(e164: '+251911100001', label: 'Mobile', isPrimary: true)],
      );
      final leadB = await leadsRepo.createLead(
        name: 'Sara Tadesse',
        phones: [(e164: '+251911100002', label: 'Office', isPrimary: true)],
      );

      // Attach call event with specific note to Lead A
      await callEventsRepo.createCallEvent(
        leadId: leadA.id,
        e164: '+251911100001',
        callType: 'OUTGOING',
        startedAtMs: DateTime.now().millisecondsSinceEpoch,
        durationSec: 180,
        notes: 'Agreed on 20% discount for bulk shipping container',
      );

      // Search for word from call note
      final searchDiscount = await leadsRepo.searchLeads('discount');
      expect(searchDiscount.map((l) => l.id), contains(leadA.id));
      expect(searchDiscount.map((l) => l.id), isNot(contains(leadB.id)));

      final searchContainer = await leadsRepo.searchLeads('container');
      expect(searchContainer.map((l) => l.id), contains(leadA.id));
    });

    test('2. Word from a reminder note finds the owning lead', () async {
      final leadA = await leadsRepo.createLead(
        name: 'Yonas Alemu',
        phones: [(e164: '+251922200001', label: 'Mobile', isPrimary: true)],
      );
      final leadB = await leadsRepo.createLead(
        name: 'Helen Kebede',
        phones: [(e164: '+251922200002', label: 'Office', isPrimary: true)],
      );

      // Attach reminder with note to Lead B
      await remindersRepo.createReminder(
        leadId: leadB.id,
        dueAtMs: DateTime.now().add(const Duration(days: 2)).millisecondsSinceEpoch,
        notes: 'Submit tax clearance certificate to revenue authority',
      );

      final searchClearance = await leadsRepo.searchLeads('clearance');
      expect(searchClearance.map((l) => l.id), contains(leadB.id));
      expect(searchClearance.map((l) => l.id), isNot(contains(leadA.id)));

      final searchCertificate = await leadsRepo.searchLeads('certificate');
      expect(searchCertificate.map((l) => l.id), contains(leadB.id));
    });

    test('3. Editing and deleting call notes updates search results immediately in transaction', () async {
      final lead = await leadsRepo.createLead(
        name: 'Mekonnen Wolde',
        phones: [(e164: '+251933300001', label: 'Mobile', isPrimary: true)],
      );

      final call = await callEventsRepo.createCallEvent(
        leadId: lead.id,
        e164: '+251933300001',
        callType: 'INCOMING',
        startedAtMs: DateTime.now().millisecondsSinceEpoch,
        notes: 'Requested wholesale catalogue for machinery',
      );

      // Initial word matches
      expect((await leadsRepo.searchLeads('machinery')).map((l) => l.id), contains(lead.id));

      // Edit note
      await callEventsRepo.updateNotes(call.id, 'Requested updated price list for spare parts');

      // Old word no longer matches
      expect((await leadsRepo.searchLeads('machinery')), isEmpty);
      // New word matches
      expect((await leadsRepo.searchLeads('spare')).map((l) => l.id), contains(lead.id));

      // Delete call event
      await callEventsRepo.deleteCallEvent(call.id);

      // Deleted call event note no longer matches
      expect((await leadsRepo.searchLeads('spare')), isEmpty);
      expect((await leadsRepo.searchLeads('machinery')), isEmpty);
      // Lead is still searchable by name
      expect((await leadsRepo.searchLeads('Mekonnen')).map((l) => l.id), contains(lead.id));
    });

    test('4. Editing and deleting reminder notes updates search results immediately in transaction', () async {
      final lead = await leadsRepo.createLead(
        name: 'Bethlehem Girma',
        phones: [(e164: '+251944400001', label: 'Mobile', isPrimary: true)],
      );

      final reminder = await remindersRepo.createReminder(
        leadId: lead.id,
        dueAtMs: DateTime.now().add(const Duration(days: 3)).millisecondsSinceEpoch,
        notes: 'Confirm dispatch of leather jackets shipment',
      );

      // Initial word matches
      expect((await leadsRepo.searchLeads('jackets')).map((l) => l.id), contains(lead.id));

      // Edit reminder notes
      await remindersRepo.updateNotes(reminder.id, 'Confirm dispatch of footwear consignment');

      // Old word no longer matches
      expect((await leadsRepo.searchLeads('jackets')), isEmpty);
      // New word matches
      expect((await leadsRepo.searchLeads('footwear')).map((l) => l.id), contains(lead.id));

      // Delete reminder
      await remindersRepo.deleteReminder(reminder.id);

      // Deleted reminder note no longer matches
      expect((await leadsRepo.searchLeads('footwear')), isEmpty);
      // Lead is still searchable by name
      expect((await leadsRepo.searchLeads('Bethlehem')).map((l) => l.id), contains(lead.id));
    });

    test('5. Partial phone digits and Amharic words still work with call/reminder notes', () async {
      final lead = await leadsRepo.createLead(
        name: 'ተገነ ቦጋለ',
        businessType: 'የቡና ንግድ',
        notes: 'ዋና የቡና ላኪ',
        phones: [(e164: '+251912345678', label: 'Mobile', isPrimary: true)],
      );

      await callEventsRepo.createCallEvent(
        leadId: lead.id,
        e164: '+251912345678',
        callType: 'OUTGOING',
        startedAtMs: DateTime.now().millisecondsSinceEpoch,
        notes: 'በአዲስ አበባ ቅርንጫፍ ተገናኝተን ተነጋገርን',
      );

      await remindersRepo.createReminder(
        leadId: lead.id,
        dueAtMs: DateTime.now().add(const Duration(days: 1)).millisecondsSinceEpoch,
        notes: 'የክፍያ ማረጋገጫ ደረሰኝ መላክ',
      );

      // Partial phone digits: local 09..., intl +2519..., middle digits
      expect((await leadsRepo.searchLeads('0912')).map((l) => l.id), contains(lead.id));
      expect((await leadsRepo.searchLeads('91234')).map((l) => l.id), contains(lead.id));
      expect((await leadsRepo.searchLeads('+251912')).map((l) => l.id), contains(lead.id));

      // Amharic words from lead name, business type, lead notes, call notes, and reminder notes
      expect((await leadsRepo.searchLeads('ተገነ')).map((l) => l.id), contains(lead.id));
      expect((await leadsRepo.searchLeads('ቦጋለ')).map((l) => l.id), contains(lead.id));
      expect((await leadsRepo.searchLeads('የቡና')).map((l) => l.id), contains(lead.id));
      expect((await leadsRepo.searchLeads('ንግድ')).map((l) => l.id), contains(lead.id));
      expect((await leadsRepo.searchLeads('ቅርንጫፍ')).map((l) => l.id), contains(lead.id));
      expect((await leadsRepo.searchLeads('ደረሰኝ')).map((l) => l.id), contains(lead.id));
    });

    test('6. Drift schema migration from v1 to v2 rebuilds search index with call/reminder notes', () async {
      // Create a raw SQLite in-memory database to simulate a v1 database instance
      final rawDb = sqlite.sqlite3.openInMemory();

      // Set user_version to 1
      rawDb.execute('PRAGMA user_version = 1;');

      // Create v1 tables manually (matching drift table definitions)
      rawDb.execute('''
        CREATE TABLE leads (
          id TEXT NOT NULL PRIMARY KEY,
          name TEXT NOT NULL,
          business_type TEXT,
          status TEXT NOT NULL DEFAULT 'NEW',
          source TEXT NOT NULL DEFAULT 'MANUAL',
          notes TEXT,
          archived INTEGER NOT NULL DEFAULT 0,
          created_at INTEGER NOT NULL,
          updated_at INTEGER NOT NULL,
          last_contact_at INTEGER
        );
      ''');
      rawDb.execute('''
        CREATE TABLE lead_phones (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          lead_id TEXT NOT NULL REFERENCES leads(id) ON DELETE CASCADE,
          e164 TEXT NOT NULL,
          label TEXT,
          is_primary INTEGER NOT NULL DEFAULT 0,
          UNIQUE(lead_id, e164)
        );
      ''');
      rawDb.execute('''
        CREATE TABLE lead_sections (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          lead_id TEXT NOT NULL REFERENCES leads(id) ON DELETE CASCADE,
          title TEXT NOT NULL,
          body TEXT NOT NULL,
          position INTEGER NOT NULL DEFAULT 0
        );
      ''');
      rawDb.execute('''
        CREATE TABLE call_events (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          lead_id TEXT NOT NULL REFERENCES leads(id) ON DELETE CASCADE,
          e164 TEXT NOT NULL,
          call_type TEXT NOT NULL,
          started_at INTEGER NOT NULL,
          duration_sec INTEGER NOT NULL DEFAULT 0,
          notes TEXT,
          created_at INTEGER NOT NULL
        );
      ''');
      rawDb.execute('''
        CREATE TABLE reminders (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          lead_id TEXT NOT NULL REFERENCES leads(id) ON DELETE CASCADE,
          alarm_id TEXT NOT NULL UNIQUE,
          due_at INTEGER NOT NULL,
          notes TEXT,
          state TEXT NOT NULL DEFAULT 'PENDING',
          created_at INTEGER NOT NULL
        );
      ''');

      // Create old v1 FTS table (only 6 columns, WITHOUT call_notes or reminder_notes)
      rawDb.execute('''
        CREATE VIRTUAL TABLE lead_search
        USING fts5(
          lead_id UNINDEXED,
          name,
          business_type,
          notes,
          phones,
          sections
        );
      ''');

      // Insert pre-migration data into v1 database
      final now = DateTime.now().millisecondsSinceEpoch;
      rawDb.execute('''
        INSERT INTO leads(id, name, business_type, notes, created_at, updated_at)
        VALUES ('lead_v1', 'Almaz Bogale', 'Textiles', 'Old customer notes', $now, $now);
      ''');
      rawDb.execute('''
        INSERT INTO lead_phones(lead_id, e164, is_primary)
        VALUES ('lead_v1', '+251911998877', 1);
      ''');
      rawDb.execute('''
        INSERT INTO call_events(lead_id, e164, call_type, started_at, notes, created_at)
        VALUES ('lead_v1', '+251911998877', 'OUTGOING', $now, 'Discussed cotton inventory shortage', $now);
      ''');
      rawDb.execute('''
        INSERT INTO reminders(lead_id, alarm_id, due_at, notes, created_at)
        VALUES ('lead_v1', 'alarm_v1', ${now + 86400000}, 'Arrange warehouse inspection visit', $now);
      ''');
      // Populate v1 lead_search (without call notes or reminder notes)
      rawDb.execute('''
        INSERT INTO lead_search(lead_id, name, business_type, notes, phones, sections)
        VALUES ('lead_v1', 'Almaz Bogale', 'Textiles', 'Old customer notes', '+251911998877', '');
      ''');

      // In v1, searching 'inventory' or 'inspection' returns NOTHING
      final v1Check = rawDb.select("SELECT lead_id FROM lead_search WHERE lead_search MATCH '\"inventory\"*'");
      expect(v1Check, isEmpty);

      // Now open the database through AppDatabase (triggers onUpgrade from 1 to 2)
      final migratedDb = AppDatabase(NativeDatabase.opened(rawDb));
      final migratedLeadsRepo = LeadsRepository(migratedDb);

      // Trigger database opening and migration
      final lead = await migratedLeadsRepo.getLeadById('lead_v1');
      expect(lead, isNotNull);
      expect(lead!.name, 'Almaz Bogale');

      // Check that PRAGMA user_version is now 2
      final versionResult = await migratedDb.customSelect('PRAGMA user_version;').getSingle();
      expect(versionResult.read<int>('user_version'), equals(2));

      // Check that call notes and reminder notes from v1 data are now searchable!
      final callNoteSearch = await migratedLeadsRepo.searchLeads('inventory');
      expect(callNoteSearch.map((l) => l.id), contains('lead_v1'));

      final reminderNoteSearch = await migratedLeadsRepo.searchLeads('inspection');
      expect(reminderNoteSearch.map((l) => l.id), contains('lead_v1'));

      // Check name and partial phone still work
      expect((await migratedLeadsRepo.searchLeads('Almaz')).map((l) => l.id), contains('lead_v1'));
      expect((await migratedLeadsRepo.searchLeads('091199')).map((l) => l.id), contains('lead_v1'));

      await migratedDb.close();
    });

    test('7. Search stays fast with 5,000 leads', () async {
      // Bulk insert 5,000 leads with phones, call notes, and reminder notes
      await db.transaction(() async {
        for (var i = 1; i <= 5000; i++) {
          final leadId = 'lead_$i';
          final phone = '+251911${i.toString().padLeft(6, '0')}';
          final now = 1700000000000 + i;

          await db.into(db.leads).insert(
            LeadsCompanion.insert(
              id: leadId,
              name: 'Enterprise Client $i',
              businessType: const Value('Import Export'),
              notes: Value('Strategic partner $i'),
              createdAt: now,
              updatedAt: now,
            ),
          );

          await db.into(db.leadPhones).insert(
            LeadPhonesCompanion.insert(
              leadId: leadId,
              e164: phone,
              isPrimary: const Value(true),
            ),
          );

          // Add call notes and reminder notes for a subset of leads
          final callNote = (i % 25 == 0) ? 'Quarterly target review and evaluation #$i' : null;
          final reminderNote = (i % 50 == 0) ? 'Dispatch custom invoice receipt #$i' : null;

          if (callNote != null) {
            await db.into(db.callEvents).insert(
              CallEventsCompanion.insert(
                leadId: leadId,
                e164: phone,
                callType: 'OUTGOING',
                startedAt: now,
                notes: Value(callNote),
                createdAt: now,
              ),
            );
          }

          if (reminderNote != null) {
            await db.into(db.reminders).insert(
              RemindersCompanion.insert(
                leadId: leadId,
                alarmId: 'alarm_$i',
                dueAt: now + 3600000,
                notes: Value(reminderNote),
                createdAt: now,
              ),
            );
          }

          // Insert FTS row
          await db.rebuildFtsRow(
            leadId: leadId,
            name: 'Enterprise Client $i',
            businessType: 'Import Export',
            notes: 'Strategic partner $i',
            phones: [phone],
            sections: [],
            callNotes: callNote != null ? [callNote] : [],
            reminderNotes: reminderNote != null ? [reminderNote] : [],
          );
        }
      });

      // Benchmark queries
      final queries = [
        'evaluation', // matches call notes
        'invoice',    // matches reminder notes
        '0911000100', // matches phone digits
        'Client 4999', // matches name
        'Enterprise', // matches many leads
      ];

      for (final q in queries) {
        final stopwatch = Stopwatch()..start();
        final results = await leadsRepo.searchLeads(q);
        stopwatch.stop();

        expect(results, isNotEmpty);
        // Ensure search query stays fast: < 50ms for specific queries, < 250ms for 5,000-row bulk match
        final thresholdMs = (q == 'Enterprise') ? 250 : 50;
        expect(
          stopwatch.elapsedMilliseconds,
          lessThan(thresholdMs),
          reason: 'Search for "$q" took ${stopwatch.elapsedMilliseconds}ms with 5,000 leads',
        );
      }
    });
  });
}
