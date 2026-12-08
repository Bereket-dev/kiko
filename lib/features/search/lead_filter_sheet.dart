import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/models/lead_status.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/widgets/app_content_container.dart';
import 'lead_filter.dart';

/// Modal bottom sheet for configuring advanced lead search and filters.
class LeadFilterSheet extends StatefulWidget {
  const LeadFilterSheet({super.key, required this.initial});

  final LeadFilter initial;

  static Future<LeadFilter?> show(BuildContext context, LeadFilter current) {
    return showModalBottomSheet<LeadFilter>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.xl)),
      ),
      builder: (_) => LeadFilterSheet(initial: current),
    );
  }

  @override
  State<LeadFilterSheet> createState() => _LeadFilterSheetState();
}

class _LeadFilterSheetState extends State<LeadFilterSheet> {
  late LeadFilter _filter;
  static final _dateFmt = DateFormat('dd MMM yyyy');

  @override
  void initState() {
    super.initState();
    _filter = widget.initial;
  }

  Future<void> _pickDateRange(
    BuildContext context, {
    required DateRangeMs current,
    required ValueChanged<DateRangeMs> onPicked,
  }) async {
    final initial = DateTimeRange(
      start: current.startMs != null
          ? DateTime.fromMillisecondsSinceEpoch(current.startMs!)
          : DateTime.now().subtract(const Duration(days: 30)),
      end: current.endMs != null
          ? DateTime.fromMillisecondsSinceEpoch(current.endMs!)
          : DateTime.now(),
    );

    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      initialDateRange: initial,
    );

