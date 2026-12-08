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

// ─────────────────────────────────────────────────────────────────────────────
// CallPlanScreen
// ─────────────────────────────────────────────────────────────────────────────
//
// Shown when a Call Plan alarm fires (route: /call-plan/:scheduleId).
//
// Lead priority order (spec §6):
//   1. Chosen leads  — explicitly picked for this schedule (CallPlanLeads rows)
//   2. Business-type filter — if schedule has filterBusinessType set
//   3. Due-today     — leads with a PENDING reminder due today
//
// Each lead row shows:
//   Call     → launches tel: intent, marks lead as CONTACTED
//   Snooze   → removes from this session (not from DB)
//   Done     → marks CallPlanLead.done = true (or just removes from list)
//   Open     → navigates to /leads/:id
//
// Empty state has a "Choose Leads" shortcut (routes to leads list).
// ─────────────────────────────────────────────────────────────────────────────

class CallPlanScreen extends ConsumerStatefulWidget {
  const CallPlanScreen({super.key, required this.scheduleId});

  final String scheduleId;

  @override
  ConsumerState<CallPlanScreen> createState() => _CallPlanScreenState();
}

class _CallPlanScreenState extends ConsumerState<CallPlanScreen> {
  /// Leads removed from the session via Snooze (not persisted).
  final Set<String> _snoozed = {};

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
            onRetry: () => ref.invalidate(callPlanScheduleProvider(widget.scheduleId)),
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
                message: 'This call plan schedule does not exist or was deleted.',
              ),
            ),
          );
        }
        return _CallPlanBody(
          schedule: schedule,
          snoozed: _snoozed,
          onSnooze: (id) => setState(() => _snoozed.add(id)),
          onDone: () {
            // Mark schedule done and pop.
            ref
                .read(callPlanRepositoryProvider)
                .markScheduleDone(widget.scheduleId);
            if (context.mounted) context.pop();
          },
        );
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _CallPlanBody
// ─────────────────────────────────────────────────────────────────────────────

class _CallPlanBody extends ConsumerWidget {
  const _CallPlanBody({
    required this.schedule,
    required this.snoozed,
    required this.onSnooze,
    required this.onDone,
  });

