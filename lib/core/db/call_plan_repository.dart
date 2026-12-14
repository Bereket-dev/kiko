import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../features/reminders/schedule_models.dart';
import '../db/database.dart';

// ─────────────────────────────────────────────────────────────────────────────
// CallPlanRepository
// ─────────────────────────────────────────────────────────────────────────────

class CallPlanRepository {
  CallPlanRepository(this._db);

  final AppDatabase _db;
  final _uuid = const Uuid();

  // ── Schedules ─────────────────────────────────────────────────────────────

  Future<CallPlanSchedule> createSchedule({
    required int triggerAtMs,
    String? title,
    String? filterBusinessType,
    String? notes,
    String? parentScheduleId,
  }) async {
    final id = _uuid.v4();
    final alarmId = _uuid.v4();
    final now = DateTime.now().millisecondsSinceEpoch;

    await _db.into(_db.callPlanSchedules).insert(
          CallPlanSchedulesCompanion.insert(
            id: id,
            alarmId: alarmId,
            triggerAt: triggerAtMs,
            title: Value(title),
            filterBusinessType: Value(filterBusinessType),
            notes: Value(notes),
            parentScheduleId: Value(parentScheduleId),
            createdAt: now,
            updatedAt: Value(now),
          ),
        );

    await _appendHistory(
      scheduleId: id,
      eventType: CallPlanHistoryEvent.created,
      detail: parentScheduleId != null
          ? 'Deferred from $parentScheduleId'
          : notes,
    );

    return (_db.select(_db.callPlanSchedules)
          ..where((t) => t.id.equals(id)))
        .getSingle();
  }

  Future<CallPlanSchedule?> getScheduleById(String id) {
    return (_db.select(_db.callPlanSchedules)
          ..where((t) => t.id.equals(id)))
        .getSingleOrNull();
  }

  Stream<CallPlanSchedule?> watchScheduleById(String id) {
    return (_db.select(_db.callPlanSchedules)
          ..where((t) => t.id.equals(id)))
        .watch()
        .map((rows) => rows.isEmpty ? null : rows.first);
  }

  Future<List<CallPlanSchedule>> getPendingSchedules() {
    return (_db.select(_db.callPlanSchedules)
          ..where((t) =>
              t.state.equals(CallPlanState.pending) |
              t.state.equals(CallPlanState.active))
          ..orderBy([(t) => OrderingTerm.asc(t.triggerAt)]))
        .get();
  }

  Stream<List<CallPlanSchedule>> watchOpenSchedules() {
    return (_db.select(_db.callPlanSchedules)
          ..where((t) =>
              t.state.equals(CallPlanState.pending) |
              t.state.equals(CallPlanState.active))
          ..orderBy([(t) => OrderingTerm.asc(t.triggerAt)]))
        .watch();
  }

  /// Historical (DONE / CLOSED) schedules overlapping [fromMs, toMs].
  Stream<List<CallPlanSchedule>> watchSchedulesInRange({
    required int fromMs,
    required int toMs,
  }) {
    return (_db.select(_db.callPlanSchedules)
          ..where((t) =>
              t.triggerAt.isBiggerOrEqualValue(fromMs) &
              t.triggerAt.isSmallerOrEqualValue(toMs))
          ..orderBy([(t) => OrderingTerm.desc(t.triggerAt)]))
        .watch();
  }

  Future<List<CallPlanSchedule>> getSchedulesInRange({
    required int fromMs,
    required int toMs,
  }) {
    return (_db.select(_db.callPlanSchedules)
          ..where((t) =>
              t.triggerAt.isBiggerOrEqualValue(fromMs) &
              t.triggerAt.isSmallerOrEqualValue(toMs))
          ..orderBy([(t) => OrderingTerm.desc(t.triggerAt)]))
        .get();
  }

