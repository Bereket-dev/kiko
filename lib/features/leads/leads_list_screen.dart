import 'package:drift/drift.dart' hide Column;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/providers.dart';
import '../../core/db/database.dart';
import '../../core/models/lead_status.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/widgets/app_bottom_sheet.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_content_container.dart';
import '../../core/widgets/app_empty_state.dart';
import '../../core/widgets/app_error_state.dart';
import '../../core/widgets/app_loading_state.dart';
import '../../core/widgets/app_status_pill.dart';
import '../../l10n/app_localizations.dart';
import '../search/lead_filter.dart';
import '../search/lead_filter_sheet.dart';

/// Leads List Screen with persistent search bar, filter chips, bento-style cards,
/// 48dp status pills, swipe actions with Undo, and quick Add/Paste FAB.
class LeadsListScreen extends ConsumerStatefulWidget {
  const LeadsListScreen({super.key});

  @override
  ConsumerState<LeadsListScreen> createState() => _LeadsListScreenState();
}

class _LeadsListScreenState extends ConsumerState<LeadsListScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  LeadStatus? _selectedStatusFilter;
  String? _selectedBusinessType;
  LeadFilter _advancedFilter = LeadFilter.empty;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    setState(() {
      _searchQuery = value.trim();
    });
  }

  void _clearSearchAndFilters() {
    _searchController.clear();
    setState(() {
      _searchQuery = '';
      _selectedStatusFilter = null;
      _selectedBusinessType = null;
      _advancedFilter = LeadFilter.empty;
    });
  }

  Future<void> _openAdvancedFilterSheet() async {
    final result = await LeadFilterSheet.show(context, _advancedFilter);
    if (result != null) {
      setState(() {
        _advancedFilter = result;
      });
    }
  }

  void _showAddLeadOptions() {
    AppBottomSheet.show<void>(
      context: context,
      builder: (ctx) => AppBottomSheet(
        title: 'New Lead Action',
        subtitle: 'Choose how to add or import your contact',
        scrollable: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: Theme.of(ctx).colorScheme.primaryContainer,
                  borderRadius: AppRadii.borderMd,
                ),
                child: Icon(
                  Icons.person_add_rounded,
                  color: Theme.of(ctx).colorScheme.primary,
                ),
              ),
              title: const Text('Add Lead Manually', style: TextStyle(fontWeight: FontWeight.w600)),
              subtitle: const Text('Type lead name, phones, and custom sections'),
              onTap: () {
                Navigator.of(ctx).pop();
                context.push('/leads/add');
              },
            ),
            const SizedBox(height: AppSpacing.sm),
            ListTile(
              leading: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: Theme.of(ctx).colorScheme.secondaryContainer,
                  borderRadius: AppRadii.borderMd,
                ),
                child: Icon(
                  Icons.content_paste_rounded,
                  color: Theme.of(ctx).colorScheme.secondary,
                ),
              ),
              title: const Text('Paste from Clipboard', style: TextStyle(fontWeight: FontWeight.w600)),
              subtitle: const Text('Auto-extract name, phone, and text from paste'),
              onTap: () {
                Navigator.of(ctx).pop();
                context.push('/leads/paste');
              },
            ),
            const SizedBox(height: AppSpacing.sm),
            ListTile(
              leading: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: Theme.of(ctx).colorScheme.surfaceContainerHighest,
                  borderRadius: AppRadii.borderMd,
                ),
                child: Icon(
                  Icons.upload_file_rounded,
                  color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                ),
              ),
              title: const Text('Import from File', style: TextStyle(fontWeight: FontWeight.w600)),
              subtitle: const Text('Import CSV or Excel lead spreadsheets'),
              onTap: () {
                Navigator.of(ctx).pop();
                context.push('/import');
              },
            ),
          ],
        ),
      ),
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
        title: Text(
          l10n?.appTitle ?? 'Kiko',
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
            color: cs.primary,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.upload_file_rounded),
            tooltip: l10n?.importLeads ?? 'Import Leads',
            onPressed: () => context.push('/import'),
          ),
          IconButton(
            icon: const Icon(Icons.download_rounded),
            tooltip: l10n?.exportLeads ?? 'Export Leads',
            onPressed: () => context.push('/export'),
          ),
        ],
      ),
      body: AppContentContainer(
        child: leadsAsync.when(
          loading: () => const AppLoadingState(message: 'Loading leads...'),
          error: (err, _) => AppErrorState(
            error: err,
            onRetry: () => ref.invalidate(watchLeadsProvider),
          ),
          data: (allLeads) {
            // Distinct business types present in current data
            final businessTypes = allLeads
                .map((l) => l.businessType?.trim())
                .where((b) => b != null && b.isNotEmpty)
                .cast<String>()
                .toSet()
                .toList()
              ..sort();

            final bool hasAnyFilter = _searchQuery.isNotEmpty ||
                _selectedStatusFilter != null ||
                _selectedBusinessType != null ||
                _advancedFilter.hasActiveFilters;

            final combinedFilter = _advancedFilter.copyWith(
              keyword: _searchQuery,
              statuses: _selectedStatusFilter != null
                  ? {_selectedStatusFilter!}
                  : _advancedFilter.statuses,
            );

            Widget buildLeadsList(List<Lead> leads) {
              return leads.isEmpty
                  ? (allLeads.isEmpty
                      ? AppEmptyState(
                          icon: Icons.people_outline_rounded,
                          title: 'No leads yet',
                          message:
                              'Add your first lead manually or paste contact info from your clipboard.',
                          primaryActionLabel: 'Add Lead',
                          onPrimaryAction: () => context.push('/leads/add'),
                          secondaryActionLabel: 'Paste Lead',
                          onSecondaryAction: () => context.push('/leads/paste'),
                        )
                      : AppEmptyState(
                          icon: Icons.search_off_rounded,
                          title: 'No matching leads',
                          message:
                              'No leads found matching your search or filters.',
                          primaryActionLabel: 'Clear search & filters',
                          onPrimaryAction: _clearSearchAndFilters,
                        ))
                  : RefreshIndicator(
                      onRefresh: () async => ref.invalidate(watchLeadsProvider),
                      child: ListView.separated(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.lg,
                          AppSpacing.xs,
                          AppSpacing.lg,
                          96, // bottom padding for FAB
                        ),
                        itemCount: leads.length,
                        separatorBuilder: (_, _) =>
                            const SizedBox(height: AppSpacing.sm),
                        itemBuilder: (context, i) => _SwipeableLeadCard(
                          lead: leads[i],
                        ),
                      ),
                    );
            }

            return Column(
              children: [
                // ── Persistent Search Bar at the Top ───────────────────────
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    AppSpacing.xs,
                    AppSpacing.lg,
                    AppSpacing.xs,
                  ),
                  child: Container(
                    decoration: BoxDecoration(
                      color: cs.surfaceContainerHigh,
                      borderRadius: AppRadii.borderPill,
                      border: Border.all(
                        color: cs.outlineVariant.withValues(alpha: 0.5),
                        width: 1,
                      ),
                    ),
                    padding:
                        const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                    child: Row(
                      children: [
                        Icon(Icons.search_rounded, color: cs.onSurfaceVariant),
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
                              hintStyle: theme.textTheme.bodyMedium?.copyWith(
                                color: cs.outline,
                              ),
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              filled: false,
                              contentPadding: const EdgeInsets.symmetric(
                                vertical: AppSpacing.md,
                              ),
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
                            isLabelVisible: _advancedFilter.hasActiveFilters,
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

                // ── Filter Chips Bar ───────────────────────────────────────
                SizedBox(
                  height: 48,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding:
                        const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                    children: [
                      // Status: All Chip
                      Padding(
                        padding: const EdgeInsets.only(right: AppSpacing.sm),
                        child: FilterChip(
                          selected: _selectedStatusFilter == null,
                          label: Text('All (${allLeads.length})'),
                          onSelected: (_) =>
                              setState(() => _selectedStatusFilter = null),
                        ),
                      ),
                      // 6 Fixed Status Chips
                      ...LeadStatus.values.map((status) {
                        final count = allLeads
                            .where((l) => LeadStatus.fromDb(l.status) == status)
                            .length;
                        return Padding(
                          padding: const EdgeInsets.only(right: AppSpacing.sm),
                          child: FilterChip(
                            selected: _selectedStatusFilter == status,
                            label: Text('${status.label} ($count)'),
                            onSelected: (selected) {
                              setState(() {
                                _selectedStatusFilter =
                                    selected ? status : null;
                              });
                            },
                          ),
                        );
                      }),
                      // Business Type Chips (if any exist)
                      if (businessTypes.isNotEmpty) ...[
                        ...businessTypes.map((biz) {
                          final selected = _selectedBusinessType == biz;
                          return Padding(
                            padding: const EdgeInsets.only(right: AppSpacing.sm),
                            child: FilterChip(
                              selected: selected,
                              avatar: const Icon(Icons.business_outlined,
                                  size: 16),
                              label: Text(biz),
                              onSelected: (v) {
                                setState(() {
                                  _selectedBusinessType = v ? biz : null;
                                });
                              },
                            ),
                          );
                        }),
                      ],
                      // Clear All Filters Chip (when any filter is active)
                      if (hasAnyFilter) ...[
                        Padding(
                          padding: const EdgeInsets.only(right: AppSpacing.sm),
                          child: ActionChip(
                            avatar: const Icon(Icons.filter_alt_off_rounded,
                                size: 16),
                            label: const Text('Clear All'),
                            onPressed: _clearSearchAndFilters,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),

                // ── Leads List / Designed Empty States ─────────────────────
                Expanded(
                  child: !hasAnyFilter
                      ? buildLeadsList(
                          _advancedFilter.includeArchived
                              ? allLeads
                              : allLeads.where((l) => !l.archived).toList(),
                        )
                      : FutureBuilder<List<Lead>>(
                          future: ref
                              .read(leadsRepositoryProvider)
                              .queryLeads(combinedFilter),
                          builder: (context, snapshot) {
                            if (snapshot.connectionState ==
                                    ConnectionState.waiting &&
                                !snapshot.hasData) {
                              return const AppLoadingState(
                                  message: 'Searching leads...');
                            }
                            var results = snapshot.data ?? [];
                            if (_selectedBusinessType != null) {
                              results = results
                                  .where((l) =>
                                      l.businessType == _selectedBusinessType)
                                  .toList();
                            }
                            return buildLeadsList(results);
                          },
                        ),
                ),
              ],
            );
          },
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab_add_lead',
        onPressed: _showAddLeadOptions,
        tooltip: 'Add or paste lead',
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add / Paste'),
      ),
    );
  }
}

/// Swipeable Bento-style Lead Card with Quick Actions
/// Swipe right: Call primary phone
/// Swipe left: Delete with Undo snackbar
/// Overflow / Long-press menu: Call, Change status, Delete
class _SwipeableLeadCard extends ConsumerWidget {
  const _SwipeableLeadCard({required this.lead});

  final Lead lead;

  Future<void> _callLead(BuildContext context, WidgetRef ref) async {
    final repo = ref.read(leadsRepositoryProvider);
    final phones = await repo.getPhonesForLead(lead.id);
    if (phones.isNotEmpty) {
      final primary =
          phones.firstWhere((p) => p.isPrimary, orElse: () => phones.first);
      final uri = Uri(scheme: 'tel', path: primary.e164);
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri);
      }
    } else if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No phone number recorded for this lead')),
      );
    }
  }

  Future<void> _changeStatus(BuildContext context, WidgetRef ref) async {
    final currentStatus = LeadStatus.fromDb(lead.status);
    final newStatus = await AppStatusPickerSheet.show(context, currentStatus);
    if (newStatus != null && newStatus != currentStatus) {
      await ref.read(leadsRepositoryProvider).updateLead(
            lead.id,
            status: Value(newStatus.dbValue),
          );
    }
  }

  Future<void> _deleteWithUndo(BuildContext context, WidgetRef ref) async {
    final repo = ref.read(leadsRepositoryProvider);
    final cs = Theme.of(context).colorScheme;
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
                    .map((p) =>
                        (e164: p.e164, label: p.label, isPrimary: p.isPrimary))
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
  }

  Future<void> _confirmAndDelete(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Lead?'),
        content: Text('Are you sure you want to delete "${lead.name}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      await _deleteWithUndo(context, ref);
    }
  }

  void _showLeadBottomSheet(BuildContext context, WidgetRef ref) {
    final status = LeadStatus.fromDb(lead.status);
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    AppBottomSheet.show<void>(
      context: context,
      builder: (ctx) => AppBottomSheet(
        title: lead.name,
        subtitle: lead.businessType ?? 'Status: ${status.label}',
        scrollable: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(Icons.call_rounded, color: cs.primary),
              title: const Text('Call'),
              subtitle: const Text('Call primary phone number'),
              onTap: () {
                Navigator.of(ctx).pop();
                _callLead(context, ref);
              },
            ),
            ListTile(
              leading: Icon(Icons.swap_horiz_rounded, color: cs.secondary),
              title: const Text('Change status'),
              subtitle: Text('Current: ${status.label}'),
              onTap: () {
                Navigator.of(ctx).pop();
                _changeStatus(context, ref);
              },
            ),
            ListTile(
              leading: Icon(Icons.delete_outline_rounded, color: cs.error),
              title: Text('Delete', style: TextStyle(color: cs.error)),
              subtitle: const Text('Delete lead with undo option'),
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
    final phonesAsync = ref.watch(leadPhonesProvider(lead.id));

    return Dismissible(
      key: ValueKey('lead_${lead.id}'),
      direction: DismissDirection.horizontal,
      confirmDismiss: (direction) async {
        if (direction == DismissDirection.startToEnd) {
          // Swipe right: Quick Call
          await _callLead(context, ref);
          return false; // Don't dismiss from list
        } else {
          // Swipe left: Delete with Undo SnackBar
          await _deleteWithUndo(context, ref);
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
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.call_rounded, color: cs.onPrimaryContainer),
            const SizedBox(width: AppSpacing.sm),
            Flexible(
              child: Text(
                'Call',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: cs.onPrimaryContainer,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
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
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Flexible(
              child: Text(
                'Delete',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: cs.onErrorContainer,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Icon(Icons.delete_outline_rounded, color: cs.onErrorContainer),
          ],
        ),
      ),
      child: AppCard(
        onTap: () => context.push('/leads/${lead.id}'),
        onLongPress: () => _showLeadBottomSheet(context, ref),
        padding: const EdgeInsets.all(AppSpacing.md),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final textScale = MediaQuery.textScalerOf(context).scale(1.0);
            final bool stackStatus =
                constraints.maxWidth < 280 || textScale > 1.25;

            final statusPill = Semantics(
              button: true,
              label: 'Status: ${status.label}. Tap to change',
              child: AppStatusPill(
                status: status,
                compact: true,
                onTap: () => _changeStatus(context, ref),
              ),
            );

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // Top Row: Avatar, Name & Business, Status Pill, Overflow Menu
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Avatar
                    CircleAvatar(
                      radius: 20,
                      backgroundColor: cs.primaryContainer,
                      child: Text(
                        lead.name.isNotEmpty ? lead.name[0].toUpperCase() : '?',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: cs.onPrimaryContainer,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),

                    // Name & Business Type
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
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (lead.businessType != null &&
                              lead.businessType!.trim().isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.xs + 2,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: cs.surfaceContainerHighest,
                                borderRadius: AppRadii.borderSm,
                              ),
                              child: Text(
                                lead.businessType!.trim(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: cs.onSurfaceVariant,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                          if (stackStatus) ...[
                            const SizedBox(height: AppSpacing.xs),
                            statusPill,
                          ],
                        ],
                      ),
                    ),
                    if (!stackStatus) ...[
                      const SizedBox(width: AppSpacing.xs),
                      statusPill,
                    ],
                    PopupMenuButton<String>(
                      icon: const Icon(Icons.more_vert_rounded, size: 20),
                      tooltip: 'More actions',
                      padding: EdgeInsets.zero,
                      constraints:
                          const BoxConstraints(minWidth: 40, minHeight: 40),
                      onSelected: (action) async {
                        if (action == 'call') {
                          await _callLead(context, ref);
                        } else if (action == 'status') {
                          await _changeStatus(context, ref);
                        } else if (action == 'delete') {
                          await _confirmAndDelete(context, ref);
                        }
                      },
                      itemBuilder: (ctx) => [
                        const PopupMenuItem(
                          value: 'call',
                          child: Row(
                            children: [
                              Icon(Icons.call_rounded, size: 20),
                              SizedBox(width: 8),
                              Text('Call'),
                            ],
                          ),
                        ),
                        const PopupMenuItem(
                          value: 'status',
                          child: Row(
                            children: [
                              Icon(Icons.swap_horiz_rounded, size: 20),
                              SizedBox(width: 8),
                              Text('Change status'),
                            ],
                          ),
                        ),
                        PopupMenuItem(
                          value: 'delete',
                          child: Row(
                            children: [
                              Icon(Icons.delete_outline_rounded,
                                  size: 20, color: cs.error),
                              const SizedBox(width: 8),
                              Text('Delete', style: TextStyle(color: cs.error)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),

            // Middle: Primary Phone and "+N" extra phones badge
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.sm),
              child: phonesAsync.when(
                data: (phones) {
                  if (phones.isEmpty) return const SizedBox.shrink();
                  final primary = phones.firstWhere((p) => p.isPrimary, orElse: () => phones.first);
                  final extraCount = phones.length - 1;

                  return Row(
                    children: [
                      Icon(Icons.phone_outlined, size: 14, color: cs.onSurfaceVariant),
                      const SizedBox(width: AppSpacing.xs),
                      Flexible(
                        child: Text(
                          primary.e164,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: cs.onSurfaceVariant,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      if (extraCount > 0) ...[
                        const SizedBox(width: AppSpacing.xs),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                          decoration: BoxDecoration(
                            color: cs.surfaceContainerHighest,
                            borderRadius: AppRadii.borderPill,
                          ),
                          child: Text(
                            '+$extraCount',
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ],
                  );
                },
                loading: () => const SizedBox.shrink(),
                error: (_, _) => const SizedBox.shrink(),
              ),
            ),

            // Bottom: One-line Note Preview (if present)
            if (lead.notes != null && lead.notes!.trim().isNotEmpty) ...[
              const SizedBox(height: AppSpacing.xs),
              Row(
                children: [
                  Icon(Icons.notes_rounded, size: 14, color: cs.outline),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: Text(
                      lead.notes!.trim(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: cs.outline,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        );
      },
    ),
  ),
);
  }
}
