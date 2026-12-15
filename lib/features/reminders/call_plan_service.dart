import '../../core/db/call_plan_repository.dart';
import '../../core/db/database.dart';
import '../../core/db/leads_repository.dart';
import '../../core/pigeon/call_log_api.g.dart';
import '../../features/parser/phone_match.dart';
import 'alarm_service.dart';
import 'schedule_models.dart';

// ─────────────────────────────────────────────────────────────────────────────
// CallPlanCallLogSyncResult
// ─────────────────────────────────────────────────────────────────────────────

class CallPlanCallLogSyncResult {
  const CallPlanCallLogSyncResult({
    required this.matchedCount,
    required this.stillPending,
    required this.markedComplete,
  });

  /// Leads newly marked CALLED because a device call matched their number.
  final int matchedCount;

  /// Queue rows still pending / no-answer after sync.
  final int stillPending;

  /// True when the schedule was auto-closed as DONE (queue cleared).
  final bool markedComplete;
}

// ─────────────────────────────────────────────────────────────────────────────
// CallPlanService
// ─────────────────────────────────────────────────────────────────────────────
//
// Coordinates between CallPlanRepository (DB) and AlarmService (native
// AlarmManager).  All call-plan schedule mutations go through here so the DB
// row, history trail, and native alarms stay in sync.
//
// ── Public surface ─────────────────────────────────────────────────────────
//
//  createAndSchedule(...)     → insert DB + main alarm + advance alarm
//  cancel(scheduleId)         → cancel alarms + delete DB row
//  reschedule(scheduleId, …)  → move trigger + re-arm alarms
//  closeWithReason(...)       → CLOSED + cancel alarms + history
//  complete(...)              → DONE when all leads resolved
//  syncOutcomesFromCallLog()  → mark CALLED from device call log, maybe DONE
//  deferRemaining(...)        → mark pending DEFERRED, spawn follow-up plan
//  markLeadOutcome(...)       → per-lead CALLED / SKIPPED / …
//  rescheduleAll()            → re-arm every open schedule (boot drain)
// ─────────────────────────────────────────────────────────────────────────────

class CallPlanService {
  CallPlanService({
    required CallPlanRepository callPlanRepo,
    required AlarmService alarmService,
    required LeadsRepository leadsRepo,
    CallLogApiClient? callLogClient,
  })  : _repo = callPlanRepo,
        _alarm = alarmService,
        _leads = leadsRepo,
        _callLog = callLogClient ?? CallLogApiClient();

  final CallPlanRepository _repo;
  final AlarmService _alarm;
  final LeadsRepository _leads;
  final CallLogApiClient _callLog;

  // ── Create ────────────────────────────────────────────────────────────────

  /// Create a DB schedule row, pin the chosen leads, and schedule alarms.
  ///
  /// Requires pinned [leadIds] and/or a [filterBusinessType] (defer follow-ups).
  Future<CallPlanSchedule> createAndSchedule({
    required int triggerAtMs,
    required List<String> leadIds,
    String? title,
    String? filterBusinessType,
    String? notes,
    String? parentScheduleId,
  }) async {
    final filter = filterBusinessType?.trim();
    if (leadIds.isEmpty && (filter == null || filter.isEmpty)) {
      throw ArgumentError(
        'A call plan requires at least one lead or a business-type filter',
      );
    }

    final schedule = await _repo.createSchedule(
      triggerAtMs: triggerAtMs,
      title: title,
      filterBusinessType: filter,
      notes: notes,
      parentScheduleId: parentScheduleId,
    );

    if (leadIds.isNotEmpty) {
      await _repo.setScheduleLeads(schedule.id, leadIds);
    }

    try {
      await _armAlarms(schedule);
    } catch (_) {
      // Don't leave an orphan DB row when the native alarm fails.
      await _repo.deleteSchedule(schedule.id);
      rethrow;
    }

    return schedule;
  }

  // ── Cancel ────────────────────────────────────────────────────────────────

  /// Cancel native alarms and delete the DB row for [scheduleId].
  Future<void> cancel(String scheduleId) async {
    final schedule = await _repo.getScheduleById(scheduleId);
    if (schedule == null) return;
    await _cancelAlarms(schedule.alarmId);
    await _repo.deleteSchedule(scheduleId);
  }

