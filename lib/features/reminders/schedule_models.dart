// ─────────────────────────────────────────────────────────────────────────────
// Schedule domain constants — call-plan outcomes, close reasons, history events
// ─────────────────────────────────────────────────────────────────────────────

/// Per-lead outcome inside a call-plan session.
abstract final class LeadCallOutcome {
  static const pending = 'PENDING';
  static const called = 'CALLED';
  static const skipped = 'SKIPPED';
  static const deferred = 'DEFERRED';
  static const noAnswer = 'NO_ANSWER';

  static const all = <String>[
    pending,
    called,
    skipped,
    deferred,
    noAnswer,
  ];

  static bool isResolved(String outcome) =>
      outcome != pending;

  /// Still actionable in the live queue (pending or waiting on a retry).
  static bool staysInQueue(String outcome) =>
      outcome == pending || outcome == noAnswer;

  static String label(String outcome) {
    switch (outcome) {
      case called:
        return 'Called';
      case skipped:
        return 'Skipped';
      case deferred:
        return 'Deferred';
      case noAnswer:
        return 'No answer';
      case pending:
      default:
        return 'Pending';
    }
  }

  /// Notes written when a No-answer outcome schedules a retry reminder.
  static const noAnswerRetryNote = 'No answer — retry';

  static bool isNoAnswerRetryNote(String? notes) {
    if (notes == null || notes.isEmpty) return false;
    final n = notes.trim().toLowerCase();
    return n.startsWith('no answer');
  }
}

/// Schedule lifecycle state.
abstract final class CallPlanState {
  static const pending = 'PENDING';
  static const active = 'ACTIVE';
  static const done = 'DONE';
  static const closed = 'CLOSED';

  static bool isOpen(String state) =>
      state == pending || state == active;

  static bool isHistorical(String state) =>
      state == done || state == closed;
}

/// Preset reasons when closing a session with remaining leads unfinished.
abstract final class ScheduleCloseReason {
  static const completed = 'COMPLETED';
  static const ranOutOfTime = 'RAN_OUT_OF_TIME';
  static const noResponse = 'NO_RESPONSE';
  static const postponed = 'POSTPONED';
  static const cancelled = 'CANCELLED';
  static const other = 'OTHER';

  static const presets = <({String key, String label})>[
    (key: completed, label: 'All calls done'),
    (key: ranOutOfTime, label: 'Ran out of time'),
    (key: noResponse, label: 'Leads not responding'),
    (key: postponed, label: 'Postponed / will resume later'),
    (key: cancelled, label: 'Cancelled'),
    (key: other, label: 'Other'),
  ];

  static String label(String? key) {
    if (key == null || key.isEmpty) return 'Closed';
    for (final p in presets) {
      if (p.key == key) return p.label;
    }
    return key;
  }
}

/// History event types persisted for month/year review.
abstract final class CallPlanHistoryEvent {
  static const created = 'CREATED';
  static const activated = 'ACTIVATED';
  static const rescheduled = 'RESCHEDULED';
  static const leadOutcome = 'LEAD_OUTCOME';
  static const deferred = 'DEFERRED';
  static const closed = 'CLOSED';
  static const done = 'DONE';
}

/// How far ahead of [triggerAt] to fire the advance "get ready" alarm.
const Duration kScheduleAdvanceLead = Duration(minutes: 30);

// ─────────────────────────────────────────────────────────────────────────────
// CallPlanTitle — smart naming helper
// ─────────────────────────────────────────────────────────────────────────────
//
// Resolves the display title for a call-plan schedule so that multiple plans
// on the same day are clearly distinguishable at a glance.
//
// Resolution order:
//   1. Use the stored [title] if it was set by the user.
//   2. Auto-generate from the trigger time:
//        • time-of-day bucket  (Morning / Afternoon / Evening)
//        • 12-hour clock time  e.g. "9:00 AM"
//      → "Morning Call Plan · 9:00 AM"
//
// The auto-generated form never repeats if two plans are at different times,
// and falls back gracefully even when only a date is available.
// ─────────────────────────────────────────────────────────────────────────────

abstract final class CallPlanTitle {
  /// Returns the best display title for a plan.
  ///
  /// Pass the stored [title] from the DB (may be null/empty) and the
  /// [triggerAt] epoch-ms timestamp.
  static String resolve({
    required String? title,
    required int triggerAtMs,
  }) {
    if (title != null && title.trim().isNotEmpty) return title.trim();
    return autoGenerate(triggerAtMs);
  }

  /// Generates a time-contextual title: "Morning Call Plan · 9:00 AM".
  static String autoGenerate(int triggerAtMs) {
    final dt = DateTime.fromMillisecondsSinceEpoch(triggerAtMs);
    final bucket = _timeBucket(dt.hour);
    final timeStr = _formatTime(dt);
    return '$bucket Call Plan · $timeStr';
  }

  /// Generates a placeholder hint for the create-screen text field.
  /// Shows what the auto-title would be for the currently selected time.
  static String placeholder(int triggerAtMs) {
    return autoGenerate(triggerAtMs);
  }

  static String _timeBucket(int hour) {
    if (hour < 12) return 'Morning';
    if (hour < 17) return 'Afternoon';
    return 'Evening';
  }

  static String _formatTime(DateTime dt) {
    final hour = dt.hour;
    final minute = dt.minute;
    final period = hour < 12 ? 'AM' : 'PM';
    final h = hour % 12 == 0 ? 12 : hour % 12;
    final m = minute.toString().padLeft(2, '0');
    return '$h:$m $period';
  }
}

/// Snapshot of progress for a schedule (called / remaining / total).
class ScheduleProgress {
  const ScheduleProgress({
    required this.called,
    required this.remaining,
    required this.total,
    this.skipped = 0,
    this.deferred = 0,
    this.noAnswer = 0,
  });

  final int called;
  final int remaining;
  final int total;
  final int skipped;
  final int deferred;
  final int noAnswer;

  int get resolved => total - remaining;

  double get ratio => total == 0 ? 0.0 : called / total;

  int get percent => (ratio * 100).round();
}
