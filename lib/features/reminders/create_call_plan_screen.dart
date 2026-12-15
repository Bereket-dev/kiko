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

class CreateCallPlanScreen extends ConsumerStatefulWidget {
  const CreateCallPlanScreen({super.key});

  @override
  ConsumerState<CreateCallPlanScreen> createState() =>
      _CreateCallPlanScreenState();
}

class _CreateCallPlanScreenState extends ConsumerState<CreateCallPlanScreen> {
  late DateTime _selectedDate;
  late TimeOfDay _selectedTime;
  final Set<String> _selectedLeadIds = {};
  String? _filterBusinessType;
  final TextEditingController _titleCtrl = TextEditingController();
  final TextEditingController _notesCtrl = TextEditingController();
  bool _saving = false;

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

  DateTime get _combinedDateTime => DateTime(
        _selectedDate.year,
        _selectedDate.month,
        _selectedDate.day,
        _selectedTime.hour,
        _selectedTime.minute,
      );

  bool get _isInFuture => _combinedDateTime.isAfter(DateTime.now());
  bool get _hasLeads => _selectedLeadIds.isNotEmpty;
  bool get _canSave => _isInFuture && _hasLeads && !_saving;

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

    final statusMap =
        ref.read(leadPickerStatusProvider).valueOrNull ?? {};
    final types = await ref.read(businessTypesProvider.future);

    if (!mounted) return;

    final result = await showModalBottomSheet<({
      Set<String> leadIds,
      String? businessType,
    })>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _LeadPickerSheet(
        leads: leads,
        businessTypes: types,
        initialSelectedIds: _selectedLeadIds,
        initialBusinessType: _filterBusinessType,
        statusMap: statusMap,
      ),
    );

    if (result != null) {
      setState(() {
        _selectedLeadIds
          ..clear()
          ..addAll(result.leadIds);
        _filterBusinessType = result.businessType;
      });
    }
  }

  Future<void> _save() async {
    if (!_canSave) return;
    setState(() => _saving = true);
    try {
      final perms = await ensureSchedulePermissions(
        context: context,
        ref: ref,
      );
      final service = ref.read(callPlanServiceProvider);
      await service.createAndSchedule(
        triggerAtMs: _combinedDateTime.millisecondsSinceEpoch,
        title: _titleCtrl.text.trim().isEmpty ? null : _titleCtrl.text.trim(),
        leadIds: _selectedLeadIds.toList(),
        filterBusinessType: _filterBusinessType,
        notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final dateLabel =
        MaterialLocalizations.of(context).formatMediumDate(_selectedDate);
    final timeLabel = _selectedTime.format(context);

    // Summary label for the leads/filter row.
    String leadsLabel;
    if (_selectedLeadIds.isNotEmpty && _filterBusinessType != null) {
      leadsLabel =
          '${_selectedLeadIds.length} leads · $_filterBusinessType';
    } else if (_selectedLeadIds.isNotEmpty) {
      leadsLabel =
          '${_selectedLeadIds.length} lead${_selectedLeadIds.length == 1 ? '' : 's'} selected';
    } else if (_filterBusinessType != null) {
      leadsLabel = 'Filter: $_filterBusinessType';
    } else {
      leadsLabel = 'Tap to select leads';
    }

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

            // ── LEADS & FILTER ───────────────────────────────────────────────
            AppSectionCard(
              header: 'LEADS (REQUIRED)',
              child: InkWell(
                onTap: _openLeadPicker,
                borderRadius: AppRadii.borderMd,
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(vertical: AppSpacing.sm),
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
                              'Choose Leads / Filter',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              leadsLabel,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: (_selectedLeadIds.isNotEmpty ||
                                        _filterBusinessType != null)
                                    ? cs.primary
                                    : cs.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (_selectedLeadIds.isNotEmpty ||
                          _filterBusinessType != null)
                        IconButton(
                          icon: Icon(Icons.clear_rounded,
                              size: 18, color: cs.onSurfaceVariant),
                          tooltip: 'Clear selection',
                          onPressed: () => setState(() {
                            _selectedLeadIds.clear();
                            _filterBusinessType = null;
                          }),
                        )
                      else
                        Icon(Icons.chevron_right_rounded,
                            color: cs.onSurfaceVariant),
                    ],
                  ),
                ),
              ),
            ),
            if (!_hasLeads) ...[
              const SizedBox(height: AppSpacing.xs),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
                child: Row(
                  children: [
                    Icon(Icons.info_outline_rounded, size: 14, color: cs.error),
                    const SizedBox(width: AppSpacing.xs),
                    Text(
                      'At least one lead is required to schedule a call plan.',
                      style: theme.textTheme.labelSmall
                          ?.copyWith(color: cs.error),
                    ),
                  ],
                ),
              ),
            ],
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
// _LeadPickerSheet — full-screen bottom sheet with search, type chips,
//                    bulk-select, and active-plan / reminder badges
// ─────────────────────────────────────────────────────────────────────────────

