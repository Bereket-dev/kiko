import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../core/db/database.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/date_display.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_content_container.dart';
import '../../core/widgets/app_empty_state.dart';
import '../../core/widgets/app_error_state.dart';
import '../../core/widgets/app_loading_state.dart';
import '../../core/widgets/relative_time_label.dart';
import '../../l10n/app_localizations.dart';
import 'schedule_models.dart';
import 'set_reminder_widget.dart';

// ─────────────────────────────────────────────────────────────────────────────
// PlansHubScreen — live upcoming plans + month/year history
// ─────────────────────────────────────────────────────────────────────────────

class PlansHubScreen extends ConsumerStatefulWidget {
  const PlansHubScreen({super.key});

  @override
  ConsumerState<PlansHubScreen> createState() => _PlansHubScreenState();
}

class _PlansHubScreenState extends ConsumerState<PlansHubScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          l10n.callPlan,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
            color: cs.onSurface,
          ),
        ),
        bottom: TabBar(
          controller: _tabs,
          tabs: const [
            Tab(text: 'Upcoming'),
            Tab(text: 'History'),
          ],
        ),
      ),
      body: AppContentContainer(
        child: TabBarView(
          controller: _tabs,
          children: const [
            _UpcomingTab(),
            _HistoryTab(),
          ],
        ),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      floatingActionButton: Padding(
        padding: AppSpacing.shellFabBottomPadding(context),
        child: FloatingActionButton.extended(
          heroTag: 'fab_new_call_plan',
          onPressed: () => context.push('/call-plan/new'),
          icon: const Icon(Icons.add_alarm_rounded),
          label: const Text('New Plan'),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Upcoming — Near / This week / Coming week
// ─────────────────────────────────────────────────────────────────────────────

enum _UpcomingBucket { near, thisWeek, comingWeek, later }

class _UpcomingItem {
  _UpcomingItem.plan(CallPlanSchedule schedule)
      : schedule = schedule,
        reminder = null,
        sortAt = schedule.triggerAt;

  _UpcomingItem.reminder(Reminder reminder)
      : reminder = reminder,
        schedule = null,
        sortAt = reminder.dueAt;

  final CallPlanSchedule? schedule;
  final Reminder? reminder;
  final int sortAt;

  bool get isPlan => schedule != null;
}

_UpcomingBucket _bucketFor(int ms, DateTime now) {
  final todayEnd =
      DateTime(now.year, now.month, now.day, 23, 59, 59, 999);
  final weekStart = DateTime(now.year, now.month, now.day)
      .subtract(Duration(days: now.weekday - 1));
  final thisWeekEnd =
      weekStart.add(const Duration(days: 7, milliseconds: -1));
  final comingWeekEnd =
      weekStart.add(const Duration(days: 14, milliseconds: -1));

  final at = DateTime.fromMillisecondsSinceEpoch(ms);
  if (!at.isAfter(todayEnd)) return _UpcomingBucket.near;
  if (!at.isAfter(thisWeekEnd)) return _UpcomingBucket.thisWeek;
  if (!at.isAfter(comingWeekEnd)) return _UpcomingBucket.comingWeek;
  return _UpcomingBucket.later;
}

class _UpcomingTab extends ConsumerStatefulWidget {
  const _UpcomingTab();

  @override
  ConsumerState<_UpcomingTab> createState() => _UpcomingTabState();
}

class _UpcomingTabState extends ConsumerState<_UpcomingTab> {
  /// User overrides for collapsible buckets (Near is always expanded).
  final Set<_UpcomingBucket> _forcedOpen = {};
  final Set<_UpcomingBucket> _forcedClosed = {};

  bool _isExpanded(
    _UpcomingBucket bucket,
    Map<_UpcomingBucket, List<_UpcomingItem>> grouped,
  ) {
    if (bucket == _UpcomingBucket.near) return true;
    if (_forcedClosed.contains(bucket)) return false;
    if (_forcedOpen.contains(bucket)) return true;
    // When nothing is due today, open the soonest non-empty bucket.
    if (grouped[_UpcomingBucket.near]!.isEmpty) {
      for (final b in [
        _UpcomingBucket.thisWeek,
        _UpcomingBucket.comingWeek,
        _UpcomingBucket.later,
      ]) {
        if (grouped[b]!.isNotEmpty) return bucket == b;
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(appSettingsProvider);
    final schedulesAsync = ref.watch(pendingCallPlanSchedulesProvider);
    final remindersAsync = ref.watch(pendingRemindersProvider);

    return schedulesAsync.when(
      loading: () => const AppPinSkeleton(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.md,
          AppSpacing.lg,
          AppSpacing.shellListBottomPadding,
        ),
      ),
      error: (err, _) => AppErrorState(
        error: err,
        onRetry: () => ref.invalidate(pendingCallPlanSchedulesProvider),
      ),
      data: (schedules) => remindersAsync.when(
        loading: () => const AppPinSkeleton(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.md,
            AppSpacing.lg,
            AppSpacing.shellListBottomPadding,
          ),
        ),
        error: (err, _) => AppErrorState(
          error: err,
          onRetry: () => ref.invalidate(pendingRemindersProvider),
        ),
        data: (reminders) {
          if (schedules.isEmpty && reminders.isEmpty) {
            return AppEmptyState(
              icon: Icons.calendar_month_rounded,
              title: 'No upcoming plans',
              message:
                  'Schedule a call plan session or set a follow-up reminder on any lead.',
              primaryActionLabel: 'Schedule Call Plan',
              onPrimaryAction: () => context.push('/call-plan/new'),
            );
          }

          final now = DateTime.now();
          final items = <_UpcomingItem>[
            ...schedules.map(_UpcomingItem.plan),
            ...reminders.map(_UpcomingItem.reminder),
          ]..sort((a, b) => a.sortAt.compareTo(b.sortAt));

          final grouped = <_UpcomingBucket, List<_UpcomingItem>>{
            for (final b in _UpcomingBucket.values) b: <_UpcomingItem>[],
          };
          for (final item in items) {
            grouped[_bucketFor(item.sortAt, now)]!.add(item);
          }

          return ListView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.sm,
              AppSpacing.lg,
              128,
            ),
            children: [
              _SummaryRow(
                schedules: schedules,
                reminders: reminders,
                calendarMode: settings.calendarDisplayMode,
                isAmharic: settings.language == 'am',
              ),
              const SizedBox(height: AppSpacing.xxl),
              for (final bucket in _UpcomingBucket.values)
                if (grouped[bucket]!.isNotEmpty ||
                    bucket == _UpcomingBucket.near)
                  _UpcomingBucketSection(
                    bucket: bucket,
                    items: grouped[bucket]!,
                    expanded: _isExpanded(bucket, grouped),
                    onToggle: bucket == _UpcomingBucket.near
                        ? null
                        : () => setState(() {
                              final currently = _isExpanded(bucket, grouped);
                              if (currently) {
                                _forcedOpen.remove(bucket);
                                _forcedClosed.add(bucket);
                              } else {
                                _forcedClosed.remove(bucket);
                                _forcedOpen.add(bucket);
                              }
                            }),
                    calendarMode: settings.calendarDisplayMode,
                    isAmharic: settings.language == 'am',
                  ),
            ],
          );
        },
      ),
    );
  }
}

class _UpcomingBucketSection extends StatelessWidget {
  const _UpcomingBucketSection({
    required this.bucket,
    required this.items,
    required this.expanded,
    required this.onToggle,
    required this.calendarMode,
    required this.isAmharic,
  });

  final _UpcomingBucket bucket;
  final List<_UpcomingItem> items;
  final bool expanded;
  final VoidCallback? onToggle;
  final String calendarMode;
  final bool isAmharic;

  String get _label => switch (bucket) {
        _UpcomingBucket.near => 'Near',
        _UpcomingBucket.thisWeek => 'This week',
        _UpcomingBucket.comingWeek => 'Coming week',
        _UpcomingBucket.later => 'Later',
      };

  String get _hint => switch (bucket) {
        _UpcomingBucket.near => 'Today & overdue',
        _UpcomingBucket.thisWeek => 'Rest of this week',
        _UpcomingBucket.comingWeek => 'Next week',
        _UpcomingBucket.later => 'Further out',
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final canCollapse = onToggle != null;

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: onToggle,
            borderRadius: AppRadii.borderMd,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _label.toUpperCase(),
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: bucket == _UpcomingBucket.near
                                ? cs.primary
                                : cs.onSurfaceVariant,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.8,
                          ),
                        ),
                        Text(
                          items.isEmpty
                              ? 'Nothing ${_hint.toLowerCase()}'
                              : '$_hint · ${items.length}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (canCollapse)
                    Icon(
                      expanded
                          ? Icons.expand_less_rounded
                          : Icons.expand_more_rounded,
                      color: cs.onSurfaceVariant,
                    )
                  else
                    Text(
                      '${items.length}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: cs.primary,
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (expanded) ...[
            const SizedBox(height: AppSpacing.md),
            if (items.isEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: Text(
                  'No plans due today. Check this week or coming week.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
              )
            else
              ...items.map(
                (item) => Padding(
                  padding: const EdgeInsets.only(
                    bottom: AppSpacing.pinCardGap,
                  ),
                  child: item.isPlan
                      ? _ScheduleCard(
                          schedule: item.schedule!,
                          calendarMode: calendarMode,
                          isAmharic: isAmharic,
                        )
                      : _ReminderCard(
                          reminder: item.reminder!,
                          calendarMode: calendarMode,
                          isAmharic: isAmharic,
                        ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// History — month / year calendar + day list
// ─────────────────────────────────────────────────────────────────────────────

class _HistoryTab extends ConsumerStatefulWidget {
  const _HistoryTab();

  @override
  ConsumerState<_HistoryTab> createState() => _HistoryTabState();
}

class _HistoryTabState extends ConsumerState<_HistoryTab> {
  late DateTime _cursor; // month or year anchor
  bool _yearMode = false;
  DateTime? _selectedDay;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _cursor = DateTime(now.year, now.month);
    _selectedDay = DateTime(now.year, now.month, now.day);
  }

  ({int fromMs, int toMs}) get _range {
    if (_yearMode) {
      final start = DateTime(_cursor.year, 1, 1);
      final end = DateTime(_cursor.year, 12, 31, 23, 59, 59, 999);
      return (
        fromMs: start.millisecondsSinceEpoch,
        toMs: end.millisecondsSinceEpoch,
      );
    }
    final start = DateTime(_cursor.year, _cursor.month, 1);
    final end = DateTime(_cursor.year, _cursor.month + 1, 0, 23, 59, 59, 999);
    return (
      fromMs: start.millisecondsSinceEpoch,
      toMs: end.millisecondsSinceEpoch,
    );
  }

  void _shift(int delta) {
    setState(() {
      if (_yearMode) {
        _cursor = DateTime(_cursor.year + delta, 1);
      } else {
        _cursor = DateTime(_cursor.year, _cursor.month + delta);
      }
      _selectedDay = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final settings = ref.watch(appSettingsProvider);
    final schedulesAsync = ref.watch(callPlanSchedulesInRangeProvider(_range));

    final title = _yearMode
        ? '${_cursor.year}'
        : '${_monthName(_cursor.month)} ${_cursor.year}';

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.lg,
        128,
      ),
      children: [
        Row(
          children: [
            IconButton(
              onPressed: () => _shift(-1),
              icon: const Icon(Icons.chevron_left_rounded),
            ),
            Expanded(
              child: Column(
                children: [
                  Text(
                    title,
                    style: theme.textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: false, label: Text('Month')),
                      ButtonSegment(value: true, label: Text('Year')),
                    ],
                    selected: {_yearMode},
                    onSelectionChanged: (s) {
                      setState(() {
                        _yearMode = s.first;
                        _selectedDay = null;
                      });
                    },
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: () => _shift(1),
              icon: const Icon(Icons.chevron_right_rounded),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        schedulesAsync.when(
          loading: () => const Padding(
            padding: EdgeInsets.all(AppSpacing.xl),
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (e, _) => AppErrorState(
            error: e,
            onRetry: () =>
                ref.invalidate(callPlanSchedulesInRangeProvider(_range)),
          ),
          data: (schedules) {
            final byDay = <DateTime, List<CallPlanSchedule>>{};
            for (final s in schedules) {
              final dt =
                  DateTime.fromMillisecondsSinceEpoch(s.triggerAt).toLocal();
              final key = DateTime(dt.year, dt.month, dt.day);
              byDay.putIfAbsent(key, () => []).add(s);
            }

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!_yearMode)
                  _MonthGrid(
                    month: _cursor,
                    byDay: byDay,
                    selected: _selectedDay,
                    onSelect: (d) => setState(() => _selectedDay = d),
                  )
                else
                  _YearGrid(
                    year: _cursor.year,
                    byDay: byDay,
                    onSelectMonth: (month) {
                      setState(() {
                        _yearMode = false;
                        _cursor = DateTime(_cursor.year, month);
                        _selectedDay = null;
                      });
                    },
                  ),
                const SizedBox(height: AppSpacing.lg),
                _SectionHeader(
                  label: _selectedDay == null
                      ? (_yearMode ? 'This year' : 'This month')
                      : DateDisplay.formatMs(
                          _selectedDay!.millisecondsSinceEpoch,
                          mode: settings.calendarDisplayMode,
                          amharic: settings.language == 'am',
                        ),
                  trailing: '${_listForSelection(schedules, byDay).length}',
                ),
                const SizedBox(height: AppSpacing.md),
                if (_listForSelection(schedules, byDay).isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
                    child: Text(
                      'No call plans in this range.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium
                          ?.copyWith(color: cs.onSurfaceVariant),
                    ),
                  )
                else
                  ..._listForSelection(schedules, byDay).map(
                    (s) => Padding(
                      padding: const EdgeInsets.only(
                        bottom: AppSpacing.pinCardGap,
                      ),
                      child: _ScheduleCard(
                        schedule: s,
                        calendarMode: settings.calendarDisplayMode,
                        isAmharic: settings.language == 'am',
                        showState: true,
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  List<CallPlanSchedule> _listForSelection(
    List<CallPlanSchedule> all,
    Map<DateTime, List<CallPlanSchedule>> byDay,
  ) {
    if (_selectedDay == null || _yearMode) return all;
    return byDay[_selectedDay!] ?? const [];
  }
}

class _MonthGrid extends StatelessWidget {
  const _MonthGrid({
    required this.month,
    required this.byDay,
    required this.selected,
    required this.onSelect,
  });

  final DateTime month;
  final Map<DateTime, List<CallPlanSchedule>> byDay;
  final DateTime? selected;
  final ValueChanged<DateTime> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final first = DateTime(month.year, month.month, 1);
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final startWeekday = first.weekday % 7; // Sun=0 style for grid

    final cells = <Widget>[];
    for (final label in ['S', 'M', 'T', 'W', 'T', 'F', 'S']) {
      cells.add(Center(
        child: Text(
          label,
          style: theme.textTheme.labelSmall
              ?.copyWith(color: cs.onSurfaceVariant),
        ),
      ));
    }
    for (var i = 0; i < startWeekday; i++) {
      cells.add(const SizedBox.shrink());
    }
    for (var day = 1; day <= daysInMonth; day++) {
      final date = DateTime(month.year, month.month, day);
      final count = byDay[date]?.length ?? 0;
      final isSelected = selected != null &&
          selected!.year == date.year &&
          selected!.month == date.month &&
          selected!.day == date.day;
      cells.add(
        InkWell(
          onTap: () => onSelect(date),
          borderRadius: AppRadii.borderMd,
          child: Container(
            decoration: BoxDecoration(
              color: isSelected
                  ? cs.primaryContainer
                  : count > 0
                      ? cs.secondaryContainer.withValues(alpha: 0.45)
                      : null,
              borderRadius: AppRadii.borderMd,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '$day',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight:
                        isSelected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
                if (count > 0)
                  Container(
                    width: 5,
                    height: 5,
                    margin: const EdgeInsets.only(top: 2),
                    decoration: BoxDecoration(
                      color: cs.primary,
                      shape: BoxShape.circle,
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    }

    return GridView.count(
      crossAxisCount: 7,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 4,
      crossAxisSpacing: 4,
      childAspectRatio: 1.1,
      children: cells,
    );
  }
}

class _YearGrid extends StatelessWidget {
  const _YearGrid({
    required this.year,
    required this.byDay,
    required this.onSelectMonth,
  });

  final int year;
  final Map<DateTime, List<CallPlanSchedule>> byDay;
  final ValueChanged<int> onSelectMonth;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final monthCounts = List<int>.filled(12, 0);
    for (final entry in byDay.entries) {
      if (entry.key.year == year) {
        monthCounts[entry.key.month - 1] += entry.value.length;
      }
    }

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: 12,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 1.4,
      ),
      itemBuilder: (_, i) {
        final count = monthCounts[i];
        return InkWell(
          onTap: () => onSelectMonth(i + 1),
          borderRadius: AppRadii.borderMd,
          child: Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: count > 0
                  ? cs.secondaryContainer.withValues(alpha: 0.5)
                  : cs.surfaceContainerLowest,
              borderRadius: AppRadii.borderMd,
              border: Border.all(
                color: cs.outlineVariant.withValues(alpha: 0.6),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _monthName(i + 1).substring(0, 3),
                  style: theme.textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const Spacer(),
                Text(
                  count == 0 ? '—' : '$count plan${count == 1 ? '' : 's'}',
                  style: theme.textTheme.labelSmall
                      ?.copyWith(color: cs.onSurfaceVariant),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

String _monthName(int m) => const [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ][m - 1];

// ─────────────────────────────────────────────────────────────────────────────
// Shared cards / summary
// ─────────────────────────────────────────────────────────────────────────────

class _SummaryRow extends ConsumerWidget {
  const _SummaryRow({
    required this.schedules,
    required this.reminders,
    required this.calendarMode,
    required this.isAmharic,
  });

  final List<CallPlanSchedule> schedules;
  final List<Reminder> reminders;
  final String calendarMode;
  final bool isAmharic;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    final now = DateTime.now();
    final todayStart =
        DateTime(now.year, now.month, now.day).millisecondsSinceEpoch;
    final todayEnd = DateTime(now.year, now.month, now.day, 23, 59, 59, 999)
        .millisecondsSinceEpoch;

    final dueToday = reminders
        .where((r) => r.dueAt >= todayStart && r.dueAt <= todayEnd)
        .toList()
      ..sort((a, b) => a.dueAt.compareTo(b.dueAt));
    final nextReminder = reminders.isEmpty
        ? null
        : (List<Reminder>.from(reminders)
              ..sort((a, b) => a.dueAt.compareTo(b.dueAt)))
            .first;

    final todaySchedules = schedules
        .where((s) => s.triggerAt >= todayStart && s.triggerAt <= todayEnd)
        .toList();
    final goalSchedules =
        todaySchedules.isNotEmpty ? todaySchedules : schedules.take(1).toList();

    // Live progress: sum streams for goal schedules.
    var called = 0;
    var total = 0;
    for (final s in goalSchedules) {
      final p = ref.watch(callPlanProgressProvider(s.id)).valueOrNull;
      if (p != null && p.total > 0) {
        called += p.called;
        total += p.total;
      }
    }
    final pct = total == 0 ? 0 : ((called / total) * 100).round();

    return Row(
      children: [
        Expanded(
          child: AppPinCard(
            enablePressScale: false,
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Today's Goal",
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: total == 0 ? '—' : '$called / $total',
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: cs.onSurface,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      if (total > 0)
                        TextSpan(
                          text: '  $pct%',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: cs.primary,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: AppPinCard(
            enablePressScale: false,
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Reminders Due',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '${dueToday.length}',
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: cs.secondary,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      if (nextReminder != null)
                        TextSpan(
                          text:
                              '  next ${formatRelativeContact(nextReminder.dueAt) ?? DateDisplay.formatMs(nextReminder.dueAt, mode: calendarMode, amharic: isAmharic)}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w500,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.label,
    this.trailing,
    this.trailingPrimary = false,
  });

  final String label;
  final String? trailing;
  final bool trailingPrimary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Row(
      children: [
        Expanded(
          child: Text(
            label.toUpperCase(),
            style: theme.textTheme.labelMedium?.copyWith(
              color: cs.onSurfaceVariant,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.8,
            ),
          ),
        ),
        if (trailing != null)
          Text(
            trailing!,
            style: theme.textTheme.labelSmall?.copyWith(
              color: trailingPrimary ? cs.primary : cs.onSurfaceVariant,
              fontWeight: FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
      ],
    );
  }
}

class _ScheduleCard extends ConsumerWidget {
  const _ScheduleCard({
    required this.schedule,
    required this.calendarMode,
    required this.isAmharic,
    this.showState = false,
  });

  final CallPlanSchedule schedule;
  final String calendarMode;
  final bool isAmharic;
  final bool showState;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final dateStr = DateDisplay.formatMs(
      schedule.triggerAt,
      mode: calendarMode,
      amharic: isAmharic,
    );
    final typeLabel = schedule.filterBusinessType ?? 'All types';
    final notes = schedule.notes?.trim();
    final planTitle = CallPlanTitle.resolve(
      title: schedule.title,
      triggerAtMs: schedule.triggerAt,
    );
    final progressAsync = ref.watch(callPlanProgressProvider(schedule.id));

    return AppPinCard(
      onTap: () => context.push('/call-plan/${schedule.id}'),
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: cs.primaryContainer,
                  borderRadius: AppRadii.borderMd,
                ),
                child: Icon(
                  Icons.event_available_rounded,
                  color: cs.onPrimaryContainer,
                  size: 22,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      planTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      dateStr,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                    if (notes != null && notes.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        notes,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              if (showState)
                _HubStateChip(schedule: schedule)
              else
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.xs,
                  ),
                  decoration: BoxDecoration(
                    color: schedule.filterBusinessType != null
                        ? cs.primaryContainer
                        : cs.surfaceContainerHigh,
                    borderRadius: AppRadii.borderPill,
                  ),
                  child: Text(
                    typeLabel,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: schedule.filterBusinessType != null
                          ? cs.onPrimaryContainer
                          : cs.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          progressAsync.when(
            loading: () => const SizedBox(height: 8),
            error: (_, _) => const SizedBox.shrink(),
            data: (progress) {
              if (progress.total == 0) {
                return Text(
                  'No pinned leads yet',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                );
              }
              return Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Session progress',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ),
                      Text(
                        '${progress.called} / ${progress.total} · '
                        '${progress.remaining + progress.noAnswer} left'
                        '${progress.noAnswer > 0 ? ' · ${progress.noAnswer} no answer' : ''}',
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  ClipRRect(
                    borderRadius: AppRadii.borderPill,
                    child: LinearProgressIndicator(
                      value: progress.ratio,
                      minHeight: 8,
                      backgroundColor: cs.surfaceContainerHigh,
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _HubStateChip extends StatelessWidget {
  const _HubStateChip({required this.schedule});

  final CallPlanSchedule schedule;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final label = switch (schedule.state) {
      CallPlanState.done => 'Done',
      CallPlanState.closed =>
        ScheduleCloseReason.label(schedule.closeReason),
      CallPlanState.active => 'Active',
      _ => 'Upcoming',
    };
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHigh,
        borderRadius: AppRadii.borderPill,
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
      ),
    );
  }
}

class _ReminderCard extends ConsumerWidget {
  const _ReminderCard({
    required this.reminder,
    required this.calendarMode,
    required this.isAmharic,
  });

  final Reminder reminder;
  final String calendarMode;
  final bool isAmharic;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final leadAsync = ref.watch(leadDetailProvider(reminder.leadId));
    final dateStr = DateDisplay.formatMs(
      reminder.dueAt,
      mode: calendarMode,
      amharic: isAmharic,
    );
    final relative = formatRelativeDue(reminder.dueAt);
    final isNoAnswer =
        LeadCallOutcome.isNoAnswerRetryNote(reminder.notes);
    final notes = reminder.notes?.trim();
    final showNotes = notes != null &&
        notes.isNotEmpty &&
        !LeadCallOutcome.isNoAnswerRetryNote(notes);
    final meta = [
      if (relative != null) relative,
      dateStr,
      if (showNotes) notes,
    ].join(' · ');

    final dueSoon = reminder.dueAt <=
        DateTime.now().add(const Duration(hours: 24)).millisecondsSinceEpoch;

    return AppPinCard(
      onTap: () => context.push('/leads/${reminder.leadId}'),
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: isNoAnswer
                  ? cs.tertiaryContainer
                  : dueSoon
                      ? cs.tertiaryContainer
                      : cs.secondaryContainer,
              borderRadius: AppRadii.borderMd,
            ),
            child: Icon(
              isNoAnswer
                  ? Icons.phone_missed_rounded
                  : dueSoon
                      ? Icons.notifications_active_rounded
                      : Icons.alarm_rounded,
              color: isNoAnswer || dueSoon
                  ? cs.onTertiaryContainer
                  : cs.onSecondaryContainer,
              size: 20,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: leadAsync.when(
                        data: (lead) => Text(
                          lead?.name ?? 'Unknown Lead',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        loading: () => Container(
                          height: 13,
                          width: 120,
                          decoration: BoxDecoration(
                            color: cs.surfaceContainerHighest,
                            borderRadius: AppRadii.borderSm,
                          ),
                        ),
                        error: (_, _) => const Text('Lead'),
                      ),
                    ),
                    if (isNoAnswer) ...[
                      const SizedBox(width: AppSpacing.sm),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.sm,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: cs.tertiaryContainer,
                          borderRadius: AppRadii.borderPill,
                        ),
                        child: Text(
                          'No answer',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: cs.onTertiaryContainer,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  meta,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Change time',
            visualDensity: VisualDensity.compact,
            onPressed: () async {
              final lead = leadAsync.valueOrNull;
              await showSetReminderSheet(
                context: context,
                ref: ref,
                leadId: reminder.leadId,
                leadName: lead?.name ?? 'Lead',
                existing: reminder,
              );
            },
            icon: Icon(
              Icons.edit_calendar_rounded,
              color: cs.primary,
              size: 20,
            ),
          ),
        ],
      ),
    );
  }
}
