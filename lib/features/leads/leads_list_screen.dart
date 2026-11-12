import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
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
import '../../l10n/app_localizations.dart';

/// Leads List Screen with Pinterest-inspired Card Layout and Swipe Actions
class LeadsListScreen extends ConsumerStatefulWidget {
  const LeadsListScreen({super.key});

  @override
  ConsumerState<LeadsListScreen> createState() => _LeadsListScreenState();
}

class _LeadsListScreenState extends ConsumerState<LeadsListScreen> {
  LeadStatus? _selectedStatusFilter;

  @override
  Widget build(BuildContext context) {
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final leadsAsync = ref.watch(watchLeadsProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          l10n?.appTitle ?? 'Kiko',
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
            color: cs.primary,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.search_rounded),
            tooltip: l10n?.search ?? 'Search',
            onPressed: () => context.push('/search'),
          ),
          IconButton(
            icon: const Icon(Icons.content_paste_rounded),
            tooltip: 'Paste lead',
            onPressed: () => context.push('/leads/paste'),
          ),
          PopupMenuButton<_SecondaryAction>(
            icon: const Icon(Icons.more_vert_rounded),
            tooltip: 'More actions',
            onSelected: (action) {
              switch (action) {
                case _SecondaryAction.importLeads:
                  context.push('/import');
                case _SecondaryAction.exportLeads:
                  context.push('/export');
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: _SecondaryAction.importLeads,
                child: ListTile(
                  leading: const Icon(Icons.upload_file_rounded),
                  title: Text(l10n?.importLeads ?? 'Import Leads'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              PopupMenuItem(
                value: _SecondaryAction.exportLeads,
                child: ListTile(
                  leading: const Icon(Icons.download_rounded),
                  title: Text(l10n?.exportLeads ?? 'Export Leads'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ],
          ),
        ],
      ),
      body: AppContentContainer(
        child: leadsAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) => AppErrorState(
            error: err,
            onRetry: () => ref.invalidate(watchLeadsProvider),
          ),
          data: (allLeads) {
            final filteredLeads = _selectedStatusFilter == null
                ? allLeads
                : allLeads
                    .where((l) => LeadStatus.fromDb(l.status) == _selectedStatusFilter)
                    .toList();

            return Column(
              children: [
                // ── Status Filter Chips Bar ─────────────────────────────────
                SizedBox(
                  height: 48,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(right: AppSpacing.sm),
                        child: FilterChip(
                          selected: _selectedStatusFilter == null,
                          label: Text('All (${allLeads.length})'),
                          onSelected: (_) => setState(() => _selectedStatusFilter = null),
                        ),
                      ),
                      ...LeadStatus.values.map((status) {
                        final count = allLeads
                            .where((l) => LeadStatus.fromDb(l.status) == status)
                            .length;
                        if (count == 0 && _selectedStatusFilter != status) {
                          return const SizedBox.shrink();
                        }
                        return Padding(
                          padding: const EdgeInsets.only(right: AppSpacing.sm),
                          child: FilterChip(
                            selected: _selectedStatusFilter == status,
                            label: Text('${status.label} ($count)'),
                            onSelected: (selected) {
                              setState(() {
                                _selectedStatusFilter = selected ? status : null;
                              });
                            },
                          ),
                        );
                      }),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),

                // ── Leads List / Empty State ────────────────────────────────
                Expanded(
                  child: filteredLeads.isEmpty
                      ? (allLeads.isEmpty
                          ? AppEmptyState(
                              icon: Icons.people_outline_rounded,
                              title: 'No leads yet',
                              message: 'Add your first lead manually or paste contact info from your clipboard.',
                              primaryActionLabel: 'Add Lead',
                              onPrimaryAction: () => context.push('/leads/add'),
                              secondaryActionLabel: 'Paste Lead',
                              onSecondaryAction: () => context.push('/leads/paste'),
                            )
                          : Center(
                              child: Padding(
                                padding: AppSpacing.screenPadding,
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.filter_list_off_rounded,
                                        size: 48, color: cs.outline),
                                    const SizedBox(height: AppSpacing.md),
                                    Text(
                                      'No ${_selectedStatusFilter?.label} leads found',
                                      style: theme.textTheme.titleMedium,
                                    ),
                                    const SizedBox(height: AppSpacing.sm),
                                    TextButton(
                                      onPressed: () => setState(() => _selectedStatusFilter = null),
                                      child: const Text('Clear filter'),
                                    ),
                                  ],
                                ),
                              ),
                            ))
                      : RefreshIndicator(
                          onRefresh: () async => ref.invalidate(watchLeadsProvider),
                          child: ListView.separated(
                            padding: const EdgeInsets.fromLTRB(
                              AppSpacing.lg,
                              AppSpacing.xs,
                              AppSpacing.lg,
                              80, // bottom padding for FAB
                            ),
                            itemCount: filteredLeads.length,
                            separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
                            itemBuilder: (context, i) => _SwipeableLeadCard(
                              lead: filteredLeads[i],
                            ),
                          ),
                        ),
                ),
              ],
            );
          },
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab_add_lead',
        onPressed: () => context.push('/leads/add'),
        tooltip: 'Add new lead',
        icon: const Icon(Icons.person_add_rounded),
        label: const Text('Add Lead'),
      ),
    );
  }
}

