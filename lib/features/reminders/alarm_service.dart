import '../../core/pigeon/alarms_api.g.dart';
import 'schedule_models.dart';

// ─────────────────────────────────────────────────────────────────────────────
// AlarmService
// ─────────────────────────────────────────────────────────────────────────────
//
// Thin layer between the reminder / call-plan business logic and the native
// AlarmManager via the Pigeon-generated AlarmsApiClient.
//
// Tests pass a mock [AlarmsApiClient] via the constructor.
// Production code uses the default no-arg constructor which creates a real
// client bound to the default binary messenger.
// ─────────────────────────────────────────────────────────────────────────────

class AlarmService {
  AlarmService({AlarmsApiClient? client})
      : _client = client ?? AlarmsApiClient();

  final AlarmsApiClient _client;

  // ── Reminder alarms ───────────────────────────────────────────────────────

  /// Schedule a native alarm for a lead reminder.
  Future<void> scheduleReminder({
    required String alarmId,
    required String leadId,
    required int dueAtMs,
    required String leadName,
    String? notes,
    String? phoneNumber,
  }) {
    return _client.scheduleAlarm(
      ScheduledAlarm(
        alarmId: alarmId,
        triggerAtMs: dueAtMs,
        routeUri: '/leads/$leadId',
        title: 'Reminder: $leadName',
        body: notes?.isNotEmpty == true ? notes! : 'Tap to open lead.',
        phoneNumber: phoneNumber,
      ),
    );
  }

  /// Cancel the native alarm for a reminder.
  Future<void> cancelReminder(String alarmId) => _client.cancelAlarm(alarmId);

  // ── Call-plan alarms ──────────────────────────────────────────────────────

  /// Schedule a native alarm for a call-plan session.
  Future<void> scheduleCallPlan({
    required String alarmId,
    required String scheduleId,
    required int triggerAtMs,
    String? title,
    String? notes,
  }) {
    final displayTitle = CallPlanTitle.resolve(
      title: title,
      triggerAtMs: triggerAtMs,
    );
    return _client.scheduleAlarm(
      ScheduledAlarm(
        alarmId: alarmId,
        triggerAtMs: triggerAtMs,
        routeUri: '/call-plan/$scheduleId',
        title: displayTitle,
        body: notes?.isNotEmpty == true ? notes! : 'Time to make your calls.',
      ),
    );
  }

  /// Advance "get ready" alarm ~30 minutes before the main call-plan alarm.
  Future<void> scheduleCallPlanAdvance({
    required String alarmId,
    required String scheduleId,
    required int triggerAtMs,
    String? title,
    String? notes,
  }) {
    final displayTitle = CallPlanTitle.resolve(
      title: title,
      triggerAtMs: triggerAtMs,
    );
    return _client.scheduleAlarm(
      ScheduledAlarm(
        alarmId: alarmId,
        triggerAtMs: triggerAtMs,
        routeUri: '/call-plan/$scheduleId',
        title: '$displayTitle — starting soon',
        body: notes?.isNotEmpty == true
            ? 'Starting soon — $notes'
            : 'Your call plan starts in about 30 minutes. Review your queue.',
      ),
    );
  }

  /// Cancel the native alarm for a call-plan schedule.
  Future<void> cancelCallPlan(String alarmId) => _client.cancelAlarm(alarmId);

  // ── Bulk ops ──────────────────────────────────────────────────────────────

  /// Cancel every Kiko alarm (used only in factory-reset / data-wipe flows).
  Future<void> cancelAll() => _client.cancelAllAlarms();
}
