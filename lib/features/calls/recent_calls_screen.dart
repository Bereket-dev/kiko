import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../core/pigeon/call_log_api.g.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_content_container.dart';
import '../../core/widgets/app_empty_state.dart';
import '../../core/widgets/app_error_state.dart';
import '../../core/widgets/app_loading_state.dart';
import '../../core/widgets/relative_time_label.dart';

// ─────────────────────────────────────────────────────────────────────────────
// RecentCallsScreen — Stitch recent-calls layout (Option B tokens)
// ─────────────────────────────────────────────────────────────────────────────

enum _CallFilter { all, answered, missed, unsaved }

class RecentCallsScreen extends ConsumerStatefulWidget {
  const RecentCallsScreen({super.key});

  @override
  ConsumerState<RecentCallsScreen> createState() => _RecentCallsScreenState();
}

class _RecentCallsScreenState extends ConsumerState<RecentCallsScreen> {
  static const _limit = 100;
  static const _sinceMs = 0;

  List<_EnrichedEntry>? _entries;
  bool _loading = false;
  String? _error;
  _CallFilter _filter = _CallFilter.all;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final callApi = CallLogApiClient();
      final leadsRepo = ref.read(leadsRepositoryProvider);
      final raw = await callApi.getRecentCalls(_sinceMs, _limit);
      final enriched = <_EnrichedEntry>[];
      for (final entry in raw.whereType<CallLogEntry>()) {
        final dupes =
            await leadsRepo.findDuplicatesByPhones([entry.e164]);
        enriched.add(_EnrichedEntry(
          raw: entry,
          leadId: dupes.isNotEmpty ? dupes.first.id : null,
          leadName: dupes.isNotEmpty ? dupes.first.name : null,
        ));
      }
      if (mounted) {
        setState(() {
          _entries = enriched;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  int get _todayCount {
    final entries = _entries;
    if (entries == null) return 0;
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day).millisecondsSinceEpoch;
    return entries.where((e) => e.raw.timestampMs >= start).length;
  }

  List<_EnrichedEntry> _filtered(List<_EnrichedEntry> entries) {
    return switch (_filter) {
      _CallFilter.all => entries,
      _CallFilter.answered =>
        entries.where((e) => e.raw.callType != 'MISSED').toList(),
      _CallFilter.missed =>
        entries.where((e) => e.raw.callType == 'MISSED').toList(),
      _CallFilter.unsaved => entries.where((e) => !e.isKnown).toList(),
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final today = _todayCount;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Text(
              'Recent Calls',
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
                color: cs.onSurface,
              ),
            ),
            if (_entries != null) ...[
              const SizedBox(width: AppSpacing.sm),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.xs,
                ),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerLowest,
                  borderRadius: AppRadii.borderPill,
                  border: Border.all(
                    color: cs.outlineVariant.withValues(alpha: 0.6),
                  ),
                ),
                child: Text(
                  '$today today',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: cs.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ],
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
            onPressed: _load,
          ),
          const SizedBox(width: AppSpacing.sm),
        ],
      ),
      body: AppContentContainer(child: _buildBody(context)),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_loading && _entries == null) {
      return const AppPinSkeleton(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.md,
          AppSpacing.lg,
          112,
        ),
      );
    }
    if (_error != null) {
      return AppErrorState(error: _error!, onRetry: _load);
    }
    if (_entries == null || _entries!.isEmpty) {
      return AppEmptyState(
        icon: Icons.phone_missed_rounded,
        title: 'No recent calls',
        message: 'Calls from your device log will appear here.',
        primaryActionLabel: 'Refresh',
        onPrimaryAction: _load,
      );
    }

    final all = _entries!;
    final answered =
        all.where((e) => e.raw.callType != 'MISSED').length;
    final missed = all.where((e) => e.raw.callType == 'MISSED').length;
    final unsaved = all.where((e) => !e.isKnown).length;
    final visible = _filtered(all);

    return Column(
      children: [
        SizedBox(
          height: 48,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
            children: [
              _filterChip(
                label: 'All · ${all.length}',
                selected: _filter == _CallFilter.all,
                onSelected: () => setState(() => _filter = _CallFilter.all),
              ),
              _filterChip(
                label: 'Answered · $answered',
                selected: _filter == _CallFilter.answered,
                onSelected: () =>
                    setState(() => _filter = _CallFilter.answered),
              ),
              _filterChip(
                label: 'Missed · $missed',
                selected: _filter == _CallFilter.missed,
                onSelected: () =>
                    setState(() => _filter = _CallFilter.missed),
              ),
              _filterChip(
                label: 'Unsaved · $unsaved',
                selected: _filter == _CallFilter.unsaved,
                onSelected: () =>
                    setState(() => _filter = _CallFilter.unsaved),
              ),
            ],
          ),
        ),
        Expanded(
          child: visible.isEmpty
              ? AppEmptyState(
                  icon: Icons.filter_list_off_rounded,
                  title: 'No matching calls',
                  message: 'Try a different filter.',
                  primaryActionLabel: 'Clear filter',
                  onPrimaryAction: () =>
                      setState(() => _filter = _CallFilter.all),
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      AppSpacing.xs,
                      AppSpacing.lg,
                      112,
                    ),
                    itemCount: visible.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: AppSpacing.pinCardGap),
                    itemBuilder: (context, i) => _CallTile(
                      entry: visible[i],
                      onTap: () => _onTap(context, visible[i]),
                      onAddLead: () => context.push(
                        '/leads/add?phone=${Uri.encodeComponent(visible[i].raw.e164)}',
                      ),
                    ),
                  ),
                ),
        ),
      ],
    );
  }

  Widget _filterChip({
    required String label,
    required bool selected,
    required VoidCallback onSelected,
  }) {
    return Padding(
      padding: const EdgeInsets.only(right: AppSpacing.sm),
      child: FilterChip(
        selected: selected,
        label: Text(label),
        onSelected: (_) => onSelected(),
      ),
    );
  }

  void _onTap(BuildContext context, _EnrichedEntry entry) {
    if (entry.leadId != null) {
      context.push('/leads/${entry.leadId}');
    } else {
      context.push(
        '/leads/add?phone=${Uri.encodeComponent(entry.raw.e164)}',
      );
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _EnrichedEntry
// ─────────────────────────────────────────────────────────────────────────────

class _EnrichedEntry {
  const _EnrichedEntry({required this.raw, this.leadId, this.leadName});

  final CallLogEntry raw;
  final String? leadId;
  final String? leadName;

  bool get isKnown => leadId != null;
}

// ─────────────────────────────────────────────────────────────────────────────
// _CallTile
// ─────────────────────────────────────────────────────────────────────────────

class _CallTile extends StatelessWidget {
  const _CallTile({
    required this.entry,
    required this.onTap,
    required this.onAddLead,
  });

  final _EnrichedEntry entry;
  final VoidCallback onTap;
  final VoidCallback onAddLead;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final raw = entry.raw;
    final dirBg = _dirBg(raw.callType, cs);
    final dirFg = _dirFg(raw.callType, cs);
    final dirIcon = _dirIcon(raw.callType);

    final title = entry.leadName ?? entry.raw.name ?? raw.e164;
    final rel = formatRelativeContact(raw.timestampMs);
    final metaParts = <String>[
      if (entry.leadName != null || entry.raw.name != null) raw.e164,
      if (!entry.isKnown && entry.raw.name == null) 'Unknown',
      ?rel,
      if (raw.callType == 'MISSED' && raw.durationSec <= 0)
        'Missed'
      else if (raw.durationSec > 0)
        _formatDuration(raw.durationSec),
    ];

    return AppPinCard(
      onTap: onTap,
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: dirBg,
              borderRadius: AppRadii.borderMd,
            ),
            child: Icon(dirIcon, color: dirFg, size: 20),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: cs.onSurface,
                    fontFeatures: entry.isKnown
                        ? null
                        : const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  metaParts.join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          if (!entry.isKnown)
            FilledButton.tonal(
              onPressed: onAddLead,
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 40),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg,
                  vertical: 0,
                ),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                shape: const StadiumBorder(),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.person_add_rounded, size: 18),
                  SizedBox(width: AppSpacing.xs),
                  Text('Add', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                ],
              ),
            )
          else
            Icon(Icons.chevron_right_rounded, color: cs.onSurfaceVariant),
        ],
      ),
    );
  }

  IconData _dirIcon(String callType) => switch (callType) {
        'INCOMING' => Icons.call_received_rounded,
        'OUTGOING' => Icons.call_made_rounded,
        'MISSED' => Icons.call_missed_rounded,
        _ => Icons.call_rounded,
      };

  Color _dirBg(String callType, ColorScheme cs) => switch (callType) {
        'INCOMING' => cs.primaryContainer,
        'OUTGOING' => cs.secondaryContainer,
        'MISSED' => cs.errorContainer,
        _ => cs.surfaceContainerHigh,
      };

  Color _dirFg(String callType, ColorScheme cs) => switch (callType) {
        'INCOMING' => cs.onPrimaryContainer,
        'OUTGOING' => cs.onSecondaryContainer,
        'MISSED' => cs.onErrorContainer,
        _ => cs.onSurfaceVariant,
      };

  String _formatDuration(int sec) {
    if (sec < 60) return '${sec}s';
    final m = sec ~/ 60;
    final s = sec % 60;
    if (s == 0) return '${m}m';
    final ss = s.toString().padLeft(2, '0');
    return '${m}m ${ss}s';
  }
}
