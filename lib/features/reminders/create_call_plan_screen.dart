import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../core/db/database.dart';
import '../../core/models/lead_status.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_content_container.dart';
import '../../core/widgets/app_status_pill.dart';
import 'schedule_models.dart';
import 'schedule_permissions.dart';
import 'schedule_time_presets.dart';

// ─────────────────────────────────────────────────────────────────────────────
// CreateCallPlanScreen
// ─────────────────────────────────────────────────────────────────────────────
//
// Lets the user schedule a Call Plan session.
//
// Fields:
//   • Date + time picker  — when the alarm should fire
//   • Lead picker         — optionally choose specific leads (multi-select)
//   • Business-type filter — optionally filter to a business type
//   • Notes               — optional note shown in the notification
//
// Priority logic (per spec) is applied when the session fires in
// CallPlanScreen:
//   1. Chosen leads (if any were pinned here)
//   2. Business-type filter (if set)
//   3. Due-today leads (leads with a PENDING reminder due today)
//
// Usage:
//   context.push('/call-plan/new');
// ─────────────────────────────────────────────────────────────────────────────

class CreateCallPlanScreen extends ConsumerStatefulWidget {
  const CreateCallPlanScreen({super.key});

  @override
  ConsumerState<CreateCallPlanScreen> createState() =>
      _CreateCallPlanScreenState();
}

class _CreateCallPlanScreenState extends ConsumerState<CreateCallPlanScreen> {
  // ── State ─────────────────────────────────────────────────────────────────

  late DateTime _selectedDate;
  late TimeOfDay _selectedTime;

  /// Selected lead UUIDs to pin to this call plan.
  final Set<String> _selectedLeadIds = {};

  /// Currently set business-type filter (null = no filter).
  String? _filterBusinessType;

  final TextEditingController _titleCtrl = TextEditingController();
  final TextEditingController _notesCtrl = TextEditingController();
  bool _saving = false;

  // ── Init / dispose ────────────────────────────────────────────────────────

  @override
  void initState() {
    super.initState();
    final now = DateTime.now().add(const Duration(hours: 1));
    _selectedDate = DateTime(now.year, now.month, now.day);
    _selectedTime = TimeOfDay(hour: now.hour, minute: 0);
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  // ── Computed ──────────────────────────────────────────────────────────────

  DateTime get _combinedDateTime => DateTime(
        _selectedDate.year,
        _selectedDate.month,
        _selectedDate.day,
        _selectedTime.hour,
        _selectedTime.minute,
      );

  bool get _isInFuture => _combinedDateTime.isAfter(DateTime.now());

  bool get _canSave => _isInFuture && !_saving;

  // ── Date / time pickers ───────────────────────────────────────────────────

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

  // ── Lead picker ───────────────────────────────────────────────────────────

  Future<void> _openLeadPicker() async {
    final leadsAsync = ref.read(watchLeadsProvider);
    final leads = leadsAsync.valueOrNull ?? [];

    if (leads.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No leads found.')),
      );
      return;
    }

    final result = await showDialog<Set<String>>(
      context: context,
      builder: (_) => _LeadPickerDialog(
        leads: leads,
        initialSelected: _selectedLeadIds,
      ),
    );

    if (result != null) {
      setState(() {
        _selectedLeadIds
          ..clear()
          ..addAll(result);
        // Choosing specific leads removes the business-type filter since they
        // have different priority. User can still add a filter afterward.
      });
    }
  }

  // ── Business-type picker ──────────────────────────────────────────────────

  Future<void> _openBusinessTypePicker() async {
    final typesAsync = await ref.read(businessTypesProvider.future);

    if (typesAsync.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No business types found.')),
      );
      return;
    }

    if (!mounted) return;
    final result = await showDialog<String?>(
      context: context,
      builder: (_) => _BusinessTypePickerDialog(
        types: typesAsync,
        initial: _filterBusinessType,
      ),
    );