  // ── Reschedule ────────────────────────────────────────────────────────────

  /// Move an existing open schedule to a new trigger time.
  Future<CallPlanSchedule> reschedule({
    required String scheduleId,
    required int newTriggerAtMs,
  }) async {
    final existing = await _repo.getScheduleById(scheduleId);
    if (existing == null) {
      throw StateError('Schedule $scheduleId not found');
    }

    await _cancelAlarms(existing.alarmId);
    await _repo.rescheduleTrigger(scheduleId, newTriggerAtMs);
    final updated = await _repo.getScheduleById(scheduleId);
    if (updated == null) {
      throw StateError('Schedule $scheduleId missing after reschedule');
    }
    await _armAlarms(updated);
    return updated;
  }

  // ── Close / complete ──────────────────────────────────────────────────────

  /// Close the session with a reason (remaining leads stay as PENDING/SKIPPED).
  Future<void> closeWithReason({
    required String scheduleId,
    required String reason,
  }) async {
    final schedule = await _repo.getScheduleById(scheduleId);
    if (schedule == null) return;
    await _cancelAlarms(schedule.alarmId);
    await _repo.closeSchedule(scheduleId, reason: reason);
  }

  /// Mark the session DONE (typically when progress is complete).
  Future<void> complete({
    required String scheduleId,
    String reason = ScheduleCloseReason.completed,
  }) async {
    final schedule = await _repo.getScheduleById(scheduleId);
    if (schedule == null) return;
    await _cancelAlarms(schedule.alarmId);
    await _repo.markScheduleDone(scheduleId, reason: reason);
  }

  /// Mark pending leads CALLED when the device call log shows a call to their
  /// number on the plan's calendar day (from local midnight of [triggerAt]).
  ///
  /// When every queue row is resolved afterward, the schedule is marked DONE.
  Future<CallPlanCallLogSyncResult> syncOutcomesFromCallLog({
    required String scheduleId,
  }) async {
    final schedule = await _repo.getScheduleById(scheduleId);
    if (schedule == null) {
      return const CallPlanCallLogSyncResult(
        matchedCount: 0,
        stillPending: 0,
        markedComplete: false,
      );
    }

    final trigger = DateTime.fromMillisecondsSinceEpoch(schedule.triggerAt);
    final dayStart = DateTime(trigger.year, trigger.month, trigger.day);
    final sinceMs = dayStart.millisecondsSinceEpoch;

    final raw = await _callLog.getRecentCalls(sinceMs, 500);
    final entries = raw.whereType<CallLogEntry>().toList();

    final rows = await _repo.getLeadsForSchedule(scheduleId);
    var matchedCount = 0;

    for (final row in rows) {
      if (!LeadCallOutcome.staysInQueue(row.outcome)) continue;

      final phones = await _leads.getPhonesForLead(row.leadId);
      if (phones.isEmpty) continue;

      final hit = entries.any(
        (call) => phones.any(
          (phone) => PhoneMatch.sameSubscriber(phone.e164, call.e164),
        ),
      );
      if (!hit) continue;

      await _repo.setLeadOutcomeByLeadId(
        scheduleId: scheduleId,
        leadId: row.leadId,
        outcome: LeadCallOutcome.called,
        note: 'Matched from call log',
      );
      matchedCount++;
    }

    final progress = await _repo.getProgress(scheduleId);
    final stillPending = progress.remaining + progress.noAnswer;
    var markedComplete = false;
    if (progress.total > 0 && stillPending == 0) {
      await complete(scheduleId: scheduleId);
      markedComplete = true;
    }

    return CallPlanCallLogSyncResult(
      matchedCount: matchedCount,
      stillPending: stillPending,
      markedComplete: markedComplete,
    );
  }

  /// Activate a pending schedule when the user opens the session / alarm fires.
  ///
  /// [seedLeadIds] pins the resolved queue (filter / due-today) so progress
  /// tracking has a stable total for the session.
  Future<void> activate(
    String scheduleId, {
    List<String> seedLeadIds = const [],
  }) async {
    final schedule = await _repo.getScheduleById(scheduleId);
    if (schedule == null) return;

    final existing = await _repo.getLeadsForSchedule(scheduleId);
    if (existing.isEmpty && seedLeadIds.isNotEmpty) {
      await _repo.setScheduleLeads(scheduleId, seedLeadIds);
    }

    if (schedule.state == CallPlanState.pending) {
      await _repo.markScheduleActive(scheduleId);
    }
  }

