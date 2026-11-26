import 'dart:async';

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
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onKeywordChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      final current = ref.read(searchFilterProvider);
      ref.read(searchFilterProvider.notifier).state =
          current.copyWith(keyword: value);
    });
  }

  void _clearFilters() {
    _controller.clear();
    ref.read(searchFilterProvider.notifier).state = LeadFilter.empty;
  }

  Future<void> _openFilterSheet() async {
    final current = ref.read(searchFilterProvider);
    final result = await LeadFilterSheet.show(context, current);
    if (result != null) {
      ref.read(searchFilterProvider.notifier).state =
          result.copyWith(keyword: _controller.text);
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
            _FilterChipRow(
              filter: filter,
              onUpdate: (f) {
                ref.read(searchFilterProvider.notifier).state =
                    f.copyWith(keyword: _controller.text);
              },
            ),
            Expanded(
              child: resultsAsync.when(
                loading: () => _SearchSkeletonList(),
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
                          ? 'Try adjusting your search or filters.'
                          : 'No leads exist yet.',
                      primaryActionLabel: hasFilters ? 'Clear filters' : null,
                      onPrimaryAction: hasFilters ? _clearFilters : null,
                    );
                  }
                  return ListView.separated(
                    padding: const EdgeInsets.fromLTRB(
                        AppSpacing.lg, AppSpacing.xs, AppSpacing.lg, 24),
                    itemCount: leads.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: AppSpacing.pinCardGap),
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

  bool _hasStructuralFilters(LeadFilter f) =>
      f.statuses.isNotEmpty ||
      f.sources.isNotEmpty ||
      f.createdRange.isNotEmpty ||
      f.lastContactRange.isNotEmpty ||
      f.hasReminder != null ||
      f.callDirection != null ||
      f.includeArchived;
}

// ─────────────────────────────────────────────────────────────────────────────
// _SearchSkeletonList — 3 animated skeleton pin cards while searching
// ─────────────────────────────────────────────────────────────────────────────

class _SearchSkeletonList extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg, AppSpacing.xs, AppSpacing.lg, 24),
      itemCount: 3,
      separatorBuilder: (_, _) =>
          const SizedBox(height: AppSpacing.pinCardGap),
      itemBuilder: (_, _) => const _SearchSkeletonTile(),
    );
  }
}

class _SearchSkeletonTile extends StatefulWidget {
  const _SearchSkeletonTile();

  @override
  State<_SearchSkeletonTile> createState() => _SearchSkeletonTileState();
}

class _SearchSkeletonTileState extends State<_SearchSkeletonTile>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _anim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);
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
          padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md, vertical: AppSpacing.sm),
          child: Row(
            children: [
              Container(
                  width: 40,
                  height: 40,
                  decoration:
                      BoxDecoration(color: shimmer, shape: BoxShape.circle)),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                        height: 13,
                        width: double.infinity,
                        decoration: BoxDecoration(
                            color: shimmer,
                            borderRadius: AppRadii.borderSm)),
                    const SizedBox(height: AppSpacing.xs),
                    Container(
                        height: 11,
                        width: 100,
                        decoration: BoxDecoration(
                            color: shimmer,
                            borderRadius: AppRadii.borderSm)),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Container(
                  height: 24,
                  width: 68,
                  decoration: BoxDecoration(
                      color: shimmer, borderRadius: AppRadii.borderPill)),
            ],
          ),
        );
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _SearchResultTile — AppPinCard, initials avatar, status pill
// ─────────────────────────────────────────────────────────────────────────────

class _SearchResultTile extends StatelessWidget {
  const _SearchResultTile({required this.lead});

  final Lead lead;

  @override
  Widget build(BuildContext context) {
    final status = LeadStatus.fromDb(lead.status);
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final colors = AppStatusColors.forStatus(status, isDark: isDark);

    return AppPinCard(
      onTap: () => context.push('/leads/${lead.id}'),
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md, vertical: AppSpacing.sm),
      child: Row(
        children: [
          // Initials avatar tinted with status color
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: colors.background,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Text(
              lead.name.isNotEmpty ? lead.name[0].toUpperCase() : '?',
              style: TextStyle(
                color: colors.foreground,
                fontWeight: FontWeight.w700,
                fontSize: 15,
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
                  style: theme.textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w700),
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
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          AppStatusPill(status: status, compact: true),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _FilterChipRow
// ─────────────────────────────────────────────────────────────────────────────

class _FilterChipRow extends StatelessWidget {
  const _FilterChipRow({required this.filter, required this.onUpdate});

  final LeadFilter filter;
  final ValueChanged<LeadFilter> onUpdate;

  @override
  Widget build(BuildContext context) {
    final chips = <Widget>[];

    for (final s in filter.statuses) {
      chips.add(_chip(
        label: s.label,
        onDeleted: () => onUpdate(
            filter.copyWith(statuses: {...filter.statuses}..remove(s))),
      ));
    }
    for (final s in filter.sources) {
      chips.add(_chip(
        label: 'Source: ${s.label}',
        onDeleted: () => onUpdate(
            filter.copyWith(sources: {...filter.sources}..remove(s))),
      ));
    }
    if (filter.hasReminder == true) {
      chips.add(_chip(
        label: 'Has reminder',
        onDeleted: () => onUpdate(filter.copyWith(clearHasReminder: true)),
      ));
    } else if (filter.hasReminder == false) {
      chips.add(_chip(
        label: 'No reminder',
        onDeleted: () => onUpdate(filter.copyWith(clearHasReminder: true)),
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
        onDeleted: () => onUpdate(filter.copyWith(includeArchived: false)),
      ));
    }
    if (filter.createdRange.isNotEmpty) {
      chips.add(_chip(
        label: 'Created: range',
        onDeleted: () =>
            onUpdate(filter.copyWith(createdRange: const DateRangeMs())),
      ));
    }
    if (filter.lastContactRange.isNotEmpty) {
      chips.add(_chip(
        label: 'Contact: range',
        onDeleted: () => onUpdate(
            filter.copyWith(lastContactRange: const DateRangeMs())),
      ));
    }

    if (chips.isEmpty) return const SizedBox.shrink();

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg, vertical: AppSpacing.xs),
      child: Row(children: chips),
    );
  }

  Widget _chip({required String label, required VoidCallback onDeleted}) {
    return Padding(
      padding: const EdgeInsets.only(right: AppSpacing.xs),
      child: InputChip(
        label: Text(label),
        onDeleted: onDeleted,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.compact,
      ),
    );
  }
}
