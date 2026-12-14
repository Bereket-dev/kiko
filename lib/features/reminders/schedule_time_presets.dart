import 'package:flutter/material.dart';

import '../../core/models/lead_status.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Workday schedule presets
// ─────────────────────────────────────────────────────────────────────────────
//
// Common "standard day" times for call plans and reminders. Presets that would
// land in the past are rolled forward to the next calendar day.
// ─────────────────────────────────────────────────────────────────────────────

/// Default near-retry delay after a Call Plan **No answer** outcome.
const Duration kNoAnswerRetryDelay = Duration(minutes: 30);

/// Statuses that still need a follow-up reminder (deal not closed).
bool isOpenDealStatus(String statusDbValue) {
  final s = LeadStatus.fromDb(statusDbValue);
  return s != LeadStatus.won && s != LeadStatus.lost;
}

bool isClosedDealStatus(String statusDbValue) =>
    !isOpenDealStatus(statusDbValue);

class ScheduleTimePreset {
  const ScheduleTimePreset({
    required this.label,
    required this.resolve,
  });

  final String label;
  final DateTime Function(DateTime now) resolve;
}

/// Next occurrence of [hour]:[minute] on [day], or the following day if past.
DateTime _atOrNextDay(DateTime now, DateTime day, int hour, int minute) {
  var candidate = DateTime(day.year, day.month, day.day, hour, minute);
  if (!candidate.isAfter(now)) {
    final next = day.add(const Duration(days: 1));
    candidate = DateTime(next.year, next.month, next.day, hour, minute);
  }
  return candidate;
}

/// Presets for a typical sales workday (local device time).
List<ScheduleTimePreset> workdaySchedulePresets() {
  return [
    ScheduleTimePreset(
      label: 'In 30 min',
      resolve: (now) {
        final t = now.add(kNoAnswerRetryDelay);
        return DateTime(t.year, t.month, t.day, t.hour, t.minute);
      },
    ),
    ScheduleTimePreset(
      label: 'In 1 hour',
      resolve: (now) {
        final t = now.add(const Duration(hours: 1));
        // Snap to the next whole minute so the picker looks clean.
        return DateTime(t.year, t.month, t.day, t.hour, t.minute);
      },
    ),
    ScheduleTimePreset(
      label: 'This morning · 9:00',
      resolve: (now) => _atOrNextDay(now, now, 9, 0),
    ),
    ScheduleTimePreset(
      label: 'This afternoon · 14:00',
      resolve: (now) => _atOrNextDay(now, now, 14, 0),
    ),
    ScheduleTimePreset(
      label: 'Tomorrow · 9:00',
      resolve: (now) {
        final tomorrow = now.add(const Duration(days: 1));
        return DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 9, 0);
      },
    ),
  ];
}

/// Compact chip row for applying [workdaySchedulePresets].
class SchedulePresetChips extends StatelessWidget {
  const SchedulePresetChips({
    super.key,
    required this.onSelected,
  });

  final ValueChanged<DateTime> onSelected;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final presets = workdaySchedulePresets();
    final now = DateTime.now();

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final preset in presets)
          ActionChip(
            label: Text(preset.label),
            onPressed: () => onSelected(preset.resolve(now)),
            backgroundColor: cs.surfaceContainerHighest.withValues(alpha: 0.55),
            side: BorderSide(color: cs.outlineVariant),
            visualDensity: VisualDensity.compact,
          ),
      ],
    );
  }
}
