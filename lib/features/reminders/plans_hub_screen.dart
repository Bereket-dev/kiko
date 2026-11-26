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
import '../../l10n/app_localizations.dart';

// ─────────────────────────────────────────────────────────────────────────────
// PlansHubScreen
// ─────────────────────────────────────────────────────────────────────────────

class PlansHubScreen extends ConsumerWidget {
  const PlansHubScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final settings = ref.watch(appSettingsProvider);
    final schedulesAsync = ref.watch(pendingCallPlanSchedulesProvider);
    final remindersAsync = ref.watch(pendingRemindersProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.callPlan),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh',
            onPressed: () {
              ref.invalidate(pendingCallPlanSchedulesProvider);
              ref.invalidate(pendingRemindersProvider);
            },
          ),
        ],
      ),
      body: AppContentContainer(
        child: schedulesAsync.when(
          loading: () => const _PlansSkeletonList(),
          error: (err, _) => AppErrorState(
            error: err,
            onRetry: () => ref.invalidate(pendingCallPlanSchedulesProvider),
          ),
          data: (schedules) => remindersAsync.when(
            loading: () => const _PlansSkeletonList(),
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
                padding: AppSpacing.screenPadding,
                children: [
                  if (schedules.isNotEmpty) ...[
                    _SectionHeader(label: 'Upcoming Call Plans'),
                    const SizedBox(height: AppSpacing.sm),
                    ...schedules.map((s) => Padding(
                          padding: const EdgeInsets.only(
                              bottom: AppSpacing.pinCardGap),
                          child: _ScheduleCard(
                            schedule: s,
                            calendarMode: settings.calendarDisplayMode,
                            isAmharic: settings.language == 'am',
                          ),
                        )),
                    const SizedBox(height: AppSpacing.md),
                  ],
                  if (reminders.isNotEmpty) ...[
                    _SectionHeader(label: 'Lead Reminders'),
                    const SizedBox(height: AppSpacing.sm),
                    ...reminders.map((r) => Padding(
                          padding: const EdgeInsets.only(
                              bottom: AppSpacing.pinCardGap),
                          child: _ReminderCard(
                            reminder: r,
                            calendarMode: settings.calendarDisplayMode,
                            isAmharic: settings.language == 'am',
                          ),
                        )),
                  ],
                ],
              );
            },
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab_new_call_plan',
        onPressed: () => context.push('/call-plan/new'),
        icon: const Icon(Icons.add_alarm_rounded),
        label: const Text('New Plan'),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _SectionHeader — quiet onSurfaceVariant label (not primary/secondary)
// ─────────────────────────────────────────────────────────────────────────────

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      label,
      style: theme.textTheme.labelMedium?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.4,
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _PlansSkeletonList
// ─────────────────────────────────────────────────────────────────────────────

class _PlansSkeletonList extends StatelessWidget {
  const _PlansSkeletonList();

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const NeverScrollableScrollPhysics(),
      padding: AppSpacing.screenPadding,
      children: const [
        _PlanSkeletonTile(),
        SizedBox(height: AppSpacing.pinCardGap),
        _PlanSkeletonTile(),
        SizedBox(height: AppSpacing.pinCardGap),
        _PlanSkeletonTile(),
      ],
    );
  }
}

class _PlanSkeletonTile extends StatefulWidget {
  const _PlanSkeletonTile();

  @override
  State<_PlanSkeletonTile> createState() => _PlanSkeletonTileState();
}

class _PlanSkeletonTileState extends State<_PlanSkeletonTile>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _anim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 1200))
      ..repeat(reverse: true);
    _anim = CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return AnimatedBuilder(
      animation: _anim,
      builder: (context, _) {
        final shimmer = Color.lerp(
            cs.surfaceContainerHighest, cs.surfaceContainerHigh, _anim.value)!;
        return AppPinCard(
          enablePressScale: false,
          child: Row(
            children: [
              Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                      color: shimmer,
                      borderRadius: AppRadii.borderMd)),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                        height: 13,
                        width: 150,
                        decoration: BoxDecoration(
                            color: shimmer,
                            borderRadius: AppRadii.borderSm)),
                    const SizedBox(height: AppSpacing.xs),
                    Container(
                        height: 11,
                        width: 90,
                        decoration: BoxDecoration(
                            color: shimmer,
                            borderRadius: AppRadii.borderSm)),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _ScheduleCard
// ─────────────────────────────────────────────────────────────────────────────

class _ScheduleCard extends StatelessWidget {
  const _ScheduleCard({
    required this.schedule,
    required this.calendarMode,
    required this.isAmharic,
  });

  final CallPlanSchedule schedule;
  final String calendarMode;
  final bool isAmharic;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final dateStr = DateDisplay.formatMs(
      schedule.triggerAt,
      mode: calendarMode,
      amharic: isAmharic,
    );

    return AppPinCard(
      onTap: () => context.push('/call-plan/${schedule.id}'),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: cs.primaryContainer,
              borderRadius: AppRadii.borderMd,
            ),
            child: Icon(Icons.phone_in_talk_rounded,
                color: cs.onPrimaryContainer),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  dateStr,
                  style: theme.textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: AppSpacing.xs),
                Row(
                  children: [
                    if (schedule.filterBusinessType != null) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.sm, vertical: 2),
                        decoration: BoxDecoration(
                          color: cs.surfaceContainerHigh,
                          borderRadius: AppRadii.borderPill,
                        ),
                        child: Text(
                          schedule.filterBusinessType!,
                          style: theme.textTheme.labelSmall
                              ?.copyWith(color: cs.onSurfaceVariant),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                    ],
                    if (schedule.notes != null &&
                        schedule.notes!.isNotEmpty)
                      Expanded(
                        child: Text(
                          schedule.notes!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall
                              ?.copyWith(color: cs.onSurfaceVariant),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: cs.outline),
        ],
      ),
    );
  }
}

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

    return AppPinCard(
      onTap: () => context.push('/leads/${reminder.leadId}'),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: cs.secondaryContainer,
              borderRadius: AppRadii.borderMd,
            ),
            child: Icon(Icons.alarm_rounded, color: cs.onSecondaryContainer),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                leadAsync.when(
                  data: (lead) => Text(
                    lead?.name ?? 'Unknown Lead',
                    style: theme.textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w600),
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
                const SizedBox(height: AppSpacing.xs),
                Text(
                  dateStr,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (reminder.notes != null &&
                    reminder.notes!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    reminder.notes!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: cs.onSurfaceVariant),
                  ),
                ],
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: cs.outline),
        ],
      ),
    );
  }
}
