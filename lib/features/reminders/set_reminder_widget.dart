import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/db/database.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/widgets/app_content_container.dart';
import 'schedule_permissions.dart';
import 'schedule_time_presets.dart';

// ─────────────────────────────────────────────────────────────────────────────
// SetReminderWidget
// ─────────────────────────────────────────────────────────────────────────────
//
// Modal bottom sheet that lets the user set (or edit) a one-time reminder for
// a lead.
//
// Returns `true` when a reminder was saved, `false` when dismissed without save.
// When [required] is true, Cancel / barrier dismiss is blocked unless the user
// confirms they want to abandon without a follow-up.
// ─────────────────────────────────────────────────────────────────────────────

Future<bool> showSetReminderSheet({
  required BuildContext context,
  required WidgetRef ref,
  required String leadId,
  required String leadName,
  Reminder? existing,
  bool required = false,
  String? initialNotes,
  DateTime? initialDueAt,
}) async {
  final result = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    isDismissible: !required,
    enableDrag: !required,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => ProviderScope(
      // ignore: deprecated_member_use
      parent: ProviderScope.containerOf(context),
      child: _SetReminderSheet(
        leadId: leadId,
        leadName: leadName,
        existing: existing,
        required: required,
        initialNotes: initialNotes,
        initialDueAt: initialDueAt,
      ),
    ),
  );
  return result ?? false;
}

// ─────────────────────────────────────────────────────────────────────────────
// _SetReminderSheet
// ─────────────────────────────────────────────────────────────────────────────

class _SetReminderSheet extends ConsumerStatefulWidget {
  const _SetReminderSheet({
    required this.leadId,
    required this.leadName,
    this.existing,
    this.required = false,
    this.initialNotes,
    this.initialDueAt,
  });

  final String leadId;
  final String leadName;
  final Reminder? existing;
  final bool required;
  final String? initialNotes;
  final DateTime? initialDueAt;

  @override
  ConsumerState<_SetReminderSheet> createState() => _SetReminderSheetState();
}

class _SetReminderSheetState extends ConsumerState<_SetReminderSheet> {
  late DateTime _selectedDate;
  late TimeOfDay _selectedTime;
  late TextEditingController _notesCtrl;

  bool _saving = false;

  @override
  void initState() {
    super.initState();

    final initial = widget.existing != null
        ? DateTime.fromMillisecondsSinceEpoch(widget.existing!.dueAt)
        : (widget.initialDueAt ?? DateTime.now().add(const Duration(hours: 1)));

    _selectedDate = DateTime(initial.year, initial.month, initial.day);
    _selectedTime = TimeOfDay.fromDateTime(initial);
    _notesCtrl = TextEditingController(
      text: widget.existing?.notes ?? widget.initialNotes ?? '',
    );
  }

  @override
  void dispose() {
    _notesCtrl.dispose();
    super.dispose();
  }

  DateTime get _combinedDateTime => DateTime(
        _selectedDate.year,
        _selectedDate.month,
        _selectedDate.day,
        _selectedTime.hour,
        _selectedTime.minute,
      );