  // ── Defer remaining ───────────────────────────────────────────────────────

  /// Move every still-PENDING lead onto a new call plan at [newTriggerAtMs].
  ///
  /// The source schedule is CLOSED with [ScheduleCloseReason.postponed] (or
  /// [closeReason]) and linked via [parentScheduleId] on the new plan.
  Future<CallPlanSchedule> deferRemaining({
    required String scheduleId,
    required int newTriggerAtMs,
    String closeReason = ScheduleCloseReason.postponed,
    String? notes,
  }) async {
    final source = await _repo.getScheduleById(scheduleId);
    if (source == null) {
      throw StateError('Schedule $scheduleId not found');
    }

    // Prefer pinned PENDING rows; if none pinned yet, caller should pass leads.
    final deferredLeadIds = await _repo.markRemainingDeferred(scheduleId);

    await _cancelAlarms(source.alarmId);
    await _repo.closeSchedule(scheduleId, reason: closeReason);

    if (deferredLeadIds.isEmpty &&
        (source.filterBusinessType == null ||
            source.filterBusinessType!.trim().isEmpty)) {
      return source;
    }

    final followUp = await createAndSchedule(
      triggerAtMs: newTriggerAtMs,
      leadIds: deferredLeadIds,
      filterBusinessType:
          deferredLeadIds.isEmpty ? source.filterBusinessType : null,
      notes: notes ??
          (source.notes == null
              ? 'Continued from earlier session'
              : 'Continued: ${source.notes}'),
      parentScheduleId: scheduleId,
    );
    return followUp;
  }

  // ── Lead outcomes ─────────────────────────────────────────────────────────

  Future<void> markLeadOutcome({
    required String scheduleId,
    required String leadId,
    required String outcome,
    String? note,
  }) {
    return _repo.setLeadOutcomeByLeadId(
      scheduleId: scheduleId,
      leadId: leadId,
      outcome: outcome,
      note: note,
    );
  }

  // ── Boot drain ────────────────────────────────────────────────────────────

  /// Re-arm every open call-plan schedule in the DB.
  Future<void> rescheduleAll() async {
    final open = await _repo.getPendingSchedules();
    final now = DateTime.now().millisecondsSinceEpoch;

    for (final schedule in open) {
      if (schedule.triggerAt <= now) {
        // Past due — leave ACTIVE so the user can open and work the queue,
        // but cancel stale alarms and mark active.
        await _cancelAlarms(schedule.alarmId);
        if (schedule.state == CallPlanState.pending) {
          await _repo.markScheduleActive(schedule.id);
        }
        continue;
      }

      await _armAlarms(schedule);
    }
  }

  // ── Alarms ────────────────────────────────────────────────────────────────

  Future<void> _armAlarms(CallPlanSchedule schedule) async {
    await _alarm.scheduleCallPlan(
      alarmId: schedule.alarmId,
      scheduleId: schedule.id,
      triggerAtMs: schedule.triggerAt,
      title: schedule.title,
      notes: schedule.notes,
    );

    final advanceAt =
        schedule.triggerAt - kScheduleAdvanceLead.inMilliseconds;
    final now = DateTime.now().millisecondsSinceEpoch;
    // Only arm advance alert if it is still in the future.
    if (advanceAt > now) {
      await _alarm.scheduleCallPlanAdvance(
        alarmId: _advanceAlarmId(schedule.alarmId),
        scheduleId: schedule.id,
        triggerAtMs: advanceAt,
        title: schedule.title,
        notes: schedule.notes,
      );
    }
  }

  Future<void> _cancelAlarms(String alarmId) async {
    await _alarm.cancelCallPlan(alarmId);
    await _alarm.cancelCallPlan(_advanceAlarmId(alarmId));
  }

  static String _advanceAlarmId(String alarmId) => '$alarmId:advance';
}
