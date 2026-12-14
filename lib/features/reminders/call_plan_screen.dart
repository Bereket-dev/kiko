import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:drift/drift.dart' show Value;
import 'package:url_launcher/url_launcher.dart';

import '../../app/providers.dart';
import '../../core/db/database.dart';
import '../../core/models/lead_status.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_content_container.dart';
import '../../core/widgets/app_empty_state.dart';
import '../../core/widgets/app_error_state.dart';
import '../../core/widgets/app_status_pill.dart';
import '../../core/widgets/relative_time_label.dart';
import 'schedule_models.dart';
import 'schedule_permissions.dart';
import 'schedule_time_presets.dart';
import 'set_reminder_widget.dart';

// ─────────────────────────────────────────────────────────────────────────────
// CallPlanScreen — live session: track calls, defer remaining, close w/ reason
// ─────────────────────────────────────────────────────────────────────────────

class CallPlanScreen extends ConsumerStatefulWidget {
  const CallPlanScreen({super.key, required this.scheduleId});

  final String scheduleId;

  @override
  ConsumerState<CallPlanScreen> createState() => _CallPlanScreenState();
}

class _CallPlanScreenState extends ConsumerState<CallPlanScreen> {
  bool _activated = false;

  @override
  Widget build(BuildContext context) {
    final scheduleAsync =
        ref.watch(callPlanScheduleProvider(widget.scheduleId));

    return scheduleAsync.when(
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (e, _) => Scaffold(
        appBar: AppBar(title: const Text('Call Plan')),
        body: AppContentContainer(
          child: AppErrorState(
            error: e,
            onRetry: () =>
                ref.invalidate(callPlanScheduleProvider(widget.scheduleId)),
          ),
        ),
      ),
      data: (schedule) {
        if (schedule == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Call Plan')),
            body: const AppContentContainer(
              child: AppEmptyState(
                icon: Icons.search_off_rounded,
                title: 'Schedule not found',
                message:
                    'This call plan schedule does not exist or was deleted.',
              ),
            ),
          );
        }

        // Seed pinned rows from the resolved queue once, then mark ACTIVE.
        if (!_activated && CallPlanState.isOpen(schedule.state)) {
          _activated = true;
          WidgetsBinding.instance.addPostFrameCallback((_) async {
            final leads =
                await ref.read(callPlanLeadsProvider(schedule).future);
            await ref.read(callPlanServiceProvider).activate(
                  widget.scheduleId,
                  seedLeadIds: leads.map((l) => l.id).toList(),
                );
          });
        }

        return _CallPlanBody(schedule: schedule);
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _CallPlanBody
// ─────────────────────────────────────────────────────────────────────────────

class _CallPlanBody extends ConsumerWidget {
  const _CallPlanBody({required this.schedule});

  final CallPlanSchedule schedule;

  bool get _isHistorical => CallPlanState.isHistorical(schedule.state);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final leadsAsync = ref.watch(callPlanLeadsProvider(schedule));
    final progressAsync = ref.watch(callPlanProgressProvider(schedule.id));
    final progress = progressAsync.valueOrNull ??
        const ScheduleProgress(called: 0, remaining: 0, total: 0);
    final planTitle = CallPlanTitle.resolve(
      title: schedule.title,
      triggerAtMs: schedule.triggerAt,
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(planTitle),
        actions: [
          if (!_isHistorical) ...[
            IconButton(
              tooltip: 'Defer remaining',
              icon: const Icon(Icons.event_repeat_rounded),
              onPressed: () => _deferRemaining(context, ref),
            ),
            PopupMenuButton<String>(
              onSelected: (value) async {
                switch (value) {
                  case 'close':
                    await _closeWithReason(context, ref);
                  case 'complete':
                    await ref
                        .read(callPlanServiceProvider)
                        .complete(scheduleId: schedule.id);
                    if (context.mounted) context.pop();
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'complete',
                  child: Text('Mark complete'),
                ),
                PopupMenuItem(
                  value: 'close',
                  child: Text('Close with reason…'),
                ),
              ],
            ),
          ],
        ],
      ),
      body: AppContentContainer(
        child: Column(
          children: [
            _ProgressHeader(
              title: planTitle,
              subtitle: _formatScheduleDate(schedule.triggerAt),
              progress: progress,
              state: schedule.state,
              closeReason: schedule.closeReason,
            ),
            if (schedule.filterBusinessType != null)
              _FilterBanner(type: schedule.filterBusinessType!),
            if (_isHistorical)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.sm,
                  AppSpacing.lg,
                  0,
                ),
                child: Text(
                  'This session is closed. Open History on Plans for the full trail.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                ),
              ),
            Expanded(
              child: leadsAsync.when(
                loading: () =>
                    const Center(child: CircularProgressIndicator()),
                error: (e, _) => AppErrorState(
                  error: e,
                  onRetry: () =>
                      ref.invalidate(callPlanLeadsProvider(schedule)),
                ),
                data: (leads) {
                  if (leads.isEmpty) {
                    return AppEmptyState(
                      icon: Icons.check_circle_outline_rounded,
                      title: progress.total > 0
                          ? 'Queue cleared'
                          : 'No leads to call',
                      message: progress.total > 0
                          ? '${progress.called} called · '
                              '${progress.skipped} skipped · '
                              '${progress.deferred} deferred'
                              '${progress.noAnswer > 0 ? ' · ${progress.noAnswer} no answer' : ''}'
                          : 'Pin leads when creating a plan, or add a type filter.',
                      primaryActionLabel: _isHistorical
                          ? null
                          : (progress.remaining == 0 &&
                                  progress.noAnswer == 0 &&
                                  progress.total > 0
                              ? 'Mark complete'
                              : 'Defer remaining'),
                      onPrimaryAction: _isHistorical
                          ? null
                          : () async {
                              if (progress.remaining == 0 &&
                                  progress.noAnswer == 0 &&
                                  progress.total > 0) {
                                await ref
                                    .read(callPlanServiceProvider)
                                    .complete(scheduleId: schedule.id);
                                if (context.mounted) context.pop();
                              } else {
                                await _deferRemaining(context, ref);
                              }
                            },
                    );
                  }

                  return ListView.separated(
                    padding: AppSpacing.screenPadding,
                    itemCount: leads.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: AppSpacing.sm),
                    itemBuilder: (_, i) => _LeadCallTile(
                      lead: leads[i],
                      scheduleId: schedule.id,
                      readOnly: _isHistorical,
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _closeWithReason(BuildContext context, WidgetRef ref) async {
    final reason = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.sm,
                AppSpacing.lg,
                AppSpacing.md,
              ),
              child: Text(
                'Close session',
                style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
            ),
            for (final preset in ScheduleCloseReason.presets)
              ListTile(
                title: Text(preset.label),
                onTap: () => Navigator.of(ctx).pop(preset.key),
              ),
            const SizedBox(height: AppSpacing.md),
          ],
        ),
      ),
    );
    if (reason == null) return;
    await ref.read(callPlanServiceProvider).closeWithReason(
          scheduleId: schedule.id,
          reason: reason,
        );
    if (context.mounted) context.pop();
  }

  Future<void> _deferRemaining(BuildContext context, WidgetRef ref) async {
    final progress = ref.read(callPlanProgressProvider(schedule.id)).valueOrNull;
    if (progress != null &&
        progress.remaining == 0 &&
        progress.noAnswer == 0 &&
        progress.total > 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nothing left to defer — mark complete instead.')),
      );
      return;
    }

    var selected = DateTime.now().add(const Duration(days: 1));
    selected = DateTime(selected.year, selected.month, selected.day, 9, 0);

    final confirmed = await showModalBottomSheet<DateTime>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModal) {
            return Padding(
              padding: EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.sm,
                AppSpacing.lg,
                MediaQuery.paddingOf(ctx).bottom + AppSpacing.lg,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Continue remaining later',
                    style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'Pending leads move to a new plan. This session closes as postponed.',
                    style: Theme.of(ctx).textTheme.bodySmall,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  SchedulePresetChips(
                    onSelected: (dt) => setModal(() => selected = dt),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Date & time'),
                    subtitle: Text(_formatScheduleDate(
                      selected.millisecondsSinceEpoch,
                    )),
                    trailing: const Icon(Icons.edit_calendar_rounded),
                    onTap: () async {
                      final date = await showDatePicker(
                        context: ctx,
                        initialDate: selected,
                        firstDate: DateTime.now(),
                        lastDate:
                            DateTime.now().add(const Duration(days: 365 * 2)),
                      );
                      if (date == null || !ctx.mounted) return;
                      final time = await showTimePicker(
                        context: ctx,
                        initialTime: TimeOfDay.fromDateTime(selected),
                      );
                      if (time == null) return;
                      setModal(() {
                        selected = DateTime(
                          date.year,
                          date.month,
                          date.day,
                          time.hour,
                          time.minute,
                        );
                      });
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),
                  FilledButton(
                    onPressed: () => Navigator.of(ctx).pop(selected),
                    child: const Text('Defer remaining'),
                  ),
                ],
              ),
            );
          },
        );
      },
    );

    if (confirmed == null) return;
    final followUp = await ref.read(callPlanServiceProvider).deferRemaining(
          scheduleId: schedule.id,
          newTriggerAtMs: confirmed.millisecondsSinceEpoch,
        );
    if (context.mounted) {
      context.pushReplacement('/call-plan/${followUp.id}');
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _LeadCallTile
// ─────────────────────────────────────────────────────────────────────────────

class _LeadCallTile extends ConsumerWidget {
  const _LeadCallTile({
    required this.lead,
    required this.scheduleId,
    required this.readOnly,
  });

  final Lead lead;
  final String scheduleId;
  final bool readOnly;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = LeadStatus.fromDb(lead.status);
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final rows =
        ref.watch(callPlanLeadRowsProvider(scheduleId)).valueOrNull ?? const [];
    final outcome = rows
            .where((r) => r.leadId == lead.id)
            .map((r) => r.outcome)
            .firstOrNull ??
        LeadCallOutcome.pending;
    final isNoAnswer = outcome == LeadCallOutcome.noAnswer;
    final reminderAsync = ref.watch(leadReminderProvider(lead.id));
    final reminder = reminderAsync.valueOrNull;
    final retryLabel = isNoAnswer
        ? (formatRelativeDue(reminder?.dueAt) ?? 'Retry pending')
        : null;

    return AppPinCard(
      padding: const EdgeInsets.all(AppSpacing.md),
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
                  style: theme.textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              if (isNoAnswer)
                _OutcomeTag(
                  label: 'No answer',
                  foreground: cs.onTertiaryContainer,
                  background: cs.tertiaryContainer,
                )
              else
                AppStatusPill(status: status),
            ],
          ),
          if (lead.businessType != null) ...[
            const SizedBox(height: 2),
            Text(
              lead.businessType!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: cs.onSurfaceVariant),
            ),
          ],
          if (isNoAnswer && retryLabel != null) ...[
            const SizedBox(height: AppSpacing.sm),
            InkWell(
              onTap: readOnly
                  ? null
                  : () => _changeRetry(context, ref, reminder),
              borderRadius: AppRadii.borderMd,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    Icon(
                      Icons.schedule_rounded,
                      size: 16,
                      color: cs.tertiary,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Expanded(
                      child: Text(
                        'Retry $retryLabel',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: cs.onSurface,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (!readOnly)
                      Text(
                        'Change',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: cs.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
          if (!readOnly) ...[
            const SizedBox(height: AppSpacing.md),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              children: [
                _ActionButton(
                  icon: Icons.call_rounded,
                  label: isNoAnswer ? 'Call again' : 'Call',
                  color: cs.primary,
                  onTap: () => _call(context, ref),
                ),
                if (!isNoAnswer)
                  _ActionButton(
                    icon: Icons.phone_missed_rounded,
                    label: 'No answer',
                    color: cs.tertiary,
                    onTap: () => _noAnswer(context, ref),
                  ),
                _ActionButton(
                  icon: Icons.snooze_rounded,
                  label: 'Skip',
                  color: cs.secondary,
                  onTap: () => _skip(context, ref),
                ),
                _ActionButton(
                  icon: Icons.check_rounded,
                  label: 'Done',
                  color: Colors.green.shade700,
                  onTap: () => _done(context, ref),
                ),
                _ActionButton(
                  icon: Icons.open_in_new_rounded,
                  label: 'Open',
                  color: cs.onSurfaceVariant,
                  onTap: () => context.push('/leads/${lead.id}'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _markOutcome(WidgetRef ref, String outcome) {
    return ref.read(callPlanServiceProvider).markLeadOutcome(
          scheduleId: scheduleId,
          leadId: lead.id,
          outcome: outcome,
        );
  }

  Future<void> _skip(BuildContext context, WidgetRef ref) async {
    await ref.read(reminderServiceProvider).cancelForLead(lead.id);
    await _markOutcome(ref, LeadCallOutcome.skipped);
  }

  Future<void> _changeRetry(
    BuildContext context,
    WidgetRef ref,
    Reminder? existing,
  ) async {
    await showSetReminderSheet(
      context: context,
      ref: ref,
      leadId: lead.id,
      leadName: lead.name,
      existing: existing,
      initialNotes: LeadCallOutcome.noAnswerRetryNote,
      initialDueAt: existing == null
          ? DateTime.now().add(kNoAnswerRetryDelay)
          : null,
    );
  }

  Future<void> _noAnswer(BuildContext context, WidgetRef ref) async {
    await _markOutcome(ref, LeadCallOutcome.noAnswer);
    if (!context.mounted) return;

    final dueAt = DateTime.now().add(kNoAnswerRetryDelay);
    try {
      final perms = await ensureSchedulePermissions(
        context: context,
        ref: ref,
      );
      final created = await ref.read(reminderServiceProvider).createAndSchedule(
            leadId: lead.id,
            leadName: lead.name,
            dueAtMs: dueAt.millisecondsSinceEpoch,
            notes: LeadCallOutcome.noAnswerRetryNote,
          );
      if (context.mounted) {
        final mins = kNoAnswerRetryDelay.inMinutes;
        final base = scheduleSuccessMessage(
          isCallPlan: false,
          hasExactAlarms: perms.hasExactAlarms,
          hasNotifications: perms.hasNotifications,
        );
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              base.startsWith('Reminder')
                  ? base.replaceFirst('Reminder', 'Retry in $mins min')
                  : 'Retry in $mins min — change time anytime.',
            ),
            action: SnackBarAction(
              label: 'Change',
              onPressed: () => _changeRetry(context, ref, created),
            ),
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(scheduleFailureMessage(e))),
        );
      }
    }
  }

  Future<void> _done(BuildContext context, WidgetRef ref) async {
    final picked = await _pickLeadStatus(context, LeadStatus.fromDb(lead.status));
    if (picked == null || !context.mounted) return;

    await ref.read(leadsRepositoryProvider).updateLead(
          lead.id,
          status: Value(picked.dbValue),
        );

    if (picked == LeadStatus.won || picked == LeadStatus.lost) {
      await ref.read(reminderServiceProvider).cancelForLead(lead.id);
      await _markOutcome(ref, LeadCallOutcome.called);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              picked == LeadStatus.won
                  ? 'Marked won — reminder cleared.'
                  : 'Marked lost — reminder cleared.',
            ),
          ),
        );
      }
      return;
    }

    if (!context.mounted) return;
    final saved = await showSetReminderSheet(
      context: context,
      ref: ref,
      leadId: lead.id,
      leadName: lead.name,
      required: true,
      initialNotes: 'Follow up · ${picked.label}',
    );
    if (!context.mounted) return;
    await _markOutcome(ref, LeadCallOutcome.called);
    if (!saved && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No reminder set — lead is under Needs follow-up.'),
        ),
      );
    }
  }

  Future<void> _call(BuildContext context, WidgetRef ref) async {
    final phones =
        await ref.read(leadsRepositoryProvider).getPhonesForLead(lead.id);

    final phone = phones.where((p) => p.isPrimary).firstOrNull ??
        phones.firstOrNull;

    if (phone == null) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No phone number on file.')),
        );
      }
      return;
    }

    final uri = Uri(scheme: 'tel', path: phone.e164);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
      await ref
          .read(leadsRepositoryProvider)
          .updateLead(lead.id, status: const Value('CONTACTED'));
      await _markOutcome(ref, LeadCallOutcome.called);

      if (!context.mounted) return;
      final saved = await showSetReminderSheet(
        context: context,
        ref: ref,
        leadId: lead.id,
        leadName: lead.name,
        required: true,
        initialNotes: 'Follow up after call',
      );
      if (!saved && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No reminder set — lead is under Needs follow-up.'),
          ),
        );
      }
    }
  }
}

