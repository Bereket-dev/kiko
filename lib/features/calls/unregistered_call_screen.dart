import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../core/pigeon/call_log_api.g.dart';
import '../../core/pigeon/recording_files_api.g.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_content_container.dart';
import '../../core/widgets/app_empty_state.dart';
import '../../core/widgets/app_error_state.dart';
import '../../core/widgets/app_loading_state.dart';
import '../../core/widgets/relative_time_label.dart';
import 'recording_match_engine.dart';
import 'recording_player_widget.dart';

// ─────────────────────────────────────────────────────────────────────────────
// UnregisteredCallScreen — detail for callers not yet saved as leads
// ─────────────────────────────────────────────────────────────────────────────

class UnregisteredCallScreen extends StatefulWidget {
  const UnregisteredCallScreen({
    super.key,
    required this.phone,
    this.commonName,
  });

  final String phone;
  final String? commonName;

  @override
  State<UnregisteredCallScreen> createState() => _UnregisteredCallScreenState();
}

class _UnregisteredCallScreenState extends State<UnregisteredCallScreen> {
  static const _limit = 100;
  static const _engine = RecordingMatchEngine();

  List<_HistoryRow>? _rows;
  bool _loading = true;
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

      List<RecordingFile?> files = const [];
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

      final rows = forPhone
          .map(
            (e) => _HistoryRow(
              entry: e,
              recording: files.isEmpty
                  ? null
                  : _engine.findBestMatchForCallLog(files, e)?.file,
            ),
          )
          .toList();

      if (mounted) {
        setState(() {
          _rows = rows;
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

  void _addAsLead() {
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
                      112,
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
                              'Not saved as a lead yet. Add them to keep notes, reminders, and full call history.',
                              style: theme.textTheme.bodyMedium?.copyWith(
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
                              child: _UnregisteredHistoryTile(row: row),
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
  const _UnregisteredHistoryTile({required this.row});

  final _HistoryRow row;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final e = row.entry;
    final rel = formatRelativeContact(e.timestampMs);
    final duration = e.callType == 'MISSED' && e.durationSec <= 0
        ? 'Missed'
        : (e.durationSec > 0 ? _formatDuration(e.durationSec) : '0s');

    return AppPinCard(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: _dirBg(e.callType, cs),
              borderRadius: AppRadii.borderMd,
            ),
            child: Icon(_dirIcon(e.callType), color: _dirFg(e.callType, cs), size: 20),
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
          if (row.recording != null)
            RecordingPlayIconButton(uri: row.recording!.uri),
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
