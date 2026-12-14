import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../core/pigeon/call_log_api.g.dart';
import '../../core/pigeon/recording_files_api.g.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/widgets/app_bar_count_title.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_content_container.dart';
import '../../core/widgets/app_empty_state.dart';
import '../../core/widgets/app_error_state.dart';
import '../../core/widgets/app_loading_state.dart';
import '../../core/widgets/relative_time_label.dart';
import 'lead_recording_archive_service.dart';
import 'recording_match_engine.dart';
import 'recording_player_widget.dart';

// ─────────────────────────────────────────────────────────────────────────────
// RecentCallsScreen — lead-focused call history + unregistered intake
//
// Live-update strategy:
//   • _fetchNative() hits CallLogApiClient + MediaStore (expensive, runs on
//     first load and on AppLifecycle.resume).
//   • ref.watch(watchRecentCallEventsProvider) listens to Drift call_events.
//     When a drain writes new rows the stream fires _enrichFromCache(), which
//     re-runs the cheap lead-name lookup against the already-fetched native
//     list without touching the native API.
//   • Result: the list refreshes automatically whenever a call lands or the
//     app returns from background — no manual refresh button needed.
// ─────────────────────────────────────────────────────────────────────────────

enum _CallFilter { leads, unregistered }

class RecentCallsScreen extends ConsumerStatefulWidget {
  const RecentCallsScreen({super.key});

  @override
  ConsumerState<RecentCallsScreen> createState() => _RecentCallsScreenState();
}

class _RecentCallsScreenState extends ConsumerState<RecentCallsScreen> {
  static const _limit = 100;
  static const _sinceMs = 0;
  static const _engine = RecordingMatchEngine();

  // ── State ─────────────────────────────────────────────────────────────────

  /// Raw entries from the native call log — refreshed on load / resume.
  List<CallLogEntry> _nativeEntries = const [];

  /// Enriched list shown to the user.
  List<_EnrichedEntry>? _entries;
  bool _loading = false;
  String? _error;
  _CallFilter _filter = _CallFilter.leads;
  bool _askedAudio = false;

  /// Phone → lead mapping cached so DB-driven re-enrichment is instant.
  Map<String, ({String id, String name})> _phoneToLead = {};

  late final AppLifecycleListener _lifecycleListener;

  // ── Lifecycle ─────────────────────────────────────────────────────────────

  @override
  void initState() {
    super.initState();
    _lifecycleListener = AppLifecycleListener(
      onResume: _onResume,
    );
    _fetchNative();
  }

  @override
  void dispose() {
    _lifecycleListener.dispose();
    super.dispose();
  }

  void _onResume() {
    // Re-fetch the native call log whenever the app comes back to foreground.
    // The drain that fires on resume (via _AppLifecycleObserver in main.dart)
    // will also update call_events, which triggers _enrichFromCache via the
    // Drift stream watched in build().
    _fetchNative();
  }

  // ── Data fetching ─────────────────────────────────────────────────────────

  /// Full load: hits native call log + MediaStore + lead DB lookup.
  Future<void> _fetchNative() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      try {
        await ref.read(permissionStatusProvider.notifier).refresh(quiet: true);
      } catch (_) {}

      final hasCallLog =
          ref.read(permissionStatusProvider).asData?.value.hasCallLog;
      if (hasCallLog == false) {
        if (mounted) {
          setState(() {
            _nativeEntries = const [];
            _entries = const [];
            _loading = false;
          });
        }
        return;
      }

      final callApi = CallLogApiClient();
      final leadsRepo = ref.read(leadsRepositoryProvider);
      final raw = await callApi.getRecentCalls(_sinceMs, _limit);
      final entries = raw.whereType<CallLogEntry>().toList();
      _nativeEntries = entries;

      // Batch lead lookup.
      final phones =
          entries.map((e) => e.e164).where((p) => p.isNotEmpty).toSet();
      _phoneToLead = phones.isEmpty
          ? {}
          : await leadsRepo.mapPhonesToLeads(phones);