Future<LeadStatus?> _pickLeadStatus(
  BuildContext context,
  LeadStatus current,
) {
  return showModalBottomSheet<LeadStatus>(
    context: context,
    showDragHandle: true,
    builder: (ctx) {
      final theme = Theme.of(ctx);
      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.sm,
                AppSpacing.lg,
                AppSpacing.md,
              ),
              child: Text(
                'Update lead status',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            for (final status in LeadStatus.values)
              ListTile(
                title: Text(status.label),
                trailing: status == current
                    ? Icon(Icons.check_rounded,
                        color: theme.colorScheme.primary)
                    : null,
                onTap: () => Navigator.of(ctx).pop(status),
              ),
            const SizedBox(height: AppSpacing.md),
          ],
        ),
      );
    },
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// Small UI pieces
// ─────────────────────────────────────────────────────────────────────────────

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: AppRadii.borderPill,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.xs + 2,
        ),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          border: Border.all(color: color.withValues(alpha: 0.3)),
          borderRadius: AppRadii.borderPill,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(width: AppSpacing.xs),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OutcomeTag extends StatelessWidget {
  const _OutcomeTag({
    required this.label,
    required this.foreground,
    required this.background,
  });

  final String label;
  final Color foreground;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: background,
        borderRadius: AppRadii.borderPill,
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: foreground,
              fontWeight: FontWeight.w700,
            ),
      ),
    );
  }
}