  Future<void> markScheduleActive(String id) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await (_db.update(_db.callPlanSchedules)..where((t) => t.id.equals(id)))
        .write(CallPlanSchedulesCompanion(
          state: const Value(CallPlanState.active),
          updatedAt: Value(now),
        ));
    await _appendHistory(
      scheduleId: id,
      eventType: CallPlanHistoryEvent.activated,
    );
  }

  Future<void> markScheduleDone(String id, {String? reason}) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await (_db.update(_db.callPlanSchedules)..where((t) => t.id.equals(id)))
        .write(CallPlanSchedulesCompanion(
          state: const Value(CallPlanState.done),
          closeReason: Value(reason ?? ScheduleCloseReason.completed),
          closedAt: Value(now),
          updatedAt: Value(now),
        ));
    await _appendHistory(
      scheduleId: id,
      eventType: CallPlanHistoryEvent.done,
      detail: reason ?? ScheduleCloseReason.completed,
    );
  }

  Future<void> closeSchedule(String id, {required String reason}) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await (_db.update(_db.callPlanSchedules)..where((t) => t.id.equals(id)))
        .write(CallPlanSchedulesCompanion(
          state: const Value(CallPlanState.closed),
          closeReason: Value(reason),
          closedAt: Value(now),
          updatedAt: Value(now),
        ));
    await _appendHistory(
      scheduleId: id,
      eventType: CallPlanHistoryEvent.closed,
      detail: reason,
    );
  }

  Future<void> rescheduleTrigger(String id, int newTriggerAtMs) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final alarmId = _uuid.v4();
    await (_db.update(_db.callPlanSchedules)..where((t) => t.id.equals(id)))
        .write(CallPlanSchedulesCompanion(
          alarmId: Value(alarmId),
          triggerAt: Value(newTriggerAtMs),
          state: const Value(CallPlanState.pending),
          closeReason: const Value(null),
          closedAt: const Value(null),
          updatedAt: Value(now),
        ));
    await _appendHistory(
      scheduleId: id,
      eventType: CallPlanHistoryEvent.rescheduled,
      detail: 'Moved to $newTriggerAtMs',
    );
  }

  Future<void> deleteSchedule(String id) async {
    await (_db.delete(_db.callPlanSchedules)..where((t) => t.id.equals(id)))
        .go();
  }

  // ── Chosen leads ──────────────────────────────────────────────────────────

  Future<void> setScheduleLeads(
    String scheduleId,
    List<String> leadIds,
  ) async {
    await _db.transaction(() async {
      await (_db.delete(_db.callPlanLeads)
            ..where((t) => t.scheduleId.equals(scheduleId)))
          .go();

      for (final (i, leadId) in leadIds.indexed) {
        await _db.into(_db.callPlanLeads).insert(
              CallPlanLeadsCompanion.insert(
                scheduleId: scheduleId,
                leadId: leadId,
                position: Value(i),
              ),
            );
      }
    });
  }

  /// Append leads without wiping existing rows (used when deferring).
  Future<void> appendScheduleLeads(
    String scheduleId,
    List<String> leadIds,
  ) async {
    if (leadIds.isEmpty) return;
    final existing = await getLeadsForSchedule(scheduleId);
    var position = existing.isEmpty
        ? 0
        : existing.map((e) => e.position).reduce((a, b) => a > b ? a : b) + 1;
    final seen = existing.map((e) => e.leadId).toSet();

    await _db.transaction(() async {
      for (final leadId in leadIds) {
        if (!seen.add(leadId)) continue;
        await _db.into(_db.callPlanLeads).insert(
              CallPlanLeadsCompanion.insert(
                scheduleId: scheduleId,
                leadId: leadId,
                position: Value(position++),
              ),
            );
      }
    });
  }

  Future<List<CallPlanLead>> getLeadsForSchedule(String scheduleId) {
    return (_db.select(_db.callPlanLeads)
          ..where((t) => t.scheduleId.equals(scheduleId))
          ..orderBy([(t) => OrderingTerm.asc(t.position)]))
        .get();
  }

  Stream<List<CallPlanLead>> watchLeadsForSchedule(String scheduleId) {
    return (_db.select(_db.callPlanLeads)
          ..where((t) => t.scheduleId.equals(scheduleId))
          ..orderBy([(t) => OrderingTerm.asc(t.position)]))
        .watch();
  }

  /// Lead IDs still pending inside any open (PENDING/ACTIVE) call plan.
  Future<Set<String>> getLeadIdsInOpenPlans() async {
    final open = await getPendingSchedules();
    if (open.isEmpty) return {};
    final scheduleIds = open.map((s) => s.id).toList();
    final rows = await (_db.select(_db.callPlanLeads)
          ..where((t) =>
              t.scheduleId.isIn(scheduleIds) &
              t.outcome.equals(LeadCallOutcome.pending)))
        .get();
    return rows.map((r) => r.leadId).toSet();
  }

  /// Business types already targeted by an open plan's type filter (no pin list).
  Future<Set<String>> getOpenPlanBusinessTypeFilters() async {
    final open = await getPendingSchedules();
    return open
        .map((s) => s.filterBusinessType?.trim())
        .whereType<String>()
        .where((t) => t.isNotEmpty)
        .toSet();
  }

  Future<ScheduleProgress> getProgress(String scheduleId) async {
    final rows = await getLeadsForSchedule(scheduleId);
    return progressFromRows(rows);
  }

  Stream<ScheduleProgress> watchProgress(String scheduleId) {
    return watchLeadsForSchedule(scheduleId).map(progressFromRows);
  }

  static ScheduleProgress progressFromRows(List<CallPlanLead> rows) {
    if (rows.isEmpty) {
      return const ScheduleProgress(called: 0, remaining: 0, total: 0);
    }
    var called = 0;
    var remaining = 0;
    var skipped = 0;
    var deferred = 0;
    var noAnswer = 0;
    for (final row in rows) {
      switch (row.outcome) {
        case LeadCallOutcome.called:
          called++;
        case LeadCallOutcome.skipped:
          skipped++;
        case LeadCallOutcome.deferred:
          deferred++;
        case LeadCallOutcome.noAnswer:
          noAnswer++;
        default:
          remaining++;
      }
    }
    return ScheduleProgress(
      called: called,
      remaining: remaining,
      total: rows.length,
      skipped: skipped,
      deferred: deferred,
      noAnswer: noAnswer,
    );
  }

  Future<void> markLeadDone(int callPlanLeadId) =>
      setLeadOutcome(callPlanLeadId, LeadCallOutcome.called);

  Future<void> setLeadOutcome(
    int callPlanLeadId,
    String outcome, {
    String? note,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final row = await (_db.select(_db.callPlanLeads)
          ..where((t) => t.id.equals(callPlanLeadId)))
        .getSingleOrNull();
    if (row == null) return;

    await (_db.update(_db.callPlanLeads)
          ..where((t) => t.id.equals(callPlanLeadId)))
        .write(CallPlanLeadsCompanion(
          outcome: Value(outcome),
          outcomeNote: Value(note),
          outcomeAt: Value(now),
        ));

    await (_db.update(_db.callPlanSchedules)
          ..where((t) => t.id.equals(row.scheduleId)))
        .write(CallPlanSchedulesCompanion(updatedAt: Value(now)));

    await _appendHistory(
      scheduleId: row.scheduleId,
      eventType: CallPlanHistoryEvent.leadOutcome,
      leadId: row.leadId,
      detail: note == null || note.isEmpty
          ? outcome
          : '$outcome · $note',
    );
  }

  Future<void> setLeadOutcomeByLeadId({
    required String scheduleId,
    required String leadId,
    required String outcome,
    String? note,
  }) async {
    final rows = await getLeadsForSchedule(scheduleId);
    CallPlanLead? row;
    for (final r in rows) {
      if (r.leadId == leadId) {
        row = r;
        break;
      }
    }
    if (row == null) {
      // Lead may be from filter/due-today (no CallPlanLead row yet) — pin it.
      final now = DateTime.now().millisecondsSinceEpoch;
      final id = await _db.into(_db.callPlanLeads).insert(
            CallPlanLeadsCompanion.insert(
              scheduleId: scheduleId,
              leadId: leadId,
              position: Value(rows.length),
              outcome: Value(outcome),
              outcomeNote: Value(note),
              outcomeAt: Value(now),
            ),
          );
      await _appendHistory(
        scheduleId: scheduleId,
        eventType: CallPlanHistoryEvent.leadOutcome,
        leadId: leadId,
        detail: outcome,
      );
      // Touch schedule updatedAt.
      await (_db.update(_db.callPlanSchedules)
            ..where((t) => t.id.equals(scheduleId)))
          .write(CallPlanSchedulesCompanion(updatedAt: Value(now)));
      assert(id > 0);
      return;
    }
    await setLeadOutcome(row.id, outcome, note: note);
  }

  /// Mark every still-PENDING lead as DEFERRED (before moving them).
  Future<List<String>> markRemainingDeferred(String scheduleId) async {
    final rows = await getLeadsForSchedule(scheduleId);
    // Pending + no-answer retries are still actionable — take them along.
    final remaining = rows
        .where((r) => LeadCallOutcome.staysInQueue(r.outcome))
        .toList();
    final now = DateTime.now().millisecondsSinceEpoch;
    await _db.transaction(() async {
      for (final row in remaining) {
        await (_db.update(_db.callPlanLeads)
              ..where((t) => t.id.equals(row.id)))
            .write(CallPlanLeadsCompanion(
              outcome: const Value(LeadCallOutcome.deferred),
              outcomeAt: Value(now),
            ));
      }
    });
    if (remaining.isNotEmpty) {
      await _appendHistory(
        scheduleId: scheduleId,
        eventType: CallPlanHistoryEvent.deferred,
        detail: '${remaining.length} lead(s) deferred',
      );
    }
    return remaining.map((r) => r.leadId).toList();
  }

  // ── History ───────────────────────────────────────────────────────────────

  Future<void> _appendHistory({
    required String scheduleId,
    required String eventType,
    String? leadId,
    String? detail,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await _db.into(_db.callPlanHistory).insert(
          CallPlanHistoryCompanion.insert(
            scheduleId: scheduleId,
            eventType: eventType,
            leadId: Value(leadId),
            detail: Value(detail),
            createdAt: now,
          ),
        );
  }

  Future<List<CallPlanHistoryData>> getHistoryForSchedule(String scheduleId) {
    return (_db.select(_db.callPlanHistory)
          ..where((t) => t.scheduleId.equals(scheduleId))
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .get();
  }

  Stream<List<CallPlanHistoryData>> watchHistoryForSchedule(String scheduleId) {
    return (_db.select(_db.callPlanHistory)
          ..where((t) => t.scheduleId.equals(scheduleId))
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .watch();
  }

  /// All history events whose [createdAt] falls in [fromMs, toMs].
  Stream<List<CallPlanHistoryData>> watchHistoryInRange({
    required int fromMs,
    required int toMs,
  }) {
    return (_db.select(_db.callPlanHistory)
          ..where((t) =>
              t.createdAt.isBiggerOrEqualValue(fromMs) &
              t.createdAt.isSmallerOrEqualValue(toMs))
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .watch();
  }

  // ── Dismissed numbers ─────────────────────────────────────────────────────

  Future<void> dismissNumber(String e164) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await _db.into(_db.dismissedNumbers).insertOnConflictUpdate(
          DismissedNumbersCompanion.insert(e164: e164, dismissedAt: now),
        );
  }

  Future<bool> isNumberDismissed(String e164) async {
    final row = await (_db.select(_db.dismissedNumbers)
          ..where((t) => t.e164.equals(e164)))
        .getSingleOrNull();
    return row != null;
  }

  Future<void> clearDismissedNumbers() async {
    await _db.delete(_db.dismissedNumbers).go();
  }

  Future<List<DismissedNumber>> getAllDismissedNumbers() {
    return _db.select(_db.dismissedNumbers).get();
  }
}
