// ignore_for_file: type_annotate_public_apis
import 'package:drift/drift.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Leads
// ─────────────────────────────────────────────────────────────────────────────

/// Main leads table. UUID PK, timestamps in UTC epoch ms.
class Leads extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get businessType => text().nullable()();
  TextColumn get status => text().withDefault(const Constant('NEW'))();
  TextColumn get source => text().withDefault(const Constant('MANUAL'))();
  TextColumn get notes => text().nullable()();
  BoolColumn get archived => boolean().withDefault(const Constant(false))();
  IntColumn get createdAt => integer()(); // UTC epoch ms
  IntColumn get updatedAt => integer()(); // UTC epoch ms
  IntColumn get lastContactAt => integer().nullable()(); // UTC epoch ms

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<String> get customConstraints => [
        'CHECK(status IN (\'NEW\',\'CONTACTED\',\'INTERESTED\',\'NEGOTIATING\',\'WON\',\'LOST\',\'FOLLOW_UP\'))',
        'CHECK(source IN (\'PASTE\',\'IMPORT\',\'CALL\',\'MANUAL\'))',
      ];
}

// ─────────────────────────────────────────────────────────────────────────────
// Lead Phones
// ─────────────────────────────────────────────────────────────────────────────

class LeadPhones extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get leadId =>
      text().references(Leads, #id, onDelete: KeyAction.cascade)();
  TextColumn get e164 => text()(); // normalised E.164 number
  TextColumn get label => text().nullable()(); // e.g. "Mobile", "Work"
  BoolColumn get isPrimary => boolean().withDefault(const Constant(false))();

  @override
  List<String> get customConstraints => ['UNIQUE (e164)'];
}

// ─────────────────────────────────────────────────────────────────────────────
// Lead Sections  (freeform text blocks)
// ─────────────────────────────────────────────────────────────────────────────

class LeadSections extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get leadId =>
      text().references(Leads, #id, onDelete: KeyAction.cascade)();
  TextColumn get title => text()();
  TextColumn get body => text()();
  IntColumn get position => integer().withDefault(const Constant(0))();
}

// ─────────────────────────────────────────────────────────────────────────────
// Lead Images
// ─────────────────────────────────────────────────────────────────────────────

class LeadImages extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get leadId =>
      text().references(Leads, #id, onDelete: KeyAction.cascade)();
  TextColumn get filePath => text()(); // app-private storage, encrypted
  IntColumn get position => integer().withDefault(const Constant(0))();
  IntColumn get createdAt => integer()(); // UTC epoch ms
}

// ─────────────────────────────────────────────────────────────────────────────
// Call Events
// ─────────────────────────────────────────────────────────────────────────────

class CallEvents extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get leadId =>
      text().references(Leads, #id, onDelete: KeyAction.cascade)();
  TextColumn get e164 => text()();
  TextColumn get callType => text()(); // INCOMING | OUTGOING | MISSED
  IntColumn get startedAt => integer()(); // UTC epoch ms
  IntColumn get durationSec => integer().withDefault(const Constant(0))();
  TextColumn get notes => text().nullable()();
  IntColumn get createdAt => integer()(); // UTC epoch ms

  @override
  List<String> get customConstraints => [
        'CHECK(call_type IN (\'INCOMING\',\'OUTGOING\',\'MISSED\'))',
      ];
}

// ─────────────────────────────────────────────────────────────────────────────
// Reminders
// ─────────────────────────────────────────────────────────────────────────────

class Reminders extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get leadId =>
      text().references(Leads, #id, onDelete: KeyAction.cascade)();
  TextColumn get alarmId => text()(); // UUID for AlarmManager
  IntColumn get dueAt => integer()(); // UTC epoch ms
  TextColumn get state =>
      text().withDefault(const Constant('PENDING'))(); // PENDING | FIRED | DISMISSED
  TextColumn get notes => text().nullable()();
  IntColumn get createdAt => integer()(); // UTC epoch ms

  @override
  List<String> get customConstraints => [
        'CHECK(state IN (\'PENDING\',\'FIRED\',\'DISMISSED\'))',
      ];
}

// ─────────────────────────────────────────────────────────────────────────────
// Call Plan Schedules
// ─────────────────────────────────────────────────────────────────────────────

