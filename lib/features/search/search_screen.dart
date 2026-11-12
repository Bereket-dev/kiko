import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../core/db/database.dart';
import '../../core/models/lead_status.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_content_container.dart';
import '../../core/widgets/app_empty_state.dart';
import '../../core/widgets/app_error_state.dart';
import '../../core/widgets/app_status_pill.dart';
import 'lead_filter.dart';
import 'lead_filter_sheet.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Providers
// ─────────────────────────────────────────────────────────────────────────────

/// Async result of queryLeads with the current filter.
final searchResultsProvider = FutureProvider<List<Lead>>((ref) async {
  final filter = ref.watch(searchFilterProvider);
  return ref.watch(leadsRepositoryProvider).queryLeads(filter);
});

// ─────────────────────────────────────────────────────────────────────────────
// SearchScreen
// ─────────────────────────────────────────────────────────────────────────────

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onKeywordChanged(String value) {
    final current = ref.read(searchFilterProvider);
    ref.read(searchFilterProvider.notifier).state =
        current.copyWith(keyword: value);
  }

  void _clearFilters() {
    _controller.clear();
    ref.read(searchFilterProvider.notifier).state = LeadFilter.empty;
  }

  Future<void> _openFilterSheet() async {
    final current = ref.read(searchFilterProvider);
    final result = await LeadFilterSheet.show(context, current);
    if (result != null) {
      final withKeyword =
          result.copyWith(keyword: _controller.text);
      ref.read(searchFilterProvider.notifier).state = withKeyword;
    }
  }

  @override
  Widget build(BuildContext context) {
    final filter = ref.watch(searchFilterProvider);
    final resultsAsync = ref.watch(searchResultsProvider);
    final hasFilters = filter.hasActiveFilters;

    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: _controller,
          autofocus: true,
          textInputAction: TextInputAction.search,
          decoration: const InputDecoration(
            hintText: 'Search leads…',
            border: InputBorder.none,
          ),
          onChanged: _onKeywordChanged,
        ),
        actions: [
          if (hasFilters)
            IconButton(
              icon: const Icon(Icons.clear_rounded),
              tooltip: 'Clear all filters',
              onPressed: _clearFilters,
            ),
          IconButton(
            icon: const Icon(Icons.download_rounded),
            tooltip: 'Export results',
            onPressed: () => context.push('/export', extra: filter),
          ),
          IconButton(
            icon: Badge(
              isLabelVisible: _hasStructuralFilters(filter),
              child: const Icon(Icons.tune_rounded),
            ),
            tooltip: 'Filters',
            onPressed: _openFilterSheet,
          ),
        ],
      ),
      body: AppContentContainer(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Active filter chips ──────────────────────────────────────────
            _FilterChipRow(
              filter: filter,
              onUpdate: (f) {
                ref.read(searchFilterProvider.notifier).state =
                    f.copyWith(keyword: _controller.text);
              },
            ),
            // ── Results ──────────────────────────────────────────────────────
            Expanded(
              child: resultsAsync.when(
                loading: () =>
                    const Center(child: CircularProgressIndicator()),
                error: (e, _) => AppErrorState(
                  error: e,
                  onRetry: () => ref.invalidate(searchResultsProvider),
                ),
                data: (leads) {
                  if (leads.isEmpty) {
                    return AppEmptyState(
                      icon: Icons.search_off_rounded,
                      title: 'No leads found',
                      message: hasFilters
                          ? 'Try adjusting your search keyword or active filters.'
                          : 'No leads exist yet.',
                      primaryActionLabel: hasFilters ? 'Clear filters' : null,
                      onPrimaryAction: hasFilters ? _clearFilters : null,
                    );
                  }

                  return ListView.separated(
                    padding: AppSpacing.screenPadding,
                    itemCount: leads.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: AppSpacing.sm),
                    itemBuilder: (context, i) =>
                        _SearchResultTile(lead: leads[i]),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  bool _hasStructuralFilters(LeadFilter f) {
    return f.statuses.isNotEmpty ||
        f.sources.isNotEmpty ||
        f.createdRange.isNotEmpty ||
        f.lastContactRange.isNotEmpty ||
        f.hasReminder != null ||
        f.callDirection != null ||
        f.includeArchived;
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _SearchResultTile
// ─────────────────────────────────────────────────────────────────────────────

class _SearchResultTile extends StatelessWidget {
  const _SearchResultTile({required this.lead});

  final Lead lead;

  @override
  Widget build(BuildContext context) {
    final status = LeadStatus.fromDb(lead.status);
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return AppCard(
      onTap: () => context.push('/leads/${lead.id}'),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: status.backgroundColor,
            child: Text(
              lead.name.isNotEmpty ? lead.name[0].toUpperCase() : '?',
              style: TextStyle(
                color: status.color,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  lead.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (lead.businessType != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    lead.businessType!,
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
          AppStatusPill(status: status),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _FilterChipRow — horizontal scrollable row of active filter chips
// ─────────────────────────────────────────────────────────────────────────────

class _FilterChipRow extends StatelessWidget {
  const _FilterChipRow({
    required this.filter,
    required this.onUpdate,
  });

  final LeadFilter filter;
  final ValueChanged<LeadFilter> onUpdate;

  @override
  Widget build(BuildContext context) {
    final chips = <Widget>[];

    for (final s in filter.statuses) {
      chips.add(_chip(
        label: s.label,
        onDeleted: () => onUpdate(filter.copyWith(
          statuses: {...filter.statuses}..remove(s),
        )),
      ));
    }

    for (final s in filter.sources) {
      chips.add(_chip(
        label: 'Source: ${s.label}',
        onDeleted: () => onUpdate(filter.copyWith(
          sources: {...filter.sources}..remove(s),
        )),
      ));
    }

    if (filter.hasReminder == true) {
      chips.add(_chip(
        label: 'Has reminder',
        onDeleted: () =>
            onUpdate(filter.copyWith(clearHasReminder: true)),
      ));
    } else if (filter.hasReminder == false) {
      chips.add(_chip(
        label: 'No reminder',
        onDeleted: () =>
            onUpdate(filter.copyWith(clearHasReminder: true)),
      ));
    }

    if (filter.callDirection != null) {
      chips.add(_chip(
        label: filter.callDirection!.label,
        onDeleted: () =>
            onUpdate(filter.copyWith(clearCallDirection: true)),
      ));
    }

    if (filter.includeArchived) {
      chips.add(_chip(
        label: 'Archived',
        onDeleted: () =>
            onUpdate(filter.copyWith(includeArchived: false)),
      ));
    }

    if (filter.createdRange.isNotEmpty) {
      chips.add(_chip(
        label: 'Created: range',
        onDeleted: () => onUpdate(filter.copyWith(
          createdRange: const DateRangeMs(),
        )),
      ));
    }

    if (filter.lastContactRange.isNotEmpty) {
      chips.add(_chip(
        label: 'Contact: range',
        onDeleted: () => onUpdate(filter.copyWith(
          lastContactRange: const DateRangeMs(),
        )),
      ));
    }

    if (chips.isEmpty) return const SizedBox.shrink();

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(children: chips),
    );
  }

  Widget _chip({
    required String label,
    required VoidCallback onDeleted,
  }) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: InputChip(
        label: Text(label),
        onDeleted: onDeleted,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.compact,
      ),
    );
  }
}