class _LeadPickerSheet extends StatefulWidget {
  const _LeadPickerSheet({
    required this.leads,
    required this.businessTypes,
    required this.initialSelectedIds,
    required this.initialBusinessType,
    required this.statusMap,
  });

  final List<Lead> leads;
  final List<String> businessTypes;
  final Set<String> initialSelectedIds;
  final String? initialBusinessType;
  final Map<String, LeadPickerStatus> statusMap;

  @override
  State<_LeadPickerSheet> createState() => _LeadPickerSheetState();
}

class _LeadPickerSheetState extends State<_LeadPickerSheet> {
  late final Set<String> _selected;
  String? _activeType; // null = no filter
  String _query = '';
  final _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _selected = Set.from(widget.initialSelectedIds);
    _activeType = widget.initialBusinessType;
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  // ── Derived ────────────────────────────────────────────────────────────────

  List<Lead> get _filtered {
    var list = widget.leads;
    if (_activeType != null) {
      list = list
          .where((l) =>
              l.businessType?.toLowerCase() == _activeType!.toLowerCase())
          .toList();
    }
    if (_query.isNotEmpty) {
      final q = _query.toLowerCase();
      list = list
          .where((l) =>
              l.name.toLowerCase().contains(q) ||
              (l.businessType?.toLowerCase().contains(q) ?? false))
          .toList();
    }
    return list;
  }

  List<Lead> get _visibleLeads => _filtered;

  bool get _allVisibleSelected =>
      _visibleLeads.isNotEmpty &&
      _visibleLeads.every((l) => _selected.contains(l.id));

  void _toggleSelectAll() {
    setState(() {
      if (_allVisibleSelected) {
        for (final l in _visibleLeads) {
          _selected.remove(l.id);
        }
      } else {
        for (final l in _visibleLeads) {
          _selected.add(l.id);
        }
      }
    });
  }

  void _selectByType(String type) {
    final typeLeads =
        widget.leads.where((l) => l.businessType == type).toList();
    final allSelected = typeLeads.every((l) => _selected.contains(l.id));
    setState(() {
      if (allSelected) {
        for (final l in typeLeads) {
          _selected.remove(l.id);
        }
      } else {
        for (final l in typeLeads) {
          _selected.add(l.id);
        }
      }
    });
  }

  int _typeSelectedCount(String type) => widget.leads
      .where((l) => l.businessType == type && _selected.contains(l.id))
      .length;

