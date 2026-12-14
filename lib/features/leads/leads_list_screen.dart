import 'package:drift/drift.dart' hide Column;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/providers.dart';
import '../../core/db/database.dart';
import '../../core/db/leads_repository.dart';
import '../../core/models/lead_status.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/widgets/app_bar_count_title.dart';
import '../../core/widgets/app_bottom_sheet.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_content_container.dart';
import '../../core/widgets/app_empty_state.dart';
import '../../core/widgets/app_error_state.dart';
import '../../core/widgets/app_loading_state.dart';
import '../../core/widgets/app_status_pill.dart';
import '../../core/widgets/lead_avatar.dart';
import '../../core/widgets/relative_time_label.dart';
import '../../l10n/app_localizations.dart';
import '../reminders/schedule_time_presets.dart';
import '../search/lead_filter.dart';
import '../search/lead_filter_sheet.dart';
import 'leads_list_controller.dart';

// ─────────────────────────────────────────────────────────────────────────────
// LeadsListScreen
// ─────────────────────────────────────────────────────────────────────────────

class LeadsListScreen extends ConsumerStatefulWidget {
  const LeadsListScreen({super.key});

  @override
  ConsumerState<LeadsListScreen> createState() => _LeadsListScreenState();
}

class _LeadsListScreenState extends ConsumerState<LeadsListScreen> {
  final TextEditingController _searchController = TextEditingController();
  late final LeadsListController _controller;
  String _searchQuery = '';
  LeadStatus? _selectedStatusFilter;
  String? _selectedBusinessType;
  bool _needsFollowUp = false;
  LeadFilter _advancedFilter = LeadFilter.empty;

  @override
  void initState() {
    super.initState();
    _controller = LeadsListController(
      leadsRepo: ref.read(leadsRepositoryProvider),
      lookupIndexService: ref.read(lookupIndexServiceProvider),
    );
    _controller.addListener(_onControllerChanged);
  }

