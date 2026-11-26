import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../core/pigeon/call_log_api.g.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/date_display.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_content_container.dart';
import '../../core/widgets/app_empty_state.dart';
import '../../core/widgets/app_error_state.dart';

// ─────────────────────────────────────────────────────────────────────────────
// RecentCallsScreen
// ─────────────────────────────────────────────────────────────────────────────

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
      if (mounted) setState(() { _entries = enriched; _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Recent Calls'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh',
            onPressed: _load,
          ),
        ],
      ),
      body: AppContentContainer(child: _buildBody(context)),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_loading && _entries == null) return const _CallsSkeletonList();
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

    final settings = ref.watch(appSettingsProvider);

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg, AppSpacing.md, AppSpacing.lg, 24),
        itemCount: _entries!.length,
        separatorBuilder: (_, _) =>
            const SizedBox(height: AppSpacing.pinCardGap),
        itemBuilder: (context, i) => _CallTile(
          entry: _entries![i],
          calendarMode: settings.calendarDisplayMode,
          onTap: () => _onTap(context, _entries![i]),
          onAddLead: () => context
              .push('/leads/add?phone=${Uri.encodeComponent(_entries![i].raw.e164)}'),
        ),
      ),
    );
  }

  void _onTap(BuildContext context, _EnrichedEntry entry) {
    if (entry.leadId != null) {
      context.push('/leads/${entry.leadId}');
    } else {
      context.push(
          '/leads/add?phone=${Uri.encodeComponent(entry.raw.e164)}');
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
// _CallsSkeletonList
// ─────────────────────────────────────────────────────────────────────────────

class _CallsSkeletonList extends StatelessWidget {
  const _CallsSkeletonList();

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg, AppSpacing.md, AppSpacing.lg, 24),
      itemCount: 5,
      separatorBuilder: (_, _) =>
          const SizedBox(height: AppSpacing.pinCardGap),
      itemBuilder: (_, _) => const _CallSkeletonTile(),
    );
  }
}

class _CallSkeletonTile extends StatefulWidget {
  const _CallSkeletonTile();

  @override
  State<_CallSkeletonTile> createState() => _CallSkeletonTileState();
}

class _CallSkeletonTileState extends State<_CallSkeletonTile>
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
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Row(
            children: [
              Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                      color: shimmer, shape: BoxShape.circle)),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                        height: 13,
                        width: 160,
                        decoration: BoxDecoration(
                            color: shimmer,
                            borderRadius: AppRadii.borderSm)),
                    const SizedBox(height: AppSpacing.xs),
                    Container(
                        height: 11,
                        width: 110,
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
// _CallTile
// ─────────────────────────────────────────────────────────────────────────────

class _CallTile extends StatelessWidget {
  const _CallTile({
    required this.entry,
    required this.calendarMode,
    required this.onTap,
    required this.onAddLead,
  });

  final _EnrichedEntry entry;
  final String calendarMode;
  final VoidCallback onTap;
  final VoidCallback onAddLead;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final raw = entry.raw;
    final dirColor = _dirColor(raw.callType, cs);
    final dirIcon = _dirIcon(raw.callType);

    return AppPinCard(
      onTap: onTap,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        children: [
          // Direction icon circle
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: dirColor.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(dirIcon, color: dirColor, size: 22),
          ),
          const SizedBox(width: AppSpacing.md),

          // Name + meta
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.leadName ?? entry.raw.name ?? raw.e164,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    // Known lead gets a slightly stronger color
                    color: entry.isKnown ? cs.onSurface : cs.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  [
                    if (entry.leadName != null || entry.raw.name != null)
                      raw.e164,
                    DateDisplay.formatMs(raw.timestampMs,
                        mode: calendarMode),
                    if (raw.durationSec > 0) _formatDuration(raw.durationSec),
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: cs.onSurfaceVariant),
                ),
              ],
            ),
          ),

          const SizedBox(width: AppSpacing.sm),

          // Known → chevron. Unknown → prominent "Add" button
          if (!entry.isKnown)
            FilledButton.tonal(
              onPressed: onAddLead,
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 36),
                padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md, vertical: 0),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text('Add', style: TextStyle(fontSize: 13)),
            )
          else
            Icon(Icons.chevron_right_rounded, color: cs.outlineVariant),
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

  Color _dirColor(String callType, ColorScheme cs) => switch (callType) {
        'INCOMING' => cs.primary,
        'OUTGOING' => cs.tertiary,
        'MISSED' => cs.error,
        _ => cs.outline,
      };

  String _formatDuration(int sec) {
    if (sec < 60) return '${sec}s';
    final m = sec ~/ 60;
    final s = sec % 60;
    return s > 0 ? '${m}m ${s}s' : '${m}m';
  }
}