  void _confirm() {
    Navigator.pop(context, (
      leadIds: Set<String>.from(_selected),
      businessType: _activeType,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final visible = _visibleLeads;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.92,
      minChildSize: 0.5,
      maxChildSize: 1.0,
      builder: (_, scrollCtrl) {
        return Column(
          children: [
            // ── Handle + header ──────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg, AppSpacing.sm, AppSpacing.md, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Choose Leads',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _selected.isEmpty ? null : _confirm,
                    child: Text(
                      _selected.isEmpty
                          ? 'Select leads'
                          : 'Done (${_selected.length})',
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),

            // ── Search ───────────────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, 0),
              child: TextField(
                controller: _searchCtrl,
                autofocus: false,
                decoration: InputDecoration(
                  hintText: 'Search by name or business type…',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: _query.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear_rounded),
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() => _query = '');
                          },
                        )
                      : null,
                  isDense: true,
                  border: OutlineInputBorder(
                    borderRadius: AppRadii.borderMd,
                  ),
                  filled: true,
                  fillColor: cs.surfaceContainerLowest,
                ),
                onChanged: (v) => setState(() => _query = v.trim()),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),

            // ── Business-type chips ──────────────────────────────────────────
            if (widget.businessTypes.isNotEmpty) ...[
              SizedBox(
                height: 36,
                child: ListView(
                  padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.lg),
                  scrollDirection: Axis.horizontal,
                  children: [
                    // "All" chip
                    Padding(
                      padding:
                          const EdgeInsets.only(right: AppSpacing.xs),
                      child: FilterChip(
                        label: const Text('All'),
                        selected: _activeType == null,
                        onSelected: (_) =>
                            setState(() => _activeType = null),
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                    ...widget.businessTypes.map((type) {
                      final count = _typeSelectedCount(type);
                      final isActive = _activeType == type;
                      return Padding(
                        padding: const EdgeInsets.only(right: AppSpacing.xs),
                        child: _TypeBulkChip(
                          label: type,
                          selectedCount: count,
                          totalCount: widget.leads
                              .where((l) => l.businessType == type)
                              .length,
                          isActiveFilter: isActive,
                          onFilter: () => setState(() {
                            _activeType = isActive ? null : type;
                          }),
                          onBulkSelect: () => _selectByType(type),
                        ),
                      );
                    }),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
            ],

            // ── Select-all bar ───────────────────────────────────────────────
            if (visible.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.lg, vertical: 0),
                child: Row(
                  children: [
                    Text(
                      '${visible.length} lead${visible.length == 1 ? '' : 's'}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: _toggleSelectAll,
                      icon: Icon(
                        _allVisibleSelected
                            ? Icons.deselect_rounded
                            : Icons.select_all_rounded,
                        size: 16,
                      ),
                      label: Text(
                        _allVisibleSelected ? 'Deselect all' : 'Select all',
                        style: const TextStyle(fontSize: 12),
                      ),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.sm),
                      ),
                    ),
                  ],
                ),
              ),

            const Divider(height: 1),

            // ── Lead list ────────────────────────────────────────────────────
            Expanded(
              child: visible.isEmpty
                  ? Center(
                      child: Text(
                        'No leads match.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    )
                  : ListView.separated(
                      controller: scrollCtrl,
                      itemCount: visible.length,
                      separatorBuilder: (_, _) =>
                          const Divider(height: 1, indent: 56),
                      itemBuilder: (_, i) {
                        final lead = visible[i];
                        final checked = _selected.contains(lead.id);
                        final status =
                            widget.statusMap[lead.id];
                        return _LeadPickerRow(
                          lead: lead,
                          checked: checked,
                          status: status,
                          onToggle: () => setState(() {
                            if (checked) {
                              _selected.remove(lead.id);
                            } else {
                              _selected.add(lead.id);
                            }
                          }),
                        );
                      },
                    ),
            ),

            // ── Bottom action bar ────────────────────────────────────────────
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, AppSpacing.sm),
                child: Row(
                  children: [
                    if (_selected.isNotEmpty) ...[
                      OutlinedButton.icon(
                        icon: const Icon(Icons.clear_all_rounded, size: 16),
                        label: const Text('Clear'),
                        onPressed: () =>
                            setState(() => _selected.clear()),
                        style: OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                    ],
                    Expanded(
                      child: FilledButton(
                        onPressed: _selected.isEmpty ? null : _confirm,
                        child: Text(
                          _selected.isEmpty
                              ? 'Select at least one lead'
                              : 'Confirm ${_selected.length} lead${_selected.length == 1 ? '' : 's'}',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _TypeBulkChip — business-type chip with filter + bulk-select on long-press
// ─────────────────────────────────────────────────────────────────────────────

class _TypeBulkChip extends StatelessWidget {
  const _TypeBulkChip({
    required this.label,
    required this.selectedCount,
    required this.totalCount,
    required this.isActiveFilter,
    required this.onFilter,
    required this.onBulkSelect,
  });

  final String label;
  final int selectedCount;
  final int totalCount;
  final bool isActiveFilter;
  final VoidCallback onFilter;
  final VoidCallback onBulkSelect;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final hasSelection = selectedCount > 0;

    return GestureDetector(
      onLongPress: onBulkSelect,
      child: FilterChip(
        label: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label),
            if (hasSelection) ...[
              const SizedBox(width: 4),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: cs.primary,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$selectedCount',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: cs.onPrimary,
                  ),
                ),
              ),
            ],
          ],
        ),
        selected: isActiveFilter,
        onSelected: (_) => onFilter(),
        visualDensity: VisualDensity.compact,
        tooltip:
            'Tap to filter · Long-press to select all $totalCount $label leads',
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _LeadPickerRow — single lead row with checkbox + status badges
// ─────────────────────────────────────────────────────────────────────────────

class _LeadPickerRow extends StatelessWidget {
  const _LeadPickerRow({
    required this.lead,
    required this.checked,
    required this.status,
    required this.onToggle,
  });

  final Lead lead;
  final bool checked;
  final LeadPickerStatus? status;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final leadStatus = LeadStatus.fromDb(lead.status);

    return InkWell(
      onTap: onToggle,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        child: Row(
          children: [
            Checkbox(
              value: checked,
              onChanged: (_) => onToggle(),
              visualDensity: VisualDensity.compact,
            ),
            const SizedBox(width: AppSpacing.xs),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          lead.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      // ── Active-plan indicator ──────────────────────────────
                      if (status?.hasActivePlan == true) ...[
                        const SizedBox(width: AppSpacing.xs),
                        Tooltip(
                          message: 'Already in an active call plan',
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 5, vertical: 2),
                            decoration: BoxDecoration(
                              color: cs.tertiaryContainer,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.phone_in_talk_rounded,
                                    size: 10,
                                    color: cs.onTertiaryContainer),
                                const SizedBox(width: 2),
                                Text(
                                  'Plan',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: cs.onTertiaryContainer,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                      // ── Reminder indicator ─────────────────────────────────
                      if (status?.hasPendingReminder == true) ...[
                        const SizedBox(width: AppSpacing.xs),
                        Tooltip(
                          message: 'Has a pending reminder',
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 5, vertical: 2),
                            decoration: BoxDecoration(
                              color: cs.secondaryContainer,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.alarm_rounded,
                                    size: 10,
                                    color: cs.onSecondaryContainer),
                                const SizedBox(width: 2),
                                Text(
                                  'Reminder',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: cs.onSecondaryContainer,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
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
            const SizedBox(width: AppSpacing.sm),
            AppStatusPill(status: leadStatus),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _PickerTile — date / time picker tile
// ─────────────────────────────────────────────────────────────────────────────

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