  bool get _isInFuture => _combinedDateTime.isAfter(DateTime.now());

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365 * 5)),
    );
    if (picked != null) setState(() => _selectedDate = picked);
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _selectedTime,
    );
    if (picked != null) setState(() => _selectedTime = picked);
  }

  Future<void> _save() async {
    if (!_isInFuture || _saving) return;
    setState(() => _saving = true);

    try {
      final perms = await ensureSchedulePermissions(
        context: context,
        ref: ref,
      );

      final service = ref.read(reminderServiceProvider);
      final dueAtMs = _combinedDateTime.millisecondsSinceEpoch;
      final notes =
          _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim();

      if (widget.existing != null) {
        await service.reschedule(
          reminderId: widget.existing!.id,
          newDueAtMs: dueAtMs,
          leadName: widget.leadName,
          notes: notes,
        );
      } else {
        await service.createAndSchedule(
          leadId: widget.leadId,
          leadName: widget.leadName,
          dueAtMs: dueAtMs,
          notes: notes,
        );
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              scheduleSuccessMessage(
                isCallPlan: false,
                hasExactAlarms: perms.hasExactAlarms,
                hasNotifications: perms.hasNotifications,
              ),
            ),
          ),
        );
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(scheduleFailureMessage(e))),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _applyPreset(DateTime dt) {
    setState(() {
      _selectedDate = DateTime(dt.year, dt.month, dt.day);
      _selectedTime = TimeOfDay(hour: dt.hour, minute: dt.minute);
    });
  }

  Future<void> _delete() async {
    if (widget.existing == null || _saving) return;
    if (widget.required) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('A follow-up reminder is required for open deals.'),
        ),
      );
      return;
    }
    setState(() => _saving = true);

    try {
      await ref.read(reminderServiceProvider).cancel(widget.existing!.id);
      if (mounted) Navigator.of(context).pop(false);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to remove reminder: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _onCancel() async {
    if (!widget.required) {
      Navigator.of(context).pop(false);
      return;
    }
    final abandon = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Skip follow-up?'),
        content: const Text(
          'This lead is still open. Without a reminder it will appear under '
          'Needs follow-up on the Leads list.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Keep editing'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Skip for now'),
          ),
        ],
      ),
    );
    if (abandon == true && mounted) {
      Navigator.of(context).pop(false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final media = MediaQuery.of(context);

    final dateLabel =
        MaterialLocalizations.of(context).formatMediumDate(_selectedDate);
    final timeLabel = _selectedTime.format(context);

    return PopScope(
      canPop: !widget.required,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || !widget.required) return;
        await _onCancel();
      },
      child: AppContentContainer(
        child: Padding(
          padding: EdgeInsets.only(
            left: AppSpacing.lg,
            right: AppSpacing.lg,
            top: AppSpacing.md,
            bottom: media.viewInsets.bottom + AppSpacing.xl,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Handle bar
              Center(
                child: Container(
                  width: 32,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: AppSpacing.md),
                  decoration: BoxDecoration(
                    color: cs.outlineVariant,
                    borderRadius: AppRadii.borderPill,
                  ),
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.existing != null
                          ? 'Edit Reminder'
                          : (widget.required
                              ? 'Schedule follow-up'
                              : 'Set Reminder'),
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  if (widget.existing != null && !widget.required)
                    IconButton(
                      icon:
                          Icon(Icons.delete_outline_rounded, color: cs.error),
                      tooltip: 'Remove reminder',
                      onPressed: _saving ? null : _delete,
                    ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                'for ${widget.leadName}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: cs.onSurfaceVariant),
              ),
              if (widget.required) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'Pick when to call this lead again. Open deals need a planned reminder.',
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: cs.onSurfaceVariant),
                ),
              ],
              const SizedBox(height: AppSpacing.lg),

              SchedulePresetChips(onSelected: _applyPreset),
              const SizedBox(height: AppSpacing.md),

              _PickerTile(
                icon: Icons.calendar_today_rounded,
                value: dateLabel,
                onTap: _pickDate,
              ),
              const SizedBox(height: AppSpacing.sm),
              _PickerTile(
                icon: Icons.schedule_rounded,
                value: timeLabel,
                onTap: _pickTime,
              ),
              const SizedBox(height: AppSpacing.md),

              TextField(
                controller: _notesCtrl,
                decoration: InputDecoration(
                  hintText: 'Remind me to…',
                  filled: true,
                  fillColor:
                      cs.surfaceContainerHighest.withValues(alpha: 0.45),
                  border: OutlineInputBorder(
                    borderRadius: AppRadii.borderMd,
                    borderSide: BorderSide(color: cs.outlineVariant),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: AppRadii.borderMd,
                    borderSide: BorderSide(color: cs.outlineVariant),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.lg,
                    vertical: AppSpacing.md,
                  ),
                ),
                minLines: 3,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
              ),
              const SizedBox(height: AppSpacing.sm),

              if (!_isInFuture)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                  child: Text(
                    'Please choose a future date/time.',
                    style: TextStyle(color: cs.error, fontSize: 12),
                  ),
                ),
              const SizedBox(height: AppSpacing.lg),

              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _saving ? null : _onCancel,
                      child: Text(widget.required ? 'Skip' : 'Cancel'),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: FilledButton(
                      onPressed: (_isInFuture && !_saving) ? _save : null,
                      child: _saving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(widget.existing != null
                              ? 'Update Reminder'
                              : 'Save Reminder'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _PickerTile
// ─────────────────────────────────────────────────────────────────────────────

class _PickerTile extends StatelessWidget {
  const _PickerTile({
    required this.icon,
    required this.value,
    required this.onTap,
  });

  final IconData icon;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: cs.outlineVariant.withValues(alpha: 0.8),
            ),
          ),
        ),
        child: Row(
          children: [
            Icon(icon, size: 20, color: cs.primary),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium,
              ),
            ),
            Icon(Icons.chevron_right_rounded,
                size: 18, color: cs.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}
