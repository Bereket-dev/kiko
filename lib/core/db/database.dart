import 'dart:ffi';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlcipher_flutter_libs/sqlcipher_flutter_libs.dart';
import 'package:sqlite3/open.dart';
import 'package:sqlite3/sqlite3.dart';

import 'tables.dart';

part 'database.g.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Database
// ─────────────────────────────────────────────────────────────────────────────

@DriftDatabase(
  tables: [
    Leads,
    LeadPhones,
    LeadSections,
    LeadImages,
    CallEvents,
    Reminders,
    CallPlanSchedules,
    CallPlanLeads,
    CallPlanHistory,
    DismissedNumbers,
    CallRecordings,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  @override
  int get schemaVersion => 4;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
          await _createFts5Table();
          await _createPerformanceIndexes();
        },
        onUpgrade: (m, from, to) async {
          if (from < 2) {
            await customStatement('DROP TABLE IF EXISTS lead_search');
            await _createFts5Table();
            await rebuildAllSearchIndex();
          }
          if (from < 3) {
            await _migrateToV3(m);
          }
          if (from < 4) {
            await _migrateToV4();
          }
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
          await customStatement('PRAGMA journal_mode = WAL');
          await customStatement('PRAGMA synchronous = NORMAL');
        },
      );

  /// Call-plan outcomes, close reasons, history table (schedule brain v1).
  Future<void> _migrateToV3(Migrator m) async {
    await customStatement(
      'ALTER TABLE call_plan_schedules ADD COLUMN close_reason TEXT NULL',
    );
    await customStatement(
      'ALTER TABLE call_plan_schedules ADD COLUMN closed_at INTEGER NULL',
    );
    await customStatement(
      'ALTER TABLE call_plan_schedules '
      'ADD COLUMN parent_schedule_id TEXT NULL',
    );
    await customStatement(
      'ALTER TABLE call_plan_schedules ADD COLUMN updated_at INTEGER NULL',
    );

    await customStatement(
      'ALTER TABLE call_plan_leads '
      "ADD COLUMN outcome TEXT NOT NULL DEFAULT 'PENDING'",
    );
    await customStatement(
      'ALTER TABLE call_plan_leads ADD COLUMN outcome_note TEXT NULL',
    );
    await customStatement(
      'ALTER TABLE call_plan_leads ADD COLUMN outcome_at INTEGER NULL',
    );
    // Preserve legacy `done` boolean into the new outcome column.
    await customStatement(
      "UPDATE call_plan_leads SET outcome = 'CALLED', "
      'outcome_at = CAST(strftime(\'%s\',\'now\') AS INTEGER) * 1000 '
      'WHERE done = 1',
    );

    await m.createTable(callPlanHistory);
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_call_plan_history_schedule '
      'ON call_plan_history(schedule_id, created_at DESC)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_call_plan_schedules_trigger '
      'ON call_plan_schedules(trigger_at, state)',
    );
  }

  /// Add nullable `title` column to call_plan_schedules (plan naming v1).
  Future<void> _migrateToV4() async {
    await customStatement(
      'ALTER TABLE call_plan_schedules ADD COLUMN title TEXT NULL',
    );
  }

  // ── FTS5 virtual table ───────────────────────────────────────────────────

  Future<void> _createFts5Table() async {
    // Store content (not contentless): lead_id is UNINDEXED but must still be
    // readable from MATCH results. content='' would leave every column NULL.
    await customStatement('''
      CREATE VIRTUAL TABLE IF NOT EXISTS lead_search
      USING fts5(
        lead_id UNINDEXED,
        name,
        business_type,
        notes,
        phones,
        sections,
        call_notes,
        reminder_notes
      )
    ''');
  }

  // ── Additional performance indexes ──────────────────────────────────────

  Future<void> _createPerformanceIndexes() async {
    await customStatement(
        'CREATE INDEX IF NOT EXISTS idx_leads_updated_at ON leads(updated_at DESC)');
    await customStatement(
        'CREATE INDEX IF NOT EXISTS idx_leads_status ON leads(status)');
    await customStatement(
        'CREATE INDEX IF NOT EXISTS idx_leads_business_type ON leads(business_type COLLATE NOCASE)');
    await customStatement(
        'CREATE INDEX IF NOT EXISTS idx_leads_archived ON leads(archived)');
    await customStatement(
        'CREATE INDEX IF NOT EXISTS idx_call_events_lead ON call_events(lead_id, started_at DESC)');
    await customStatement(
        'CREATE INDEX IF NOT EXISTS idx_reminders_due ON reminders(due_at, state)');
    await customStatement(
        'CREATE INDEX IF NOT EXISTS idx_call_plan_history_schedule '
        'ON call_plan_history(schedule_id, created_at DESC)');
    await customStatement(
        'CREATE INDEX IF NOT EXISTS idx_call_plan_schedules_trigger '
        'ON call_plan_schedules(trigger_at, state)');
  }

  // ── FTS row rebuild (called from repositories in-transaction) ────────────

  Future<void> rebuildFtsRow({
    required String leadId,
    required String name,
    String? businessType,
    String? notes,
    required List<String> phones,
    required List<String> sections,
    List<String> callNotes = const [],
    List<String> reminderNotes = const [],
  }) async {
    await customStatement(
        'DELETE FROM lead_search WHERE lead_id = ?', [leadId]);

    final phoneTokens = <String>{};
    for (final p in phones) {
      phoneTokens.add(p);
      final clean = p.replaceAll(RegExp(r'\s+'), '');
      phoneTokens.add(clean);
      if (clean.startsWith('+251')) {
        final local = '0${clean.substring(4)}';
        final short = clean.substring(4);
        phoneTokens.add(local);
        phoneTokens.add(short);
      } else if (clean.startsWith('0')) {
        final intl = '+251${clean.substring(1)}';
        final short = clean.substring(1);
        phoneTokens.add(intl);
        phoneTokens.add(short);
      }
    }

    final phonesText = phoneTokens.join(' ');
    final sectionsText = sections.join(' ');
    final callNotesText =
        callNotes.where((s) => s.trim().isNotEmpty).join(' ');
    final reminderNotesText =
        reminderNotes.where((s) => s.trim().isNotEmpty).join(' ');

    await customStatement(
      'INSERT INTO lead_search(lead_id, name, business_type, notes, phones, sections, call_notes, reminder_notes) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
      [
        leadId,
        name,
        businessType ?? '',
        notes ?? '',
        phonesText,
        sectionsText,
        callNotesText,
        reminderNotesText,
      ],
    );
  }

  /// Rebuilds FTS index for a single lead, aggregating all its phones,
  /// sections, call event notes, and reminder notes.
  Future<void> rebuildLeadFts(String leadId) async {
    final lead = await (select(leads)..where((t) => t.id.equals(leadId)))
        .getSingleOrNull();
    if (lead == null) {
      await removeFtsRow(leadId);
      return;
    }

    final phones = await (select(leadPhones)..where((t) => t.leadId.equals(leadId))).get();
    final sections = await (select(leadSections)..where((t) => t.leadId.equals(leadId))).get();
    final callEventsList = await (select(callEvents)..where((t) => t.leadId.equals(leadId))).get();
    final remindersList = await (select(reminders)..where((t) => t.leadId.equals(leadId))).get();

    await rebuildFtsRow(
      leadId: leadId,
      name: lead.name,
      businessType: lead.businessType,
      notes: lead.notes,
      phones: phones.map((p) => p.e164).toList(),
      sections: sections.expand((s) => [s.title, s.body]).toList(),
      callNotes: callEventsList
          .map((c) => c.notes)
          .whereType<String>()
          .where((s) => s.trim().isNotEmpty)
          .toList(),
      reminderNotes: remindersList
          .map((r) => r.notes)
          .whereType<String>()
          .where((s) => s.trim().isNotEmpty)
          .toList(),
    );
  }

  /// Rebuilds search index across all leads in database.
  Future<void> rebuildAllSearchIndex() async {
    await customStatement('DELETE FROM lead_search');
    final allLeads = await select(leads).get();
    for (final lead in allLeads) {
      await rebuildLeadFts(lead.id);
    }
  }

  Future<void> removeFtsRow(String leadId) async {
    await customStatement(
        'DELETE FROM lead_search WHERE lead_id = ?', [leadId]);
  }

  // ── FTS5 gate ────────────────────────────────────────────────────────────

  /// Throws [StateError] if FTS5 is not available.
  /// Throws [DatabaseDecryptException] if the SQLCipher key cannot open the file.
  Future<void> verifyFts5Available() async {
    try {
      await customStatement(
          'CREATE VIRTUAL TABLE IF NOT EXISTS _fts5_probe USING fts5(x)');
      await customStatement('DROP TABLE IF EXISTS _fts5_probe');
    } catch (e) {
      if (isSqlCipherDecryptError(e)) {
        throw DatabaseDecryptException(e);
      }
      throw StateError(
        'FTS5 is not available in this SQLite build. '
        'Cannot proceed. Error: $e',
      );
    }
  }
}