enum _SecondaryAction { importLeads, exportLeads }

/// Swipeable Lead Card with Quick Actions (Call on swipe right, Delete with Undo on swipe left)
class _SwipeableLeadCard extends ConsumerWidget {
  const _SwipeableLeadCard({required this.lead});

  final Lead lead;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = LeadStatus.fromDb(lead.status);
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final phonesAsync = ref.watch(leadPhonesProvider(lead.id));

    return Dismissible(
      key: ValueKey('lead_${lead.id}'),
      direction: DismissDirection.horizontal,
      confirmDismiss: (direction) async {
        if (direction == DismissDirection.startToEnd) {
          // Swipe right: Quick Call
          final phones = phonesAsync.valueOrNull ?? [];
          if (phones.isNotEmpty) {
            final primary = phones.firstWhere((p) => p.isPrimary, orElse: () => phones.first);
            final uri = Uri(scheme: 'tel', path: primary.e164);
            if (await canLaunchUrl(uri)) {
              await launchUrl(uri);
            }
          } else {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('No phone number recorded for this lead')),
            );
          }
          return false; // Don't dismiss from list
        } else {
          // Swipe left: Delete with Undo SnackBar (Requirement 8)
          final repo = ref.read(leadsRepositoryProvider);
          final phones = await repo.getPhonesForLead(lead.id);
          final sections = await repo.getSectionsForLead(lead.id);

          await repo.deleteLead(lead.id);

          if (context.mounted) {
            ScaffoldMessenger.of(context).clearSnackBars();
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Deleted "${lead.name}"'),
                duration: const Duration(seconds: 5),
                action: SnackBarAction(
                  label: 'Undo',
                  textColor: cs.primary,
                  onPressed: () async {
                    await repo.createLead(
                      name: lead.name,
                      businessType: lead.businessType,
                      status: lead.status,
                      source: lead.source,
                      notes: lead.notes,
                      phones: phones
                          .map((p) => (e164: p.e164, label: p.label, isPrimary: p.isPrimary))
                          .toList(),
                      sections: sections
                          .map((s) => (title: s.title, body: s.body))
                          .toList(),
                    );
                  },
                ),
              ),
            );
          }
          return true; // Dismiss item from list
        }
      },
      background: Container(
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
        decoration: BoxDecoration(
          color: cs.primaryContainer,
          borderRadius: AppRadii.borderLg,
        ),
        child: Row(
          children: [
            Icon(Icons.call_rounded, color: cs.onPrimaryContainer),
            const SizedBox(width: AppSpacing.sm),
            Text('Call', style: TextStyle(color: cs.onPrimaryContainer, fontWeight: FontWeight.bold)),
          ],
        ),
      ),
      secondaryBackground: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
        decoration: BoxDecoration(
          color: cs.errorContainer,
          borderRadius: AppRadii.borderLg,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Text('Delete', style: TextStyle(color: cs.onErrorContainer, fontWeight: FontWeight.bold)),
            const SizedBox(width: AppSpacing.sm),
            Icon(Icons.delete_outline_rounded, color: cs.onErrorContainer),
          ],
        ),
      ),
      child: AppCard(
        onTap: () => context.push('/leads/${lead.id}'),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.md,
        ),
        child: Row(
          children: [
            // Avatar
            CircleAvatar(
              radius: 24,
              backgroundColor: cs.surfaceContainerHigh,
              child: Text(
                lead.name.isNotEmpty ? lead.name[0].toUpperCase() : '?',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: cs.primary,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.md),

            // Lead Name & Business Type / Phone
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    lead.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      if (lead.businessType != null && lead.businessType!.isNotEmpty) ...[
                        Flexible(
                          child: Text(
                            lead.businessType!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        Text('·', style: TextStyle(color: cs.outline)),
                        const SizedBox(width: AppSpacing.xs),
                      ],
                      phonesAsync.when(
                        data: (phones) {
                          if (phones.isEmpty) return const SizedBox.shrink();
                          final primary = phones.firstWhere(
                            (p) => p.isPrimary,
                            orElse: () => phones.first,
                          );
                          return Expanded(
                            child: Text(
                              primary.e164,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: cs.outline,
                              ),
                            ),
                          );
                        },
                        loading: () => const SizedBox.shrink(),
                        error: (_, _) => const SizedBox.shrink(),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.sm),

            // Status Pill
            AppStatusPill(status: status, compact: true),
          ],
        ),
      ),
    );
  }
}
