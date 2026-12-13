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

// ─────────────────────────────────────────────────────────────────────────────
// PlansHubScreen — Stitch plans-hub layout (Option B tokens)
// ─────────────────────────────────────────────────────────────────────────────

class PlansHubScreen extends ConsumerWidget {
  const PlansHubScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final settings = ref.watch(appSettingsProvider);
    final schedulesAsync = ref.watch(pendingCallPlanSchedulesProvider);
    final remindersAsync = ref.watch(pendingRemindersProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          l10n.callPlan,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
            color: cs.onSurface,
          ),
        ),
        actions: [
          IconButton(
            style: IconButton.styleFrom(
              backgroundColor: cs.surfaceContainerLowest,
              side: BorderSide(
                color: cs.outlineVariant.withValues(alpha: 0.6),
              ),
            ),
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh',
            onPressed: () {
              ref.invalidate(pendingCallPlanSchedulesProvider);
              ref.invalidate(pendingRemindersProvider);
            },
          ),
          const SizedBox(width: AppSpacing.sm),
        ],
      ),
      body: AppContentContainer(
        child: schedulesAsync.when(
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
                  if (schedules.isNotEmpty) ...[
                    _SectionHeader(
                      label: 'Upcoming Call Plans',
                      trailing: '${schedules.length} active',
                      trailingPrimary: true,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    ...schedules.map(
                      (s) => Padding(
                        padding: const EdgeInsets.only(
                          bottom: AppSpacing.pinCardGap,
                        ),
                        child: _ScheduleCard(
                          schedule: s,
                          calendarMode: settings.calendarDisplayMode,
                          isAmharic: settings.language == 'am',
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                  ],
                  if (reminders.isNotEmpty) ...[
                    _SectionHeader(
                      label: 'Lead Reminders',
                      trailing: '${reminders.length} upcoming',
                    ),
                    const SizedBox(height: AppSpacing.md),
                    ...reminders.map(
                      (r) => Padding(
                        padding: const EdgeInsets.only(
                          bottom: AppSpacing.pinCardGap,
                        ),
                        child: _ReminderCard(
                          reminder: r,
                          calendarMode: settings.calendarDisplayMode,
                          isAmharic: settings.language == 'am',
                        ),
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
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
// _SummaryRow — Today's Goal + Reminders Due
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

    // Goal: progress across today's schedules' chosen leads, else queued count.
    final todaySchedules = schedules
        .where((s) => s.triggerAt >= todayStart && s.triggerAt <= todayEnd)
        .toList();
    final goalSchedules =
        todaySchedules.isNotEmpty ? todaySchedules : schedules.take(1).toList();

    return FutureBuilder<_GoalProgress>(
      future: _loadGoalProgress(ref, goalSchedules),
      builder: (context, snap) {
        final progress = snap.data ?? const _GoalProgress(done: 0, total: 0);
        final pct = progress.total == 0
            ? 0
            : ((progress.done / progress.total) * 100).round();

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
                            text: progress.total == 0
                                ? '—'
                                : '${progress.done} / ${progress.total}',
                            style: theme.textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: cs.onSurface,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                          if (progress.total > 0)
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
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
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
      },
    );
  }

  Future<_GoalProgress> _loadGoalProgress(
    WidgetRef ref,
    List<CallPlanSchedule> schedules,
  ) async {
    if (schedules.isEmpty) return const _GoalProgress(done: 0, total: 0);
    final repo = ref.read(callPlanRepositoryProvider);
    var done = 0;
    var total = 0;
    for (final s in schedules) {
      final rows = await repo.getLeadsForSchedule(s.id);
      if (rows.isNotEmpty) {
        total += rows.length;
        done += rows.where((r) => r.done).length;
      } else {
        final leads = await ref.read(callPlanLeadsProvider(s).future);
        total += leads.length;
      }
    }
    return _GoalProgress(done: done, total: total);
  }
}

class _GoalProgress {
  const _GoalProgress({required this.done, required this.total});
  final int done;
  final int total;
}

// ─────────────────────────────────────────────────────────────────────────────
// _SectionHeader
// ─────────────────────────────────────────────────────────────────────────────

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

// ─────────────────────────────────────────────────────────────────────────────
// _ScheduleCard
// ─────────────────────────────────────────────────────────────────────────────

class _ScheduleCard extends ConsumerWidget {
  const _ScheduleCard({
    required this.schedule,
    required this.calendarMode,
    required this.isAmharic,
  });

  final CallPlanSchedule schedule;
  final String calendarMode;
  final bool isAmharic;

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

    final chosenAsync = ref.watch(
      // ignore: discarded_futures — FutureProvider family via repository
      _scheduleProgressProvider(schedule.id),
    );
    final queuedAsync = ref.watch(callPlanLeadsProvider(schedule));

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
                      dateStr,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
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
          chosenAsync.when(
            loading: () => const SizedBox(height: 8),
            error: (_, _) => const SizedBox.shrink(),
            data: (progress) {
              if (progress.total > 0) {
                final ratio =
                    progress.total == 0 ? 0.0 : progress.done / progress.total;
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
                          '${progress.done} / ${progress.total} called',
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
                        value: ratio,
                        minHeight: 8,
                        backgroundColor: cs.surfaceContainerHigh,
                      ),
                    ),
                  ],
                );
              }

              return queuedAsync.when(
                loading: () => const SizedBox(height: 8),
                error: (_, _) => const SizedBox.shrink(),
                data: (leads) => Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${leads.length} leads queued',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ),
                    Text(
                      '0 / ${leads.length} called',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: cs.primary,
                        fontWeight: FontWeight.w600,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

final _scheduleProgressProvider =
    FutureProvider.family<_GoalProgress, String>((ref, scheduleId) async {
  final rows =
      await ref.watch(callPlanRepositoryProvider).getLeadsForSchedule(scheduleId);
  if (rows.isEmpty) return const _GoalProgress(done: 0, total: 0);
  return _GoalProgress(
    done: rows.where((r) => r.done).length,
    total: rows.length,
  );
});

// ─────────────────────────────────────────────────────────────────────────────
// _ReminderCard
// ─────────────────────────────────────────────────────────────────────────────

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
    final notes = reminder.notes?.trim();
    final meta = [
      dateStr,
      if (notes != null && notes.isNotEmpty) notes,
    ].join(' · ');

    final dueSoon = reminder.dueAt <=
        DateTime.now()
            .add(const Duration(hours: 24))
            .millisecondsSinceEpoch;

    return AppPinCard(
      onTap: () => context.push('/leads/${reminder.leadId}'),
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: dueSoon ? cs.tertiaryContainer : cs.secondaryContainer,
              borderRadius: AppRadii.borderMd,
            ),
            child: Icon(
              dueSoon
                  ? Icons.notifications_active_rounded
                  : Icons.alarm_rounded,
              color: dueSoon ? cs.onTertiaryContainer : cs.onSecondaryContainer,
              size: 20,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                leadAsync.when(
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
          Icon(Icons.chevron_right_rounded, color: cs.onSurfaceVariant),
        ],
      ),
    );
  }
}
