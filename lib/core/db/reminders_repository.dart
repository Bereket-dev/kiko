import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../db/database.dart';

// ─────────────────────────────────────────────────────────────────────────────
// RemindersRepository
// ─────────────────────────────────────────────────────────────────────────────

class RemindersRepository {
  RemindersRepository(this._db);

  final AppDatabase _db;
  final _uuid = const Uuid();

  // ── Create ────────────────────────────────────────────────────────────────

  Future<Reminder> createReminder({
    required String leadId,
    required int dueAtMs,
    String? notes,
  }) async {
    return _db.transaction(() async {
      final alarmId = _uuid.v4();
      final now = DateTime.now().millisecondsSinceEpoch;
      final rowId = await _db.into(_db.reminders).insert(
            RemindersCompanion.insert(
              leadId: leadId,
              alarmId: alarmId,
              dueAt: dueAtMs,
              notes: Value(notes),
              createdAt: now,
            ),
          );
      await _db.rebuildLeadFts(leadId);
      return (_db.select(_db.reminders)
            ..where((t) => t.id.equals(rowId)))
          .getSingle();
    });
  }

  // ── Read ──────────────────────────────────────────────────────────────────

  Future<Reminder?> getPendingReminderForLead(String leadId) {
    return (_db.select(_db.reminders)
          ..where((t) =>
              t.leadId.equals(leadId) & t.state.equals('PENDING'))
          ..limit(1))
        .getSingleOrNull();
  }

  Stream<Reminder?> watchPendingReminderForLead(String leadId) {
    return (_db.select(_db.reminders)
          ..where((t) =>
              t.leadId.equals(leadId) & t.state.equals('PENDING'))
          ..limit(1))
        .watch()
        .map((rows) => rows.isEmpty ? null : rows.first);
  }

  Future<Reminder?> getReminderById(int id) {
    return (_db.select(_db.reminders)
          ..where((t) => t.id.equals(id))
          ..limit(1))
        .getSingleOrNull();
  }

  Future<List<Reminder>> getPendingReminders() {
    return (_db.select(_db.reminders)
          ..where((t) => t.state.equals('PENDING'))
          ..orderBy([(t) => OrderingTerm.asc(t.dueAt)]))
        .get();
  }

  Stream<List<Reminder>> watchPendingReminders() {
    return (_db.select(_db.reminders)
          ..where((t) => t.state.equals('PENDING'))
          ..orderBy([(t) => OrderingTerm.asc(t.dueAt)]))
        .watch();
  }

  // ── Update ────────────────────────────────────────────────────────────────

  Future<void> markFired(int reminderId) async {
    await (_db.update(_db.reminders)
          ..where((t) => t.id.equals(reminderId)))
        .write(const RemindersCompanion(state: Value('FIRED')));
  }

  Future<void> markDismissed(int reminderId) async {
    await (_db.update(_db.reminders)
          ..where((t) => t.id.equals(reminderId)))
        .write(const RemindersCompanion(state: Value('DISMISSED')));
  }

  Future<Reminder> rescheduleReminder(int reminderId, int newDueAtMs) async {
    final alarmId = _uuid.v4();
    await (_db.update(_db.reminders)
          ..where((t) => t.id.equals(reminderId)))
        .write(RemindersCompanion(
          alarmId: Value(alarmId),
          dueAt: Value(newDueAtMs),
          state: const Value('PENDING'),
        ));
    return (_db.select(_db.reminders)
          ..where((t) => t.id.equals(reminderId)))
        .getSingle();
  }

  Future<void> updateNotes(int reminderId, String? notes) async {
    await _db.transaction(() async {
      final rem = await getReminderById(reminderId);
      await (_db.update(_db.reminders)
            ..where((t) => t.id.equals(reminderId)))
          .write(RemindersCompanion(notes: Value(notes)));
      if (rem != null) {
        await _db.rebuildLeadFts(rem.leadId);
      }
    });
  }

  // ── Delete ────────────────────────────────────────────────────────────────

  Future<void> deleteReminder(int reminderId) async {
    await _db.transaction(() async {
      final rem = await getReminderById(reminderId);
      await (_db.delete(_db.reminders)
            ..where((t) => t.id.equals(reminderId)))
          .go();
      if (rem != null) {
        await _db.rebuildLeadFts(rem.leadId);
      }
    });
  }
}
