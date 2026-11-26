import '../../core/pigeon/alarms_api.g.dart';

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
  }) {
    return _client.scheduleAlarm(
      ScheduledAlarm(
        alarmId:    alarmId,
        triggerAtMs: dueAtMs,
        routeUri:   '/leads/$leadId',
        title:      'Reminder: $leadName',
        body:       notes?.isNotEmpty == true ? notes! : 'Tap to open lead.',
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
    String? notes,
  }) {
    return _client.scheduleAlarm(
      ScheduledAlarm(
        alarmId:    alarmId,
        triggerAtMs: triggerAtMs,
        routeUri:   '/call-plan/$scheduleId',
        title:      'Call Plan',
        body:       notes?.isNotEmpty == true ? notes! : 'Time to make your calls.',
      ),
    );
  }

  /// Cancel the native alarm for a call-plan schedule.
  Future<void> cancelCallPlan(String alarmId) => _client.cancelAlarm(alarmId);

  // ── Bulk ops ──────────────────────────────────────────────────────────────

  /// Cancel every Kiko alarm (used only in factory-reset / data-wipe flows).
  Future<void> cancelAll() => _client.cancelAllAlarms();
}