  final CallPlanSchedule schedule;
  final Set<String> snoozed;
  final void Function(String leadId) onSnooze;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final leadsAsync = ref.watch(callPlanLeadsProvider(schedule));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Call Plan'),
        actions: [
          TextButton.icon(
            icon: const Icon(Icons.check_circle_outline_rounded),
            label: const Text('Done'),
            onPressed: onDone,
          ),
        ],
      ),
      body: AppContentContainer(
        child: leadsAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => AppErrorState(
            error: e,
            onRetry: () => ref.invalidate(callPlanLeadsProvider(schedule)),
          ),
          data: (leads) {
            final visible = leads
                .where((l) => !snoozed.contains(l.id))
                .toList();

            if (visible.isEmpty) {
              return AppEmptyState(
                icon: Icons.phone_missed_rounded,
                title: 'No leads to call',
                message: 'All leads have been snoozed or marked done.',
                primaryActionLabel: 'Choose Leads',
                onPrimaryAction: () => context.push('/'),
              );
            }

            final done = leads.where((l) => snoozed.contains(l.id)).length;
            final total = leads.length;
            final pct = total == 0 ? 0.0 : done / total;

            return Column(
              children: [
                // Progress header — matches call-plan-execution-light.html
                _ProgressHeader(
                  title: schedule.notes ?? 'Call Plan',
                  subtitle: _formatScheduleDate(schedule.triggerAt),
                  done: done,
                  total: total,
                  progress: pct,
                ),
                if (schedule.filterBusinessType != null)
                  _FilterBanner(type: schedule.filterBusinessType!),
                Expanded(
                  child: ListView.separated(
                    padding: AppSpacing.screenPadding,
                    itemCount: visible.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: AppSpacing.sm),
                    itemBuilder: (_, i) => _LeadCallTile(
                      lead: visible[i],
                      scheduleId: schedule.id,
                      onSnooze: () => onSnooze(visible[i].id),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _LeadCallTile
// ─────────────────────────────────────────────────────────────────────────────

class _LeadCallTile extends ConsumerWidget {
  const _LeadCallTile({
    required this.lead,
    required this.scheduleId,
    required this.onSnooze,
  });

  final Lead lead;
  final String scheduleId;
  final VoidCallback onSnooze;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = LeadStatus.fromDb(lead.status);
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return AppPinCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Name + status ──────────────────────────────────────────────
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
          const SizedBox(height: AppSpacing.md),

          // ── Action buttons ─────────────────────────────────────────────
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: [
              // Call
              _ActionButton(
                icon: Icons.call_rounded,
                label: 'Call',
                color: cs.primary,
                onTap: () => _call(context, ref),
              ),
              // Snooze
              _ActionButton(
                icon: Icons.snooze_rounded,
                label: 'Snooze',
                color: cs.secondary,
                onTap: onSnooze,
              ),
              // Done
              _ActionButton(
                icon: Icons.check_rounded,
                label: 'Done',
                color: Colors.green.shade700,
                onTap: () => _markDone(context, ref),
              ),
              // Open
              _ActionButton(
                icon: Icons.open_in_new_rounded,
                label: 'Open',
                color: cs.onSurfaceVariant,
                onTap: () => context.push('/leads/${lead.id}'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _call(BuildContext context, WidgetRef ref) async {
    // Get primary phone.
    final phones = await ref
        .read(leadsRepositoryProvider)
        .getPhonesForLead(lead.id);

    final phone = phones.firstWhereOrNull((p) => p.isPrimary) ??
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
      // Mark as CONTACTED.
      await ref
          .read(leadsRepositoryProvider)
          .updateLead(lead.id, status: const Value('CONTACTED'));
    }
  }

  Future<void> _markDone(BuildContext context, WidgetRef ref) async {
    // Find the CallPlanLead row for this lead in this schedule.
    final rows = await ref
        .read(callPlanRepositoryProvider)
        .getLeadsForSchedule(scheduleId);

    final row = rows.firstWhereOrNull((r) => r.leadId == lead.id);
    if (row != null) {
      await ref
          .read(callPlanRepositoryProvider)
          .markLeadDone(row.id);
    }
    // Remove from visible list via snooze mechanism (parent will rebuild).
    onSnooze();
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _ActionButton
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

// ─────────────────────────────────────────────────────────────────────────────
// _FilterBanner
// ─────────────────────────────────────────────────────────────────────────────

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

// ─────────────────────────────────────────────────────────────────────────────
// Extension helpers
// ─────────────────────────────────────────────────────────────────────────────

extension _IterableExt<T> on Iterable<T> {
  T? get firstOrNull {
    final it = iterator;
    return it.moveNext() ? it.current : null;
  }

  T? firstWhereOrNull(bool Function(T) test) {
    for (final e in this) {
      if (test(e)) return e;
    }
    return null;
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _ProgressHeader — matches call-plan-execution-light.html progress section
// ─────────────────────────────────────────────────────────────────────────────

class _ProgressHeader extends StatelessWidget {
  const _ProgressHeader({
    required this.title,
    required this.subtitle,
    required this.done,
    required this.total,
    required this.progress,
  });

  final String title;
  final String subtitle;
  final int done;
  final int total;
  final double progress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final pct = (progress * 100).round();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg, AppSpacing.md, AppSpacing.lg, AppSpacing.md),
      decoration: BoxDecoration(
        color: cs.primaryContainer.withValues(alpha: 0.35),
        border: Border(
            bottom: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.5))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: theme.textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.bold),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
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
                    value: progress,
                    minHeight: 6,
                    backgroundColor: cs.outlineVariant.withValues(alpha: 0.3),
                    valueColor: AlwaysStoppedAnimation(cs.primary),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Text(
                '$done / $total called · $pct%',
                style: theme.textTheme.labelSmall
                    ?.copyWith(color: cs.onSurfaceVariant),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

String _formatScheduleDate(int triggerAtMs) {
  final dt = DateTime.fromMillisecondsSinceEpoch(triggerAtMs).toLocal();
  final now = DateTime.now();
  final isToday = dt.year == now.year &&
      dt.month == now.month &&
      dt.day == now.day;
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
String _monthAbbr(int m) =>
    ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'][m-1];