/// Thrown when the on-disk SQLCipher DB cannot be decrypted with the stored key.
class DatabaseDecryptException implements Exception {
  DatabaseDecryptException(this.cause);
  final Object cause;

  @override
  String toString() => 'DatabaseDecryptException: $cause';
}

bool isSqlCipherDecryptError(Object e) {
  final s = e.toString();
  return s.contains('file is not a database') ||
      s.contains('SqliteException(26)') ||
      s.contains('hmac check failed') ||
      s.contains('error decrypting');
}

/// Absolute path to the encrypted Drift/SQLCipher file.
Future<File> kikoDatabaseFile() async {
  final dbFolder = await getApplicationDocumentsDirectory();
  return File(p.join(dbFolder.path, 'kiko.db'));
}

/// Deletes [kiko.db] and sidecar WAL/SHM/journal files if present.
Future<void> deleteKikoDatabaseFiles() async {
  final file = await kikoDatabaseFile();
  for (final suffix in const ['', '-wal', '-shm', '-journal']) {
    final f = File('${file.path}$suffix');
    if (await f.exists()) {
      await f.delete();
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Connection factory
// ─────────────────────────────────────────────────────────────────────────────

/// Opens an encrypted SQLCipher database.
/// [hexKey] is a 64-char hex string (32-byte key).
QueryExecutor openEncryptedDatabase(String hexKey) {
  return LazyDatabase(() async {
    final file = await kikoDatabaseFile();

    if (Platform.isAndroid) {
      await applyWorkaroundToOpenSqlCipherOnOldAndroidVersions();
      open.overrideFor(OperatingSystem.android, openCipherOnAndroid);
    }

    final cipherDb = sqlite3.open(file.path);
    cipherDb.execute("PRAGMA key = \"x'$hexKey'\"");
    cipherDb.execute('PRAGMA cipher_compatibility = 4');

    // Fail fast on wrong key — otherwise later statements look like "not a DB".
    try {
      cipherDb.select('SELECT count(*) FROM sqlite_master;');
    } catch (e) {
      cipherDb.dispose();
      if (isSqlCipherDecryptError(e)) {
        throw DatabaseDecryptException(e);
      }
      rethrow;
    }

    return NativeDatabase.opened(cipherDb);
  });
}

/// Opens an in-memory unencrypted database (for tests only).
QueryExecutor openInMemoryDatabase() {
  _ensureHostSqliteLoaded();
  return NativeDatabase.memory();
}

bool _hostSqliteOverrideApplied = false;

/// Host Linux images often ship only the SONAME symlink
/// (`libsqlite3.so.0`) without the unversioned `libsqlite3.so` that
/// package:sqlite3 looks up by default.
void _ensureHostSqliteLoaded() {
  if (_hostSqliteOverrideApplied || !Platform.isLinux) return;
  open.overrideFor(OperatingSystem.linux, () {
    const candidates = [
      'libsqlite3.so',
      'libsqlite3.so.0',
      '/usr/lib/x86_64-linux-gnu/libsqlite3.so.0',
      '/usr/lib/aarch64-linux-gnu/libsqlite3.so.0',
    ];
    Object? lastError;
    for (final path in candidates) {
      try {
        return DynamicLibrary.open(path);
      } catch (e) {
        lastError = e;
      }
    }
    throw StateError('Could not load libsqlite3: $lastError');
  });
  _hostSqliteOverrideApplied = true;
}
