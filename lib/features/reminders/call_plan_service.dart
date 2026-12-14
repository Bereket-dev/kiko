import '../../core/db/call_plan_repository.dart';
import '../../core/db/database.dart';
import 'alarm_service.dart';
import 'schedule_models.dart';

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
//  deferRemaining(...)        → mark pending DEFERRED, spawn follow-up plan
//  markLeadOutcome(...)       → per-lead CALLED / SKIPPED / …
//  rescheduleAll()            → re-arm every open schedule (boot drain)
// ─────────────────────────────────────────────────────────────────────────────

class CallPlanService {
  CallPlanService({
    required CallPlanRepository callPlanRepo,
    required AlarmService alarmService,
  })  : _repo = callPlanRepo,
        _alarm = alarmService;

  final CallPlanRepository _repo;
  final AlarmService _alarm;

  // ── Create ────────────────────────────────────────────────────────────────

  /// Create a DB schedule row, optionally pin chosen leads, and schedule alarms.
  Future<CallPlanSchedule> createAndSchedule({
    required int triggerAtMs,
    String? title,
    List<String> leadIds = const [],
    String? filterBusinessType,
    String? notes,
    String? parentScheduleId,
  }) async {
    final schedule = await _repo.createSchedule(
      triggerAtMs: triggerAtMs,
      title: title,
      filterBusinessType: filterBusinessType,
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
