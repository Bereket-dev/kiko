import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../core/pigeon/call_log_api.g.dart';
import '../../core/pigeon/recording_files_api.g.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_content_container.dart';
import '../../core/widgets/app_empty_state.dart';
import '../../core/widgets/app_error_state.dart';
import '../../core/widgets/app_loading_state.dart';
import '../../core/widgets/relative_time_label.dart';
import 'pending_recording_attaches.dart';
import 'recording_match_engine.dart';
import 'recording_picker_sheet.dart';
import 'recording_player_widget.dart';

// ─────────────────────────────────────────────────────────────────────────────
// UnregisteredCallScreen — detail for callers not yet saved as leads
// ─────────────────────────────────────────────────────────────────────────────

class UnregisteredCallScreen extends ConsumerStatefulWidget {
  const UnregisteredCallScreen({
    super.key,
    required this.phone,
    this.commonName,
  });

  final String phone;
  final String? commonName;

  @override
  ConsumerState<UnregisteredCallScreen> createState() =>
      _UnregisteredCallScreenState();
}

class _UnregisteredCallScreenState
    extends ConsumerState<UnregisteredCallScreen> {
  static const _limit = 100;
  static const _engine = RecordingMatchEngine();

  List<_HistoryRow>? _rows;
  List<CallLogEntry> _calls = const [];
  List<RecordingFile> _files = const [];
  Map<int, RecordingFile> _byTs = const {};
  final Set<int> _manualTs = {};
  bool _loading = true;
  bool _attaching = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final raw = await CallLogApiClient().getRecentCalls(0, _limit);
      final forPhone = raw
          .whereType<CallLogEntry>()
          .where((e) => e.e164 == widget.phone)
          .toList();

      List<RecordingFile> files = const [];
      try {
        final oldest = forPhone.isEmpty
            ? DateTime.now()
                .subtract(const Duration(days: 30))
                .millisecondsSinceEpoch
            : forPhone
                .map((e) => e.timestampMs)
                .reduce((a, b) => a < b ? a : b);
        files = await RecordingFilesApiClient().getRecordingsSince(oldest);
      } catch (_) {}

      final matched = files.isEmpty
          ? <int, RecordingFile>{}
          : _engine.matchRemainingCalls(
              entries: forPhone,
              files: files,
              usedUris: const {},
              minScore: 0.50,
            );

      if (mounted) {
        setState(() {
          _calls = forPhone;
          _files = files;
          _byTs = matched;
          _rows = forPhone
              .map(
                (e) => _HistoryRow(
                  entry: e,
                  recording: matched[e.timestampMs],
                ),
              )
              .toList();
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e is PlatformException && e.message != null
              ? e.message!
              : e.toString();
          _loading = false;
        });
      }
    }
  }

  Future<void> _attachFor(CallLogEntry entry) async {
    if (_attaching) return;
    setState(() => _attaching = true);
    try {
      final since = _calls.isEmpty
          ? DateTime.now()
              .subtract(const Duration(days: 30))
              .millisecondsSinceEpoch
          : _calls
              .map((e) => e.timestampMs)
              .reduce((a, b) => a < b ? a : b);
      final files = _files.isNotEmpty
          ? _files
          : await RecordingFilesApiClient().getRecordingsSince(since);
      if (!mounted) return;

      final selected = await pickRecordingForCall(
        context,
        sinceMs: since,
        excludeUris: _byTs.values.map((f) => f.uri).toSet(),
      );
      if (selected == null || !mounted) return;

      final archive = ref.read(leadRecordingArchiveServiceProvider);
      final next = await archive.attachAndRematch(
        phoneCalls: _calls,
        targetStartedAtMs: entry.timestampMs,
        selected: selected,
        allFiles: files,
        alreadyMatched: _byTs,
      );
      if (!mounted) return;
      _manualTs.add(entry.timestampMs);
      setState(() {
        _files = files;
        _byTs = next;
        _rows = _calls
            .map(
              (e) => _HistoryRow(
                entry: e,
                recording: next[e.timestampMs],
              ),
            )
            .toList();
      });
      _publishPendingAttaches(next);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not attach recording: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _attaching = false);
    }
  }

  void _publishPendingAttaches(Map<int, RecordingFile> byTs) {
    final attaches = <PendingRecordingAttach>[];
    for (final e in _calls) {
      final file = byTs[e.timestampMs];
      if (file == null) continue;
      attaches.add(
        PendingRecordingAttach(
          startedAtMs: e.timestampMs,
          callType: e.callType,
          durationSec: e.durationSec,
          file: file,
          isManuallyAttached: _manualTs.contains(e.timestampMs),
        ),
      );
    }
    ref.read(pendingRecordingAttachesProvider.notifier).setForPhone(
          widget.phone,
          attaches,
        );
  }

  void _addAsLead() {
    _publishPendingAttaches(_byTs);
    final name = widget.commonName;
    final nameQuery =
        name != null && name.isNotEmpty
            ? '&name=${Uri.encodeComponent(name)}'
            : '';
    context.push(
      '/leads/add?phone=${Uri.encodeComponent(widget.phone)}$nameQuery',
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final titleName = (widget.commonName != null &&
            widget.commonName!.trim().isNotEmpty)
        ? widget.commonName!.trim()
        : widget.phone;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Unregistered'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addAsLead,
        icon: const Icon(Icons.person_add_rounded),
        label: const Text('Add as lead'),
      ),
      body: AppContentContainer(
        child: _loading
            ? const AppPinSkeleton(
                padding: EdgeInsets.all(AppSpacing.lg),
              )
            : _error != null
                ? AppErrorState(error: _error!, onRetry: _load)
                : ListView(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      AppSpacing.md,
                      AppSpacing.lg,
                      AppSpacing.shellListBottomPadding,
                    ),
                    children: [
                      AppSectionCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: AppSpacing.md,
                                    vertical: AppSpacing.xs,
                                  ),
                                  decoration: BoxDecoration(
                                    color: cs.primaryContainer,
                                    borderRadius: AppRadii.borderPill,
                                  ),
                                  child: Text(
                                    'Unregistered',
                                    style:
                                        theme.textTheme.labelMedium?.copyWith(
                                      color: cs.onPrimaryContainer,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.md),
                            Text(
                              titleName,
                              style: theme.textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            if (widget.commonName != null &&
                                widget.commonName!.trim().isNotEmpty) ...[
                              const SizedBox(height: AppSpacing.xs),
                              Text(
                                widget.phone,
                                style: theme.textTheme.bodyLarge?.copyWith(
                                  color: cs.onSurfaceVariant,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ],
                            const SizedBox(height: AppSpacing.sm),
                            Text(
                              'Not saved as a lead yet. Add them to keep notes, '
                              'reminders, and call recordings in Kiko.',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            Text(
                              'Recordings below play from phone storage. '
                              'When you add this lead, matched files are copied '
                              'into Kiko’s private folder (the originals stay). '
                              'If a call has no match, tap Attach to pick a file.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      Text(
                        'Call history',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      if (_rows == null || _rows!.isEmpty)
                        const AppEmptyState(
                          icon: Icons.phone_missed_rounded,
                          title: 'No calls found',
                          message:
                              'Could not load call history for this number.',
                        )
                      else
                        ..._rows!.map((row) => Padding(
                              padding: const EdgeInsets.only(
                                bottom: AppSpacing.pinCardGap,
                              ),
                              child: _UnregisteredHistoryTile(
                                row: row,
                                attaching: _attaching,
                                onAttach: () => _attachFor(row.entry),
                              ),
                            )),
                    ],
                  ),
      ),
    );
  }
}

class _HistoryRow {
  const _HistoryRow({required this.entry, this.recording});

  final CallLogEntry entry;
  final RecordingFile? recording;
}

class _UnregisteredHistoryTile extends StatelessWidget {
  const _UnregisteredHistoryTile({
    required this.row,
    required this.onAttach,
    this.attaching = false,
  });

  final _HistoryRow row;
  final VoidCallback onAttach;
  final bool attaching;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final e = row.entry;
    final rel = formatRelativeContact(e.timestampMs);
    final duration = e.callType == 'MISSED' && e.durationSec <= 0
        ? 'Missed'
        : (e.durationSec > 0 ? _formatDuration(e.durationSec) : '0s');
    final recording = row.recording;

    return AppPinCard(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: _dirBg(e.callType, cs),
                  borderRadius: AppRadii.borderMd,
                ),
                child: Icon(
                  _dirIcon(e.callType),
                  color: _dirFg(e.callType, cs),
                  size: 20,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      e.callType.substring(0, 1) +
                          e.callType.substring(1).toLowerCase(),
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [?rel, duration].join(' · '),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: cs.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              if (recording != null)
                RecordingPlayIconButton(
                  uri: recording.uri,
                  tooltip: 'Play (on device)',
                )
              else if (callSupportsRecordingAttach(e.callType, e.durationSec))
                attaching
                    ? const SizedBox(
                        width: 40,
                        height: 40,
                        child: Padding(
                          padding: EdgeInsets.all(10),
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    : AttachRecordingButton(onPressed: onAttach),
            ],
          ),
          if (recording != null) InCardRecordingProgress(uri: recording.uri),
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
    return '${m}m ${s.toString().padLeft(2, '0')}s';
  }
}