class CallPlanSchedules extends Table {
  TextColumn get id => text()(); // UUID
  TextColumn get alarmId => text()(); // UUID for AlarmManager
  IntColumn get triggerAt => integer()(); // UTC epoch ms
  /// PENDING | ACTIVE | DONE | CLOSED
  TextColumn get state =>
      text().withDefault(const Constant('PENDING'))();
  /// User-provided or auto-generated display name for this plan.
  /// Null for legacy rows — callers should fall back to a time-based label.
  TextColumn get title => text().nullable()();
  TextColumn get filterBusinessType =>
      text().nullable()(); // null = all; else filter to type
  TextColumn get notes => text().nullable()();
  /// Why the session was closed early / completed (free text or preset key).
  TextColumn get closeReason => text().nullable()();
  IntColumn get closedAt => integer().nullable()(); // UTC epoch ms
  /// If this session was created by deferring remaining leads from another plan.
  TextColumn get parentScheduleId => text().nullable()();
  IntColumn get createdAt => integer()(); // UTC epoch ms
  IntColumn get updatedAt => integer().nullable()(); // UTC epoch ms

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<String> get customConstraints => [
        'CHECK(state IN (\'PENDING\',\'ACTIVE\',\'DONE\',\'CLOSED\'))',
      ];
}

// ─────────────────────────────────────────────────────────────────────────────
// Call Plan Leads  (chosen-lead overrides for a schedule)
// ─────────────────────────────────────────────────────────────────────────────

class CallPlanLeads extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get scheduleId =>
      text().references(CallPlanSchedules, #id, onDelete: KeyAction.cascade)();
  TextColumn get leadId =>
      text().references(Leads, #id, onDelete: KeyAction.cascade)();
  IntColumn get position => integer().withDefault(const Constant(0))();
  /// PENDING | CALLED | SKIPPED | DEFERRED | NO_ANSWER
  TextColumn get outcome =>
      text().withDefault(const Constant('PENDING'))();
  TextColumn get outcomeNote => text().nullable()();
  IntColumn get outcomeAt => integer().nullable()(); // UTC epoch ms

  @override
  List<String> get customConstraints => [
        'CHECK(outcome IN (\'PENDING\',\'CALLED\',\'SKIPPED\',\'DEFERRED\',\'NO_ANSWER\'))',
      ];
}

// ─────────────────────────────────────────────────────────────────────────────
// Call Plan History  (audit trail for month/year review)
// ─────────────────────────────────────────────────────────────────────────────

class CallPlanHistory extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get scheduleId =>
      text().references(CallPlanSchedules, #id, onDelete: KeyAction.cascade)();
  /// CREATED | ACTIVATED | RESCHEDULED | LEAD_OUTCOME | DEFERRED | CLOSED | DONE
  TextColumn get eventType => text()();
  TextColumn get leadId => text().nullable()();
  TextColumn get detail => text().nullable()();
  IntColumn get createdAt => integer()(); // UTC epoch ms
}

// ─────────────────────────────────────────────────────────────────────────────
// Dismissed Numbers  (unknown callers user said "not a lead")
// ─────────────────────────────────────────────────────────────────────────────

class DismissedNumbers extends Table {
  TextColumn get e164 => text()();
  IntColumn get dismissedAt => integer()(); // UTC epoch ms

  @override
  Set<Column> get primaryKey => {e164};
}

// ─────────────────────────────────────────────────────────────────────────────
// Call Recordings
// ─────────────────────────────────────────────────────────────────────────────

class CallRecordings extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get callEventId =>
      integer().references(CallEvents, #id, onDelete: KeyAction.cascade)();
  TextColumn get uri => text()(); // SAF content URI or file URI
  TextColumn get displayName => text()();
  IntColumn get durationMs => integer().withDefault(const Constant(0))();
  IntColumn get sizeBytes => integer().withDefault(const Constant(0))();
  BoolColumn get isManuallyAttached =>
      boolean().withDefault(const Constant(false))();
  IntColumn get createdAt => integer()(); // UTC epoch ms

  @override
  List<String> get customConstraints => ['UNIQUE (call_event_id, uri)'];
}

// ─────────────────────────────────────────────────────────────────────────────
// FTS5 virtual table  — lead_search
// ─────────────────────────────────────────────────────────────────────────────
// Drift doesn't generate FTS5 tables natively; the virtual table and its
// triggers are created in a migration / onCreate callback using raw SQL.
// See AppDatabase.onCreate() in database.dart.