class _FilterBanner extends StatelessWidget {
  const _FilterBanner({required this.type});

  final String type;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.sm,
      ),
      color: cs.secondaryContainer.withValues(alpha: 0.5),
      child: Row(
        children: [
          Icon(Icons.filter_list_rounded,
              size: 16, color: cs.onSecondaryContainer),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              'Filtered by: $type',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                color: cs.onSecondaryContainer,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProgressHeader extends StatelessWidget {
  const _ProgressHeader({
    required this.title,
    required this.subtitle,
    required this.progress,
    required this.state,
    this.closeReason,
  });

  final String title;
  final String subtitle;
  final ScheduleProgress progress;
  final String state;
  final String? closeReason;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final pct = progress.percent;
    final stillOpen = progress.remaining + progress.noAnswer;
    final meta = progress.total == 0
        ? 'No pinned leads yet'
        : '${progress.called} called · $stillOpen left'
            '${progress.noAnswer > 0 ? ' · ${progress.noAnswer} no answer' : ''}'
            '${progress.skipped > 0 ? ' · ${progress.skipped} skipped' : ''}'
            '${progress.deferred > 0 ? ' · ${progress.deferred} deferred' : ''}';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.md,
      ),
      decoration: BoxDecoration(
        color: cs.primaryContainer.withValues(alpha: 0.35),
        border: Border(
          bottom: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.5)),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: theme.textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.bold),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              _StateChip(state: state, closeReason: closeReason),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: theme.textTheme.bodySmall
                ?.copyWith(color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: AppRadii.borderPill,
                  child: LinearProgressIndicator(
                    value: progress.total == 0 ? 0 : progress.ratio,
                    minHeight: 6,
                    backgroundColor:
                        cs.outlineVariant.withValues(alpha: 0.3),
                    valueColor: AlwaysStoppedAnimation(cs.primary),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Text(
                progress.total == 0 ? '—' : '$pct%',
                style: theme.textTheme.labelSmall
                    ?.copyWith(color: cs.onSurfaceVariant),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            meta,
            style: theme.textTheme.labelSmall
                ?.copyWith(color: cs.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _StateChip extends StatelessWidget {
  const _StateChip({required this.state, this.closeReason});

  final String state;
  final String? closeReason;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final label = switch (state) {
      CallPlanState.active => 'Active',
      CallPlanState.done => 'Done',
      CallPlanState.closed => ScheduleCloseReason.label(closeReason),
      _ => 'Upcoming',
    };
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: 2,
      ),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest,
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

String _formatScheduleDate(int triggerAtMs) {
  final dt = DateTime.fromMillisecondsSinceEpoch(triggerAtMs).toLocal();
  final now = DateTime.now();
  final isToday =
      dt.year == now.year && dt.month == now.month && dt.day == now.day;
  final dayLabel = isToday
      ? 'Today'
      : '${_weekday(dt.weekday)}, ${_monthAbbr(dt.month)} ${dt.day}';
  final h = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
  final m = dt.minute.toString().padLeft(2, '0');
  final ampm = dt.hour < 12 ? 'AM' : 'PM';
  return '$dayLabel · $h:$m $ampm';
}

String _weekday(int d) =>
    ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][d - 1];
String _monthAbbr(int m) => [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec'
    ][m - 1];
