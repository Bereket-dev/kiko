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

/// Plans & Reminders Hub Screen
///
/// Overview of all pending Call Plan schedules and lead reminders.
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
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) => AppErrorState(
            error: err,
            onRetry: () => ref.invalidate(pendingCallPlanSchedulesProvider),
          ),
          data: (schedules) {
            return remindersAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => AppErrorState(
                error: err,
                onRetry: () => ref.invalidate(pendingRemindersProvider),
              ),
              data: (reminders) {
                if (schedules.isEmpty && reminders.isEmpty) {
                  return AppEmptyState(
                    icon: Icons.calendar_month_rounded,
                    title: 'No upcoming plans or reminders',
                    message:
                        'Schedule a call plan session or set follow-up reminders on your leads.',
                    primaryActionLabel: 'Schedule Call Plan',
                    onPrimaryAction: () => context.push('/call-plan/new'),
                  );
                }

                return ListView(
                  padding: AppSpacing.screenPadding,
                  children: [
                    if (schedules.isNotEmpty) ...[
                      Text(
                        'Upcoming Call Plans',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      ...schedules.map((schedule) => _ScheduleCard(
                            schedule: schedule,
                            calendarMode: settings.calendarDisplayMode,
                            isAmharic: settings.language == 'am',
                          )),
                      const SizedBox(height: AppSpacing.lg),
                    ],
                    if (reminders.isNotEmpty) ...[
                      Text(
                        'Lead Reminders',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: Theme.of(context).colorScheme.secondary,
                            ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      ...reminders.map((reminder) => _ReminderCard(
                            reminder: reminder,
                            calendarMode: settings.calendarDisplayMode,
                            isAmharic: settings.language == 'am',
                          )),
                    ],
                  ],
                );
              },
            );
          },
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

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: AppCard(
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
              child: Icon(
                Icons.phone_in_talk_rounded,
                color: cs.onPrimaryContainer,
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    dateStr,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Row(
                    children: [
                      if (schedule.filterBusinessType != null) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.sm,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: cs.surfaceContainerHigh,
                            borderRadius: AppRadii.borderPill,
                          ),
                          child: Text(
                            schedule.filterBusinessType!,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                      ],
                      if (schedule.notes != null && schedule.notes!.isNotEmpty)
                        Expanded(
                          child: Text(
                            schedule.notes!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: cs.onSurfaceVariant,
                            ),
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

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: AppCard(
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
              child: Icon(
                Icons.alarm_rounded,
                color: cs.onSecondaryContainer,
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
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    loading: () => const Text('Loading...'),
                    error: (_, _) => const Text('Lead'),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    dateStr,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: cs.secondary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  if (reminder.notes != null && reminder.notes!.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      reminder.notes!,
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
            Icon(Icons.chevron_right_rounded, color: cs.outline),
          ],
        ),
      ),
    );
  }
}