    if (result != null) {
      // result == '' means "clear filter"
      setState(() {
        _filterBusinessType = result.isEmpty ? null : result;
      });
    }
  }

  // ── Save ──────────────────────────────────────────────────────────────────

  Future<void> _save() async {
    if (!_canSave) return;
    setState(() => _saving = true);

    try {
      final perms = await ensureSchedulePermissions(
        context: context,
        ref: ref,
      );

      final service = ref.read(callPlanServiceProvider);
      final triggerAtMs = _combinedDateTime.millisecondsSinceEpoch;
      final notes =
          _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim();

      await service.createAndSchedule(
        triggerAtMs: triggerAtMs,
        title: _titleCtrl.text.trim().isEmpty ? null : _titleCtrl.text.trim(),
        leadIds: _selectedLeadIds.toList(),
        filterBusinessType: _filterBusinessType,
        notes: notes,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              scheduleSuccessMessage(
                isCallPlan: true,
                hasExactAlarms: perms.hasExactAlarms,
                hasNotifications: perms.hasNotifications,
              ),
            ),
          ),
        );
        context.pop();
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

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    final dateLabel =
        MaterialLocalizations.of(context).formatMediumDate(_selectedDate);
    final timeLabel = _selectedTime.format(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('New Call Plan'),
        actions: [
          TextButton(
            onPressed: _canSave ? _save : null,
            child: _saving
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Schedule'),
          ),
        ],
      ),
      body: AppContentContainer(
        child: ListView(
          padding: AppSpacing.screenPadding,
          children: [
            // ── SCHEDULE ────────────────────────────────────────────────────
            AppSectionCard(
              header: 'SCHEDULE',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'When',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: cs.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  SchedulePresetChips(onSelected: _applyPreset),
                  const SizedBox(height: AppSpacing.md),
                  Row(
                    children: [
                      Expanded(
                        child: _PickerTile(
                          icon: Icons.calendar_today_rounded,
                          label: 'Date',
                          value: dateLabel,
                          onTap: _pickDate,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: _PickerTile(
                          icon: Icons.access_time_rounded,
                          label: 'Time',
                          value: timeLabel,
                          onTap: _pickTime,
                        ),
                      ),
                    ],
                  ),
                  if (!_isInFuture) ...[
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'Please choose a future date/time.',
                      style: TextStyle(color: cs.error, fontSize: 12),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),

            // ── TITLE ────────────────────────────────────────────────────────
            AppSectionCard(
              header: 'TITLE (OPTIONAL)',
              child: TextField(
                controller: _titleCtrl,
                decoration: InputDecoration(
                  hintText: CallPlanTitle.placeholder(
                    _combinedDateTime.millisecondsSinceEpoch,
                  ),
                  border: const OutlineInputBorder(),
                  prefixIcon: const Icon(Icons.label_outline_rounded),
                  helperText: 'Leave blank to use the auto-generated title.',
                ),
                maxLength: 60,
                textCapitalization: TextCapitalization.sentences,
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(height: AppSpacing.md),

            // ── LEADS ───────────────────────────────────────────────────────
            AppSectionCard(
              header: 'LEADS (OPTIONAL)',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  InkWell(
                    onTap: _openLeadPicker,
                    borderRadius: AppRadii.borderMd,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                      child: Row(
                        children: [
                          Icon(Icons.people_outline_rounded,
                              size: 22, color: cs.primary),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Choose Leads',
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  _selectedLeadIds.isEmpty
                                      ? '0 leads selected — all matching leads will be included'
                                      : '${_selectedLeadIds.length} lead${_selectedLeadIds.length == 1 ? '' : 's'} selected',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(Icons.chevron_right_rounded,
                              color: cs.onSurfaceVariant),
                        ],
                      ),
                    ),
                  ),
                  if (_selectedLeadIds.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.sm),
                    _SelectedLeadChips(
                      selectedIds: _selectedLeadIds,
                      onRemove: (id) =>
                          setState(() => _selectedLeadIds.remove(id)),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),

            // ── FILTERS ─────────────────────────────────────────────────────
            AppSectionCard(
              header: 'FILTERS (OPTIONAL)',
              child: Column(
                children: [
                  InkWell(
                    onTap: _openBusinessTypePicker,
                    borderRadius: AppRadii.borderMd,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                      child: Row(
                        children: [
                          Icon(Icons.business_center_outlined,
                              size: 22, color: cs.primary),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Business Type',
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  _filterBusinessType ?? 'All types',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (_filterBusinessType != null)
                            IconButton(
                              icon: Icon(Icons.clear_rounded,
                                  size: 18, color: cs.onSurfaceVariant),
                              tooltip: 'Clear filter',
                              onPressed: () =>
                                  setState(() => _filterBusinessType = null),
                            )
                          else
                            Icon(Icons.expand_more_rounded,
                                color: cs.onSurfaceVariant),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),

            // ── NOTES ───────────────────────────────────────────────────────
            AppSectionCard(
              header: 'NOTES (OPTIONAL)',
              child: TextField(
                controller: _notesCtrl,
                decoration: const InputDecoration(
                  hintText: 'E.g. "Follow up on Q4 deals"',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.notes_rounded),
                ),
                minLines: 2,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
              ),
            ),
            const SizedBox(height: AppSpacing.xxl),

            // ── CTA ─────────────────────────────────────────────────────────
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                icon: _saving
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.alarm_add_rounded),
                label: const Text('Schedule Call Plan'),
                onPressed: _canSave ? _save : null,
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _SelectedLeadChips — compact chip row for chosen leads
// ─────────────────────────────────────────────────────────────────────────────

class _SelectedLeadChips extends ConsumerWidget {
  const _SelectedLeadChips({
    required this.selectedIds,
    required this.onRemove,
  });

  final Set<String> selectedIds;
  final void Function(String id) onRemove;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final leadsAsync = ref.watch(watchLeadsProvider);
    final allLeads = leadsAsync.valueOrNull ?? [];
    final selected =
        allLeads.where((l) => selectedIds.contains(l.id)).toList();

    if (selected.isEmpty) return const SizedBox.shrink();

    return Wrap(
      spacing: AppSpacing.xs,
      runSpacing: AppSpacing.xs,
      children: selected.map((lead) {
        return InputChip(
          label: Text(lead.name),
          onDeleted: () => onRemove(lead.id),
          visualDensity: VisualDensity.compact,
        );
      }).toList(),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _LeadPickerDialog — multi-select checklist of all active leads
// ─────────────────────────────────────────────────────────────────────────────

class _LeadPickerDialog extends StatefulWidget {
  const _LeadPickerDialog({
    required this.leads,
    required this.initialSelected,
  });

  final List<Lead> leads;
  final Set<String> initialSelected;

  @override
  State<_LeadPickerDialog> createState() => _LeadPickerDialogState();
}

class _LeadPickerDialogState extends State<_LeadPickerDialog> {
  late final Set<String> _selected;

  @override
  void initState() {
    super.initState();
    _selected = Set.from(widget.initialSelected);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Choose Leads'),
      shape: const RoundedRectangleBorder(borderRadius: AppRadii.borderXl),
      contentPadding: const EdgeInsets.only(top: AppSpacing.sm),
      content: SizedBox(
        width: double.maxFinite,
        height: 400,
        child: ListView.separated(
          itemCount: widget.leads.length,
          separatorBuilder: (_, _) => const Divider(height: 1),
          itemBuilder: (context, i) {
            final lead = widget.leads[i];
            final checked = _selected.contains(lead.id);
            final status = LeadStatus.fromDb(lead.status);
            final theme = Theme.of(context);
            final cs = theme.colorScheme;
            return InkWell(
              onTap: () => setState(() {
                if (checked) {
                  _selected.remove(lead.id);
                } else {
                  _selected.add(lead.id);
                }
              }),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.sm,
                ),
                child: Row(
                  children: [
                    Checkbox(
                      value: checked,
                      onChanged: (_) => setState(() {
                        if (checked) {
                          _selected.remove(lead.id);
                        } else {
                          _selected.add(lead.id);
                        }
                      }),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            lead.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (lead.businessType != null)
                            Text(
                              lead.businessType!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                        ],
                      ),
                    ),
                    AppStatusPill(status: status),
                  ],
                ),
              ),
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, null),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _selected),
          child: Text(_selected.isEmpty ? 'No leads' : 'Confirm (${_selected.length})'),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _BusinessTypePickerDialog — single-select list of existing business types
// ─────────────────────────────────────────────────────────────────────────────

class _BusinessTypePickerDialog extends StatelessWidget {
  const _BusinessTypePickerDialog({
    required this.types,
    required this.initial,
  });

  final List<String> types;
  final String? initial;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Filter by business type'),
      shape: const RoundedRectangleBorder(borderRadius: AppRadii.borderXl),
      contentPadding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _TypeOption(
                label: 'All types',
                selected: (initial ?? '').isEmpty,
                onTap: () => Navigator.pop(context, ''),
              ),
              const Divider(height: 1),
              ...types.map(
                (t) => _TypeOption(
                  label: t,
                  selected: initial == t,
                  onTap: () => Navigator.pop(context, t),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, null),
          child: const Text('Cancel'),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Small helper widgets
// ─────────────────────────────────────────────────────────────────────────────

class _TypeOption extends StatelessWidget {
  const _TypeOption({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.md,
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
            if (selected)
              Icon(Icons.check_circle_rounded, size: 20, color: cs.primary),
          ],
        ),
      ),
    );
  }
}

class _PickerTile extends StatelessWidget {
  const _PickerTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: AppRadii.borderMd,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: cs.surfaceContainerLowest,
          border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
          borderRadius: AppRadii.borderMd,
        ),
        child: Row(
          children: [
            Icon(icon, size: 20, color: cs.primary),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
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