      // First paint — no recordings yet.
      final preliminary = [
        for (final e in entries)
          _EnrichedEntry(
            raw: e,
            leadId: _phoneToLead[e.e164]?.id,
            leadName: _phoneToLead[e.e164]?.name,
          ),
      ];
      if (mounted) {
        setState(() {
          _entries = preliminary;
          _loading = false;
        });
      }

      await _attachRecordings(entries);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = _friendlyError(e);
          _loading = false;
        });
      }
    }
  }

  /// Light re-enrichment: re-runs lead-name lookup against already-fetched
  /// native entries. Called when Drift emits (drain wrote new rows).
  Future<void> _enrichFromCache() async {
    if (_nativeEntries.isEmpty) return;

    final leadsRepo = ref.read(leadsRepositoryProvider);
    final phones = _nativeEntries
        .map((e) => e.e164)
        .where((p) => p.isNotEmpty)
        .toSet();
    if (phones.isNotEmpty) {
      _phoneToLead = await leadsRepo.mapPhonesToLeads(phones);
    }

    if (!mounted) return;
    setState(() {
      _entries = [
        for (final e in _nativeEntries)
          _EnrichedEntry(
            raw: e,
            leadId: _phoneToLead[e.e164]?.id,
            leadName: _phoneToLead[e.e164]?.name,
            // Keep existing recording if we already matched it.
            recording: _entries
                ?.firstWhere(
                  (en) => en.raw.timestampMs == e.timestampMs,
                  orElse: () => _EnrichedEntry(raw: e),
                )
                .recording,
          ),
      ];
    });
  }

  /// Second pass: attach recordings without blocking first paint.
  Future<void> _attachRecordings(List<CallLogEntry> entries) async {
    if (entries.isEmpty || !mounted) return;

    List<RecordingFile> recordingFiles = const [];
    try {
      final hasAudio =
          ref.read(permissionStatusProvider).asData?.value.hasAudioAccess;
      if (hasAudio == false && !_askedAudio) {
        _askedAudio = true;
        await ref.read(permissionStatusProvider.notifier).requestAudio();
      }
      final oldest =
          entries.map((e) => e.timestampMs).reduce((a, b) => a < b ? a : b);
      recordingFiles =
          await RecordingFilesApiClient().getRecordingsSince(oldest);
    } catch (_) {}

    if (!mounted) return;

    final callEvents = ref.read(callEventsRepositoryProvider);
    final archive = ref.read(leadRecordingArchiveServiceProvider);

    final lookupKeys = <({String leadId, int startedAtMs})>[
      for (final e in entries)
        if (_phoneToLead[e.e164] != null)
          (leadId: _phoneToLead[e.e164]!.id, startedAtMs: e.timestampMs),
    ];
    final eventsByKey = await callEvents.findByLeadAndStartedAts(lookupKeys);
    final recordingsByEvent = await callEvents.getRecordingsForCalls(
      eventsByKey.values.map((e) => e.id),
    );

    final enriched = <_EnrichedEntry>[];
    final toArchive =
        <({String leadId, CallLogEntry entry, RecordingFile file})>[];

    for (final entry in entries) {
      final lead = _phoneToLead[entry.e164];
      RecordingFile? recording;

      if (lead != null) {
        final event = eventsByKey['${lead.id}|${entry.timestampMs}'];
        if (event != null) {
          final attached = recordingsByEvent[event.id] ?? const [];
          final r = LeadRecordingArchiveService.preferLocked(attached);
          if (r != null) {
            recording = RecordingFile(
              uri: r.uri,
              displayName: r.displayName,
              durationMs: r.durationMs,
              sizeBytes: r.sizeBytes,
              lastModifiedMs: entry.timestampMs,
            );
          }
        }
      }

      final match = recording == null && recordingFiles.isNotEmpty
          ? _engine.findBestMatchForCallLog(
              recordingFiles,
              entry,
              minScore: lead != null ? 0.60 : 0.50,
            )
          : null;
      recording ??= match?.file;

      if (lead != null &&
          match != null &&
          (recording == null ||
              !LeadRecordingArchiveService.isLockedUri(recording.uri))) {
        toArchive.add((leadId: lead.id, entry: entry, file: match.file));
      }

      enriched.add(_EnrichedEntry(
        raw: entry,
        leadId: lead?.id,
        leadName: lead?.name,
        recording: recording,
      ));
    }

    if (mounted) setState(() => _entries = enriched);

    for (final item in toArchive) {
      try {
        await archive.archiveMatchedFile(
          leadId: item.leadId,
          e164: item.entry.e164,
          callType: item.entry.callType,
          startedAtMs: item.entry.timestampMs,
          durationSec: item.entry.durationSec,
          file: item.file,
        );
      } catch (_) {}
    }
  }

  // ── Helpers ───────────────────────────────────────────────────────────────

  String _friendlyError(Object e) {
    if (e is PlatformException && e.code == 'channel-error') {
      return 'Could not reach the call log. Fully restart the app and try again.';
    }
    if (e is PlatformException && e.message != null && e.message!.isNotEmpty) {
      return e.message!;
    }
    return e.toString();
  }

  bool get _needsCallLogPermission =>
      ref.watch(permissionStatusProvider).maybeWhen(
        data: (s) => !s.hasCallLog,
        orElse: () => false,
      );

  int get _todayCount {
    final entries = _entries;
    if (entries == null) return 0;
    final now = DateTime.now();
    final start =
        DateTime(now.year, now.month, now.day).millisecondsSinceEpoch;
    return entries.where((e) => e.raw.timestampMs >= start).length;
  }

  List<_EnrichedEntry> _filtered(List<_EnrichedEntry> entries) =>
      switch (_filter) {
        _CallFilter.leads => entries.where((e) => e.isKnown).toList(),
        _CallFilter.unregistered =>
          entries.where((e) => !e.isKnown).toList(),
      };

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    // Watch Drift stream — when call_events changes (drain), re-enrich.
    ref.listen(watchRecentCallEventsProvider, (_, next) {
      if (next.hasValue) _enrichFromCache();
    });

    final today = _todayCount;

    return Scaffold(
      appBar: AppBar(
        title: AppBarCountTitle(
          title: 'Recent Calls',
          countLabel: _entries != null ? '$today today' : null,
        ),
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
          AppSpacing.shellListBottomPadding,
        ),
      );
    }
    if (_error != null) {
      return AppErrorState(error: _error!, onRetry: _fetchNative);
    }
    if (_needsCallLogPermission) {
      return AppEmptyState(
        icon: Icons.lock_outline_rounded,
        title: 'Call log permission needed',
        message: 'Allow call log access to see recent calls here.',
        primaryActionLabel: 'Grant access',
        onPrimaryAction: () async {
          final granted = await ref
              .read(permissionStatusProvider.notifier)
              .requestCallLog();
          if (granted && mounted) _fetchNative();
        },
      );
    }
    if (_entries == null || _entries!.isEmpty) {
      return AppEmptyState(
        icon: Icons.phone_missed_rounded,
        title: 'No recent calls',
        message: 'Calls from your device log will appear here.',
        primaryActionLabel: 'Refresh',
        onPrimaryAction: _fetchNative,
      );
    }

    final all = _entries!;
    final leadsCount = all.where((e) => e.isKnown).length;
    final unregisteredCount = all.where((e) => !e.isKnown).length;
    final visible = _filtered(all);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding:
                const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
            child: Row(
              children: [
                _filterChip(
                  label: 'Leads · $leadsCount',
                  selected: _filter == _CallFilter.leads,
                  onSelected: () =>
                      setState(() => _filter = _CallFilter.leads),
                ),
                _filterChip(
                  label: 'Unregistered · $unregisteredCount',
                  selected: _filter == _CallFilter.unregistered,
                  onSelected: () =>
                      setState(() => _filter = _CallFilter.unregistered),
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: visible.isEmpty
              ? AppEmptyState(
                  icon: _filter == _CallFilter.leads
                      ? Icons.people_outline_rounded
                      : Icons.person_add_alt_1_rounded,
                  title: _filter == _CallFilter.leads
                      ? 'No lead calls yet'
                      : 'No unregistered calls',
                  message: _filter == _CallFilter.leads
                      ? 'Calls with registered leads show up here. Check Unregistered to add new ones.'
                      : 'Unknown callers appear here. Recordings play from phone storage until you add them as a lead — then Kiko keeps a private copy.',
                  primaryActionLabel: _filter == _CallFilter.leads
                      ? 'Show unregistered'
                      : 'Show leads',
                  onPrimaryAction: () => setState(() {
                    _filter = _filter == _CallFilter.leads
                        ? _CallFilter.unregistered
                        : _CallFilter.leads;
                  }),
                )
              : RefreshIndicator(
                  onRefresh: _fetchNative,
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
                    itemBuilder: (context, i) => _CallTile(
                      entry: visible[i],
                      onTap: () => _onTap(context, visible[i]),
                      onAddLead: () => context.push(
                        '/leads/add?phone=${Uri.encodeComponent(visible[i].raw.e164)}'
                        '${visible[i].commonName != null ? '&name=${Uri.encodeComponent(visible[i].commonName!)}' : ''}',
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
        visualDensity: VisualDensity.compact,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        selected: selected,
        label: Text(label),
        onSelected: (_) => onSelected(),
      ),
    );
  }

  void _onTap(BuildContext context, _EnrichedEntry entry) {
    if (entry.leadId != null) {
      context.push('/leads/${entry.leadId}');
      return;
    }
    final name = entry.commonName;
    final nameQuery = name != null ? '&name=${Uri.encodeComponent(name)}' : '';
    context.push(
      '/recent-calls/unregistered?phone=${Uri.encodeComponent(entry.raw.e164)}$nameQuery',
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _EnrichedEntry
// ─────────────────────────────────────────────────────────────────────────────

class _EnrichedEntry {
  const _EnrichedEntry({
    required this.raw,
    this.leadId,
    this.leadName,
    this.recording,
  });

  final CallLogEntry raw;
  final String? leadId;
  final String? leadName;
  final RecordingFile? recording;

  bool get isKnown => leadId != null;

  /// Contact / carrier cached name — used to identify unregistered callers.
  String? get commonName {
    final n = raw.name?.trim();
    if (n == null || n.isEmpty) return null;
    return n;
  }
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
    final recordingUri = entry.recording?.uri;

    // Registered → lead name; unregistered → common name, else number.
    final title = entry.isKnown
        ? (entry.leadName ?? entry.commonName ?? raw.e164)
        : (entry.commonName ?? raw.e164);

    final rel = formatRelativeContact(raw.timestampMs);
    final metaParts = <String>[
      if (entry.isKnown) ...[
        if (entry.leadName != null || entry.commonName != null) raw.e164,
      ] else ...[
        'Unregistered',
        if (entry.commonName != null) raw.e164,
      ],
      ?rel,
      if (raw.callType == 'MISSED' && raw.durationSec <= 0)
        'Missed'
      else if (raw.durationSec > 0)
        _formatDuration(raw.durationSec),
    ];

    return AppPinCard(
      onTap: onTap,
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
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
                        fontFeatures: entry.isKnown || entry.commonName != null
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
                        color: entry.isKnown
                            ? cs.onSurfaceVariant
                            : cs.primary,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              if (recordingUri != null) ...[
                RecordingPlayIconButton(
                  uri: recordingUri,
                  tooltip: LeadRecordingArchiveService.isLockedUri(recordingUri)
                      ? 'Play (saved in Kiko)'
                      : 'Play (on device)',
                ),
                const SizedBox(width: AppSpacing.xs),
              ],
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
                      Text(
                        'Add',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                )
              else
                Icon(Icons.chevron_right_rounded, color: cs.onSurfaceVariant),
            ],
          ),
          if (recordingUri != null) InCardRecordingProgress(uri: recordingUri),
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
