import '../../core/db/database.dart';
import '../../core/db/leads_repository.dart';
import '../../core/db/reminders_repository.dart';
import 'alarm_service.dart';

// ─────────────────────────────────────────────────────────────────────────────
// ReminderService
// ─────────────────────────────────────────────────────────────────────────────
//
// Coordinates between RemindersRepository (DB) and AlarmService (native
// AlarmManager).  All reminder mutations go through here so the DB row and
// the native alarm always stay in sync.
// ─────────────────────────────────────────────────────────────────────────────

class ReminderService {
  ReminderService({
    required RemindersRepository remindersRepo,
    required AlarmService alarmService,
    LeadsRepository? leadsRepo,
  })  : _repo = remindersRepo,
        _alarm = alarmService,
        _leads = leadsRepo;

  final RemindersRepository _repo;
  final AlarmService _alarm;
  final LeadsRepository? _leads;

  // ── Create ────────────────────────────────────────────────────────────────

  /// Create a DB reminder row and schedule the native alarm.
  ///
  /// Replaces any existing PENDING reminder for [leadId] (one-per-lead rule):
  /// the old native alarm is cancelled first.
  Future<Reminder> createAndSchedule({
    required String leadId,
    required String leadName,
    required int dueAtMs,
    String? notes,
    String? phoneNumber,
  }) async {
    final existing = await _repo.getPendingReminderForLead(leadId);
    if (existing != null) {
      await _alarm.cancelReminder(existing.alarmId);
      await _repo.deleteReminder(existing.id);
    }

    final reminder = await _repo.createReminder(
      leadId: leadId,
      dueAtMs: dueAtMs,
      notes: notes,
    );

    try {
      await _alarm.scheduleReminder(
        alarmId: reminder.alarmId,
        leadId: leadId,
        dueAtMs: dueAtMs,
        leadName: leadName,
        notes: notes,
        phoneNumber: phoneNumber ?? await _primaryPhoneFor(leadId),
      );
    } catch (_) {
      await _repo.deleteReminder(reminder.id);
      rethrow;
    }

    return reminder;
  }

  // ── Cancel ────────────────────────────────────────────────────────────────

  Future<void> cancel(int reminderId) async {
    final reminder = await _getById(reminderId);
    if (reminder == null) return;
    await _alarm.cancelReminder(reminder.alarmId);
    await _repo.markDismissed(reminderId);
  }

  Future<void> cancelForLead(String leadId) async {
    final existing = await _repo.getPendingReminderForLead(leadId);
    if (existing == null) return;
    await cancel(existing.id);
  }

  // ── Reschedule ────────────────────────────────────────────────────────────

  Future<Reminder> reschedule({
    required int reminderId,
    required int newDueAtMs,
    required String leadName,
    String? notes,
    String? phoneNumber,
  }) async {
    final old = await _getById(reminderId);
    if (old != null) {
      await _alarm.cancelReminder(old.alarmId);
    }

    final updated = await _repo.rescheduleReminder(reminderId, newDueAtMs);

    await _alarm.scheduleReminder(
      alarmId: updated.alarmId,
      leadId: updated.leadId,
      dueAtMs: newDueAtMs,
      leadName: leadName,
      notes: notes ?? updated.notes,
      phoneNumber: phoneNumber ?? await _primaryPhoneFor(updated.leadId),
    );

    return updated;
  }

  // ── Boot drain ────────────────────────────────────────────────────────────

  Future<void> rescheduleAll({Map<String, String> leadNames = const {}}) async {
    final pending = await _repo.getPendingReminders();
    final now = DateTime.now().millisecondsSinceEpoch;

    for (final reminder in pending) {
      if (reminder.dueAt <= now) {
        await _repo.markFired(reminder.id);
        continue;
      }

      final name = leadNames[reminder.leadId] ?? 'Lead';
      await _alarm.scheduleReminder(
        alarmId: reminder.alarmId,
        leadId: reminder.leadId,
        dueAtMs: reminder.dueAt,
        leadName: name,
        notes: reminder.notes,
        phoneNumber: await _primaryPhoneFor(reminder.leadId),
      );
    }
  }

  // ── Internal ──────────────────────────────────────────────────────────────

  Future<Reminder?> _getById(int id) => _repo.getReminderById(id);

  Future<String?> _primaryPhoneFor(String leadId) async {
    final leads = _leads;
    if (leads == null) return null;
    try {
      final phones = await leads.getPhonesForLead(leadId);
      if (phones.isEmpty) return null;
      final primary = phones.where((p) => p.isPrimary).firstOrNull ?? phones.first;
      return primary.e164;
    } catch (_) {
      return null;
    }
  }
}