    if (picked != null) {
      onPicked(DateRangeMs(
        startMs: picked.start.millisecondsSinceEpoch,
        endMs: picked.end
            .copyWith(hour: 23, minute: 59, second: 59)
            .millisecondsSinceEpoch,
      ));
    }
  }

  String _formatRange(DateRangeMs r) {
    if (r.startMs != null && r.endMs != null) {
      return '${_dateFmt.format(DateTime.fromMillisecondsSinceEpoch(r.startMs!))} – '
          '${_dateFmt.format(DateTime.fromMillisecondsSinceEpoch(r.endMs!))}';
    }
    return 'Any';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return DraggableScrollableSheet(
      initialChildSize: 0.75,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      expand: false,
      builder: (ctx, scrollController) {
        return AppContentContainer(
          maxWidth: 540,
          child: Column(
            children: [
              // Handle
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: cs.outlineVariant,
                    borderRadius: AppRadii.borderPill,
                  ),
                ),
              ),
              // Header
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg,
                  vertical: AppSpacing.xs,
                ),
                child: Row(
                  children: [
                    Text(
                      'Filters',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: () => setState(() => _filter = LeadFilter.empty),
                      child: const Text('Clear all'),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              // Body
              Expanded(
                child: ListView(
                  controller: scrollController,
                  padding: AppSpacing.screenPadding,
                  children: [
                    // Status
                    _sectionLabel(theme, 'Status'),
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.xs,
                      children: LeadStatus.values.map((s) {
                        final selected = _filter.statuses.contains(s);
                        final isDark =
                            Theme.of(context).brightness == Brightness.dark;
                        final colors =
                            AppStatusColors.forStatus(s, isDark: isDark);
                        return FilterChip(
                          label: Text(s.label),
                          selected: selected,
                          selectedColor: colors.background,
                          checkmarkColor: colors.foreground,
                          labelStyle: TextStyle(
                            color: selected ? colors.foreground : null,
                          ),
                          onSelected: (v) => setState(() {
                            final set = {..._filter.statuses};
                            v ? set.add(s) : set.remove(s);
                            _filter = _filter.copyWith(statuses: set);
                          }),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: AppSpacing.lg),

                    // Source
                    _sectionLabel(theme, 'Source'),
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.xs,
                      children: LeadSource.values.map((s) {
                        final selected = _filter.sources.contains(s);
                        return FilterChip(
                          label: Text(s.label),
                          selected: selected,
                          onSelected: (v) => setState(() {
                            final set = {..._filter.sources};
                            v ? set.add(s) : set.remove(s);
                            _filter = _filter.copyWith(sources: set);
                          }),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: AppSpacing.lg),

                    // Reminder
                    _sectionLabel(theme, 'Reminder'),
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.xs,
                      children: [
                        ChoiceChip(
                          label: const Text('Has reminder'),
                          selected: _filter.hasReminder == true,
                          onSelected: (v) => setState(() {
                            _filter = v
                                ? _filter.copyWith(hasReminder: true)
                                : _filter.copyWith(clearHasReminder: true);
                          }),
                        ),
                        ChoiceChip(
                          label: const Text('No reminder'),
                          selected: _filter.hasReminder == false,
                          onSelected: (v) => setState(() {
                            _filter = v
                                ? _filter.copyWith(hasReminder: false)
                                : _filter.copyWith(clearHasReminder: true);
                          }),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.lg),

                    // Call direction
                    _sectionLabel(theme, 'Has call of type'),
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.xs,
                      children: CallDirectionFilter.values.map((d) {
                        return ChoiceChip(
                          label: Text(d.label),
                          selected: _filter.callDirection == d,
                          onSelected: (v) => setState(() {
                            _filter = v
                                ? _filter.copyWith(callDirection: d)
                                : _filter.copyWith(clearCallDirection: true);
                          }),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: AppSpacing.lg),

                    // Created range
                    _sectionLabel(theme, 'Created date'),
                    _DateRangeRow(
                      label: _formatRange(_filter.createdRange),
                      hasValue: _filter.createdRange.isNotEmpty,
                      onTap: () => _pickDateRange(
                        context,
                        current: _filter.createdRange,
                        onPicked: (r) => setState(
                            () => _filter = _filter.copyWith(createdRange: r)),
                      ),
                      onClear: _filter.createdRange.isNotEmpty
                          ? () => setState(() => _filter = _filter.copyWith(
                                createdRange: const DateRangeMs()))
                          : null,
                    ),

                    // Last contact range
                    _sectionLabel(theme, 'Last contact date'),
                    _DateRangeRow(
                      label: _formatRange(_filter.lastContactRange),
                      hasValue: _filter.lastContactRange.isNotEmpty,
                      onTap: () => _pickDateRange(
                        context,
                        current: _filter.lastContactRange,
                        onPicked: (r) => setState(() => _filter =
                            _filter.copyWith(lastContactRange: r)),
                      ),
                      onClear: _filter.lastContactRange.isNotEmpty
                          ? () => setState(() => _filter = _filter.copyWith(
                                lastContactRange: const DateRangeMs()))
                          : null,
                    ),

                    // Include archived
                    const SizedBox(height: AppSpacing.sm),
                    _ToggleRow(
                      title: 'Show Archived',
                      value: _filter.includeArchived,
                      onChanged: (v) => setState(
                          () => _filter = _filter.copyWith(includeArchived: v)),
                    ),
                  ],
                ),
              ),
              // Apply button
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () => Navigator.of(context).pop(_filter),
                      child: const Text('Apply filters'),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _sectionLabel(ThemeData theme, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Text(
        text,
        style: theme.textTheme.labelMedium?.copyWith(
          color: theme.colorScheme.primary,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _DateRangeRow
// ─────────────────────────────────────────────────────────────────────────────

class _DateRangeRow extends StatelessWidget {
  const _DateRangeRow({
    required this.label,
    required this.hasValue,
    required this.onTap,
    this.onClear,
  });

  final String label;
  final bool hasValue;
  final VoidCallback onTap;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: AppRadii.borderMd,
      child: Container(
        padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md, vertical: AppSpacing.sm),
        decoration: BoxDecoration(
          color: cs.surfaceContainerLow,
          borderRadius: AppRadii.borderMd,
          border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
        ),
        child: Row(
          children: [
            Icon(Icons.date_range_rounded,
                size: 18, color: cs.primary),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                label,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: hasValue ? cs.onSurface : cs.onSurfaceVariant,
                ),
              ),
            ),
            if (onClear != null)
              GestureDetector(
                onTap: onClear,
                child: Icon(Icons.clear_rounded,
                    size: 16, color: cs.onSurfaceVariant),
              )
            else
              Icon(Icons.chevron_right_rounded,
                  size: 18, color: cs.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _ToggleRow
// ─────────────────────────────────────────────────────────────────────────────

class _ToggleRow extends StatelessWidget {
  const _ToggleRow({
    required this.title,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: () => onChanged(!value),
      borderRadius: AppRadii.borderMd,
      child: Padding(
        padding: const EdgeInsets.symmetric(
            vertical: AppSpacing.sm, horizontal: AppSpacing.xs),
        child: Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: theme.textTheme.bodyMedium,
              ),
            ),
            Switch(value: value, onChanged: onChanged),
          ],
        ),
      ),
    );
  }
}