  void _onControllerChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerChanged);
    _controller.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) =>
      setState(() => _searchQuery = value.trim());

  void _clearSearchAndFilters() {
    _searchController.clear();
    setState(() {
      _searchQuery = '';
      _selectedStatusFilter = null;
      _selectedBusinessType = null;
      _needsFollowUp = false;
      _advancedFilter = LeadFilter.empty;
    });
  }

  Future<void> _openAdvancedFilterSheet() async {
    final result = await LeadFilterSheet.show(context, _advancedFilter);
    if (result != null) setState(() => _advancedFilter = result);
  }

  void _showAddLeadOptions() {
    AppBottomSheet.show<void>(
      context: context,
      builder: (ctx) {
        final cs = Theme.of(ctx).colorScheme;
        return AppBottomSheet(
          title: 'Add a Lead',
          scrollable: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _AddOptionTile(
                icon: Icons.edit_rounded,
                iconColor: cs.primary,
                title: 'Add Manually',
                subtitle: 'Type name, phones, and notes',
                onTap: () {
                  Navigator.of(ctx).pop();
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (context.mounted) context.push('/leads/add');
                  });
                },
              ),
              const SizedBox(height: AppSpacing.xs),
              _AddOptionTile(
                icon: Icons.content_paste_rounded,
                iconColor: cs.secondary,
                title: 'Paste from Clipboard',
                subtitle: 'Parse contact from copied text',
                onTap: () {
                  Navigator.of(ctx).pop();
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (context.mounted) context.push('/leads/paste');
                  });
                },
              ),
              const SizedBox(height: AppSpacing.xs),
              _AddOptionTile(
                icon: Icons.upload_file_rounded,
                iconColor: cs.onSurfaceVariant,
                title: 'Import from File',
                subtitle: 'CSV or Excel spreadsheet',
                onTap: () {
                  Navigator.of(ctx).pop();
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (context.mounted) context.push('/import');
                  });
                },
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final leadsAsync = ref.watch(watchLeadsProvider);

    return Scaffold(
      appBar: AppBar(
        titleSpacing: AppSpacing.lg,
        title: leadsAsync.maybeWhen(
          data: (allLeads) => AppBarCountTitle(
            title: l10n?.appTitle ?? 'Kiko',
            countLabel:
                '${allLeads.where((l) => !l.archived).length} leads',
          ),
          orElse: () => AppBarCountTitle(
            title: l10n?.appTitle ?? 'Kiko',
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
            icon: const Icon(Icons.upload_file_rounded),
            tooltip: l10n?.importLeads ?? 'Import Leads',
            onPressed: () => context.push('/import'),
          ),
          const SizedBox(width: AppSpacing.xs),
          IconButton(
            style: IconButton.styleFrom(
              backgroundColor: cs.surfaceContainerLowest,
              side: BorderSide(
                color: cs.outlineVariant.withValues(alpha: 0.6),
              ),
            ),
            icon: const Icon(Icons.download_rounded),
            tooltip: l10n?.exportLeads ?? 'Export Leads',
            onPressed: () => context.push('/export'),
          ),
          const SizedBox(width: AppSpacing.sm),
        ],
      ),
      body: AppContentContainer(
        child: leadsAsync.when(
          loading: () => const AppPinSkeleton(),
          error: (err, _) => AppErrorState(
            error: err,
            onRetry: () => ref.invalidate(watchLeadsProvider),
          ),
          data: (allLeads) {
            final businessTypes = allLeads
                .map((l) => l.businessType?.trim())
                .where((b) => b != null && b.isNotEmpty)
                .cast<String>()
                .toSet()
                .toList()
              ..sort();

            final pendingReminderIds = ref
                    .watch(pendingRemindersProvider)
                    .valueOrNull
                    ?.map((r) => r.leadId)
                    .toSet() ??
                <String>{};

            final needsFollowUpLeads = allLeads
                .where(
                  (l) =>
                      !l.archived &&
                      isOpenDealStatus(l.status) &&
                      !pendingReminderIds.contains(l.id),
                )
                .toList();

            final hasAnyFilter = _searchQuery.isNotEmpty ||
                _selectedStatusFilter != null ||
                _selectedBusinessType != null ||
                _needsFollowUp ||
                _advancedFilter.hasActiveFilters;

            final combinedFilter = _advancedFilter.copyWith(
              keyword: _searchQuery,
              statuses: _needsFollowUp
                  ? LeadStatus.values
                      .where((s) =>
                          s != LeadStatus.won && s != LeadStatus.lost)
                      .toSet()
                  : (_selectedStatusFilter != null
                      ? {_selectedStatusFilter!}
                      : _advancedFilter.statuses),
              hasReminder: _needsFollowUp ? false : _advancedFilter.hasReminder,
            );

            Widget buildList(List<Lead> leads) {
              final visible = leads
                  .where((l) => !_controller.isPendingDelete(l.id))
                  .toList();

              if (visible.isEmpty) {
                if (allLeads.isEmpty) {
                  return _PinboardEmptyState(
                    onAddLead: () => context.push('/leads/add'),
                    onPasteLead: () => context.push('/leads/paste'),
                  );
                }
                if (_needsFollowUp) {
                  return AppEmptyState(
                    icon: Icons.check_circle_outline_rounded,
                    title: 'All open leads have reminders',
                    message:
                        'Every open deal has a planned follow-up. Nice work.',
                    primaryActionLabel: 'Show all leads',
                    onPrimaryAction: () =>
                        setState(() => _needsFollowUp = false),
                  );
                }
                return AppEmptyState(
                  icon: Icons.search_off_rounded,
                  title: 'No matching leads',
                  message:
                      'Try different search terms or clear filters.',
                  primaryActionLabel: 'Clear filters',
                  onPrimaryAction: _clearSearchAndFilters,
                );
              }

              final idsKey = visible.map((l) => l.id).join('\u0001');
              final extrasAsync = ref.watch(leadListExtrasProvider(idsKey));

              return RefreshIndicator(
                onRefresh: () async => ref.invalidate(watchLeadsProvider),
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    AppSpacing.xs,
                    AppSpacing.lg,
                    AppSpacing.shellListBottomPadding,
                  ),
                  itemCount: visible.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(height: AppSpacing.pinCardGap),
                  itemBuilder: (context, i) {
                    final lead = visible[i];
                    final extras = extrasAsync.whenOrNull(
                              data: (m) => m[lead.id],
                            ) ??
                        LeadListExtras.empty;
                    return _SwipeableLeadCard(
                      lead: lead,
                      extras: extras,
                      controller: _controller,
                    );
                  },
                ),
              );
            }

            return Column(
              children: [
                // ── Search bar ─────────────────────────────────────────────
                Padding(
                  padding: const EdgeInsets.fromLTRB(AppSpacing.lg,
                      AppSpacing.xs, AppSpacing.lg, AppSpacing.xs),
                  child: Container(
                    decoration: BoxDecoration(
                      color: cs.surfaceContainerHigh,
                      borderRadius: AppRadii.borderPill,
                      border: Border.all(
                          color: cs.outlineVariant.withValues(alpha: 0.5),
                          width: 1),
                    ),
                    padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md),
                    child: Row(
                      children: [
                        Icon(Icons.search_rounded,
                            color: cs.onSurfaceVariant),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: TextField(
                            controller: _searchController,
                            onChanged: _onSearchChanged,
                            textInputAction: TextInputAction.search,
                            decoration: InputDecoration(
                              hintText: l10n?.search != null
                                  ? '${l10n!.search}…'
                                  : 'Search leads…',
                              hintStyle: theme.textTheme.bodyMedium
                                  ?.copyWith(color: cs.outline),
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              filled: false,
                              contentPadding: const EdgeInsets.symmetric(
                                  vertical: AppSpacing.md),
                            ),
                          ),
                        ),
                        if (_searchQuery.isNotEmpty)
                          IconButton(
                            icon: const Icon(Icons.clear_rounded, size: 20),
                            tooltip: 'Clear search',
                            onPressed: () {
                              _searchController.clear();
                              _onSearchChanged('');
                            },
                          ),
                        IconButton(
                          icon: Badge(
                            isLabelVisible:
                                _advancedFilter.hasActiveFilters,
                            label: Text(
                              _advancedFilter.statuses.length.toString(),
                              style: const TextStyle(fontSize: 10),
                            ),
                            child: Icon(
                              Icons.tune_rounded,
                              color: _advancedFilter.hasActiveFilters
                                  ? cs.primary
                                  : cs.onSurfaceVariant,
                            ),
                          ),
                          tooltip: 'Filter leads',
                          onPressed: _openAdvancedFilterSheet,
                        ),
                      ],
                    ),
                  ),
                ),

                // ── Filter chips ───────────────────────────────────────────
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.lg,
                    ),
                    child: Row(
                      children: [
                        Padding(
                          padding:
                              const EdgeInsets.only(right: AppSpacing.sm),
                          child: FilterChip(
                            visualDensity: VisualDensity.compact,
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                            selected: _selectedStatusFilter == null &&
                                !_needsFollowUp,
                            label: Text('All · ${allLeads.length}'),
                            onSelected: (_) => setState(() {
                              _selectedStatusFilter = null;
                              _needsFollowUp = false;
                            }),
                          ),
                        ),
                        Padding(
                          padding:
                              const EdgeInsets.only(right: AppSpacing.sm),
                          child: FilterChip(
                            visualDensity: VisualDensity.compact,
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                            selected: _needsFollowUp,
                            avatar: Icon(
                              Icons.notifications_none_rounded,
                              size: 16,
                              color: _needsFollowUp
                                  ? cs.onSecondaryContainer
                                  : cs.onSurfaceVariant,
                            ),
                            label: Text(
                              'Needs follow-up · ${needsFollowUpLeads.length}',
                            ),
                            onSelected: (selected) => setState(() {
                              _needsFollowUp = selected;
                              if (selected) {
                                _selectedStatusFilter = null;
                              }
                            }),
                          ),
                        ),
                        ...LeadStatus.values.map((status) {
                          final count = allLeads
                              .where((l) =>
                                  LeadStatus.fromDb(l.status) == status)
                              .length;
                          return Padding(
                            padding: const EdgeInsets.only(
                                right: AppSpacing.sm),
                            child: FilterChip(
                              visualDensity: VisualDensity.compact,
                              materialTapTargetSize:
                                  MaterialTapTargetSize.shrinkWrap,
                              selected: !_needsFollowUp &&
                                  _selectedStatusFilter == status,
                              label: Text('${status.label} · $count'),
                              onSelected: (selected) => setState(() {
                                _needsFollowUp = false;
                                _selectedStatusFilter =
                                    selected ? status : null;
                              }),
                            ),
                          );
                        }),
                        ...businessTypes.map((biz) {
                          final selected = _selectedBusinessType == biz;
                          return Padding(
                            padding: const EdgeInsets.only(
                                right: AppSpacing.sm),
                            child: FilterChip(
                              visualDensity: VisualDensity.compact,
                              materialTapTargetSize:
                                  MaterialTapTargetSize.shrinkWrap,
                              selected: selected,
                              avatar: const Icon(
                                Icons.business_outlined,
                                size: 16,
                              ),
                              label: Text(biz),
                              onSelected: (v) => setState(() =>
                                  _selectedBusinessType = v ? biz : null),
                            ),
                          );
                        }),
                        if (hasAnyFilter)
                          Padding(
                            padding: const EdgeInsets.only(
                                right: AppSpacing.sm),
                            child: ActionChip(
                              visualDensity: VisualDensity.compact,
                              materialTapTargetSize:
                                  MaterialTapTargetSize.shrinkWrap,
                              avatar: const Icon(
                                Icons.filter_alt_off_rounded,
                                size: 16,
                              ),
                              label: const Text('Clear All'),
                              onPressed: _clearSearchAndFilters,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),

                // ── Lead list ──────────────────────────────────────────────
                Expanded(
                  child: _needsFollowUp &&
                          _searchQuery.isEmpty &&
                          _selectedBusinessType == null &&
                          !_advancedFilter.hasActiveFilters
                      ? buildList(needsFollowUpLeads)
                      : !hasAnyFilter
                          ? buildList(
                              _advancedFilter.includeArchived
                                  ? allLeads
                                  : allLeads
                                      .where((l) => !l.archived)
                                      .toList(),
                            )
                          : ref
                              .watch(filteredLeadsProvider(combinedFilter))
                              .when(
                                loading: () => const AppPinSkeleton(),
                                error: (e, _) => AppErrorState(
                                  error: e,
                                  onRetry: () => ref.invalidate(
                                    filteredLeadsProvider(combinedFilter),
                                  ),
                                ),
                                data: (results) {
                                  var filtered = results;
                                  if (_selectedBusinessType != null) {
                                    filtered = results
                                        .where((l) =>
                                            l.businessType ==
                                            _selectedBusinessType)
                                        .toList();
                                  }
                                  if (_needsFollowUp) {
                                    filtered = filtered
                                        .where(
                                          (l) =>
                                              isOpenDealStatus(l.status) &&
                                              !pendingReminderIds
                                                  .contains(l.id),
                                        )
                                        .toList();
                                  }
                                  return buildList(filtered);
                                },
                              ),
                ),
              ],
            );
          },
        ),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      floatingActionButton: Padding(
        padding: AppSpacing.shellFabBottomPadding(context),
        child: FloatingActionButton.extended(
          heroTag: 'fab_add_lead',
          onPressed: _showAddLeadOptions,
          tooltip: 'Add lead',
          elevation: 2,
          highlightElevation: 4,
          icon: const Icon(Icons.add_rounded, size: 20),
          label: const Text(
            'Add Lead',
            style: TextStyle(fontWeight: FontWeight.w600, letterSpacing: 0.2),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _AddOptionTile
// ─────────────────────────────────────────────────────────────────────────────

class _AddOptionTile extends StatelessWidget {
  const _AddOptionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.iconColor,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final color = iconColor ?? cs.primary;
    return InkWell(
      onTap: onTap,
      borderRadius: AppRadii.borderMd,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: AppRadii.borderMd,
              ),
              child: Icon(icon, color: color),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    subtitle,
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
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _PinboardEmptyState — Stitch leads-empty-state (pin icon + dual CTAs)
// ─────────────────────────────────────────────────────────────────────────────

class _PinboardEmptyState extends StatelessWidget {
  const _PinboardEmptyState({
    required this.onAddLead,
    required this.onPasteLead,
  });

  final VoidCallback onAddLead;
  final VoidCallback onPasteLead;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: cs.surfaceContainerHighest,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.push_pin_rounded,
                size: 40,
                color: cs.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            Text(
              'Your board is empty',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
                color: cs.onSurface,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Add your first lead to get started',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: cs.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            SizedBox(
              width: double.infinity,
              height: 56,
              child: FilledButton.icon(
                onPressed: onPasteLead,
                icon: const Icon(Icons.content_paste_rounded),
                label: const Text('Paste Lead'),
                style: FilledButton.styleFrom(
                  shape: const StadiumBorder(),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            SizedBox(
              width: double.infinity,
              height: 56,
              child: OutlinedButton.icon(
                onPressed: onAddLead,
                icon: const Icon(Icons.add_rounded),
                label: const Text('Add Manually'),
                style: OutlinedButton.styleFrom(
                  shape: const StadiumBorder(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _SwipeableLeadCard
//
// Accepts LeadListExtras (batched) — no per-row leadPhonesProvider watch.
// Long-press sheet covers Call / Change status / Delete.
// ─────────────────────────────────────────────────────────────────────────────

class _SwipeableLeadCard extends ConsumerWidget {
  const _SwipeableLeadCard({
    required this.lead,
    required this.extras,
    required this.controller,
  });

  final Lead lead;
  final LeadListExtras extras;
  final LeadsListController controller;

  Future<void> _callLead(BuildContext context, WidgetRef ref) async {
    final phone = extras.primaryPhone;
    if (phone != null) {
      final uri = Uri(scheme: 'tel', path: phone);
      if (await canLaunchUrl(uri)) await launchUrl(uri);
    } else if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('No phone number recorded for this lead')),
      );
    }
  }

  Future<void> _changeStatus(BuildContext context, WidgetRef ref) async {
    final current = LeadStatus.fromDb(lead.status);
    final next = await AppStatusPickerSheet.show(context, current);
    if (next != null && next != current && context.mounted) {
      await ref.read(leadsRepositoryProvider).updateLead(
            lead.id,
            status: Value(next.dbValue),
          );
    }
  }

  Future<void> _confirmAndDelete(
      BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Lead?'),
        content: Text(
          'Delete "${lead.name}"?\n\nThis permanently removes call history, '
          'images, reminders, and recording links.',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: Theme.of(ctx).colorScheme.error),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      await controller.startDelete(
        lead,
        scaffoldMessenger: ScaffoldMessenger.of(context),
        actionTextColor: Theme.of(context).colorScheme.primary,
      );
    }
  }

  void _showContextSheet(BuildContext context, WidgetRef ref) {
    final status = LeadStatus.fromDb(lead.status);
    final cs = Theme.of(context).colorScheme;
    AppBottomSheet.show<void>(
      context: context,
      builder: (ctx) => AppBottomSheet(
        title: lead.name,
        subtitle: lead.businessType ?? status.label,
        scrollable: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _AddOptionTile(
              icon: Icons.call_rounded,
              title: 'Call',
              subtitle: extras.primaryPhone ?? 'No number saved',
              onTap: () {
                Navigator.of(ctx).pop();
                _callLead(context, ref);
              },
            ),
            _AddOptionTile(
              icon: Icons.swap_horiz_rounded,
              title: 'Change Status',
              subtitle: 'Current: ${status.label}',
              onTap: () {
                Navigator.of(ctx).pop();
                _changeStatus(context, ref);
              },
            ),
            _AddOptionTile(
              icon: Icons.delete_outline_rounded,
              title: 'Delete',
              subtitle: 'Remove this lead permanently',
              iconColor: cs.error,
              onTap: () {
                Navigator.of(ctx).pop();
                _confirmAndDelete(context, ref);
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = LeadStatus.fromDb(lead.status);
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final contactLabel = formatRelativeContact(lead.lastContactAt);

    return Dismissible(
      key: ValueKey('lead_${lead.id}'),
      direction: DismissDirection.horizontal,
      confirmDismiss: (direction) async {
        if (direction == DismissDirection.startToEnd) {
          await _callLead(context, ref);
          return false;
        }
        return true;
      },
      onDismissed: (direction) {
        if (direction == DismissDirection.endToStart) {
          controller.startDelete(
            lead,
            scaffoldMessenger: ScaffoldMessenger.of(context),
            actionTextColor: cs.primary,
          );
        }
      },
      background: Container(
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
        decoration: BoxDecoration(
          color: cs.primaryContainer,
          borderRadius: AppRadii.pinCard,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.call_rounded, color: cs.onPrimaryContainer),
            const SizedBox(width: AppSpacing.sm),
            Text('Call',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: cs.onPrimaryContainer,
                  fontWeight: FontWeight.w700,
                )),
          ],
        ),
      ),
      secondaryBackground: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
        decoration: BoxDecoration(
          color: cs.errorContainer,
          borderRadius: AppRadii.pinCard,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Text('Delete',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: cs.onErrorContainer,
                  fontWeight: FontWeight.w700,
                )),
            const SizedBox(width: AppSpacing.sm),
            Icon(Icons.delete_outline_rounded,
                color: cs.onErrorContainer),
          ],
        ),
      ),
      child: AppPinCard(
        onTap: () => context.push('/leads/${lead.id}'),
        onLongPress: () => _showContextSheet(context, ref),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm + 2,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            LeadAvatar(
              name: lead.name,
              imagePath: extras.firstImagePath,
              size: AppSpacing.pinAvatarMd,
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Text(
                          lead.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            fontWeight: FontWeight.w600,
                            height: 1.2,
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Semantics(
                        button: true,
                        label: 'Status: ${status.label}. Tap to change',
                        child: AppStatusPill(
                          status: status,
                          compact: true,
                          onTap: () => _changeStatus(context, ref),
                        ),
                      ),
                    ],
                  ),
                  // Single condensed meta line: type · phone · timestamp
                  Builder(builder: (context) {
                    final parts = <String>[
                      if (lead.businessType != null &&
                          lead.businessType!.trim().isNotEmpty)
                        lead.businessType!.trim(),
                      if (extras.primaryPhone != null) extras.primaryPhone!,
                      if (extras.extraPhoneCount > 0)
                        '+${extras.extraPhoneCount}',
                      ?contactLabel,
                    ];
                    if (parts.isEmpty) return const SizedBox.shrink();
                    return Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        parts.join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: cs.onSurfaceVariant,
                          height: 1.3,
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            // Call button — softer, icon-only
            InkWell(
              onTap: () => _callLead(context, ref),
              borderRadius: AppRadii.borderLg,
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.sm),
                child: Icon(
                  Icons.call_rounded,
                  size: 20,
                  color: cs.secondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
