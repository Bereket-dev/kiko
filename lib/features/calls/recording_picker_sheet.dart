import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/pigeon/recording_files_api.g.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/widgets/relative_time_label.dart';
import 'recording_player_widget.dart';

// ─────────────────────────────────────────────────────────────────────────────
// RecordingPickerSheet — pick an OEM recording to attach to a call
// ─────────────────────────────────────────────────────────────────────────────

class RecordingPickerSheet extends ConsumerStatefulWidget {
  const RecordingPickerSheet({
    super.key,
    required this.files,
    this.excludeUris = const {},
    this.title = 'Attach recording',
  });

  final List<RecordingFile> files;
  final Set<String> excludeUris;
  final String title;

  /// Shows the sheet and returns the chosen file, or null if cancelled.
  static Future<RecordingFile?> show(
    BuildContext context, {
    required List<RecordingFile> files,
    Set<String> excludeUris = const {},
    String title = 'Attach recording',
  }) {
    return showModalBottomSheet<RecordingFile>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => RecordingPickerSheet(
        files: files,
        excludeUris: excludeUris,
        title: title,
      ),
    );
  }

  @override
  ConsumerState<RecordingPickerSheet> createState() =>
      _RecordingPickerSheetState();
}

class _RecordingPickerSheetState extends ConsumerState<RecordingPickerSheet> {
  late final TextEditingController _search;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _search = TextEditingController();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<RecordingFile> get _visible {
    final q = _query.trim().toLowerCase();
    final base = widget.files
        .where((f) => !widget.excludeUris.contains(f.uri))
        .toList()
      ..sort((a, b) => b.lastModifiedMs.compareTo(a.lastModifiedMs));
    if (q.isEmpty) return base;
    return base
        .where((f) => f.displayName.toLowerCase().contains(q))
        .toList();
  }

  String _fmtDuration(int ms) {
    if (ms <= 0) return '--:--';
    final total = ms ~/ 1000;
    final m = (total ~/ 60).toString().padLeft(2, '0');
    final s = (total % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final visible = _visible;
    final height = MediaQuery.sizeOf(context).height * 0.75;

    return SizedBox(
      height: height,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.md,
              AppSpacing.lg,
              AppSpacing.sm,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: AppSpacing.md),
                    decoration: BoxDecoration(
                      color: cs.outlineVariant.withValues(alpha: 0.8),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Text(
                  widget.title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Pick the file for this call. Matching files for other '
                  'calls on this number are attached automatically when possible.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: _search,
                  decoration: InputDecoration(
                    hintText: 'Filter by file name',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: _query.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.clear_rounded),
                            onPressed: () {
                              _search.clear();
                              setState(() => _query = '');
                            },
                          ),
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                  onChanged: (v) => setState(() => _query = v),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: visible.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.xl),
                      child: Text(
                        widget.files.isEmpty
                            ? 'No recordings found. Link your call-recordings '
                                'folder in Settings, then try again.'
                            : 'No unused recordings match this filter.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.symmetric(
                      vertical: AppSpacing.sm,
                    ),
                    itemCount: visible.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, i) {
                      final file = visible[i];
                      final rel = formatRelativeContact(file.lastModifiedMs);
                      return ListTile(
                        leading: RecordingPlayIconButton(uri: file.uri),
                        title: Text(
                          file.displayName,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          [
                            ?rel,
                            _fmtDuration(file.durationMs),
                          ].join(' · '),
                        ),
                        trailing: FilledButton(
                          onPressed: () => Navigator.of(context).pop(file),
                          child: const Text('Use'),
                        ),
                        onTap: () => Navigator.of(context).pop(file),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

/// Loads recordings since [sinceMs] (default 30 days) and opens the picker.
Future<RecordingFile?> pickRecordingForCall(
  BuildContext context, {
  required int sinceMs,
  Set<String> excludeUris = const {},
}) async {
  List<RecordingFile> files;
  try {
    files = await RecordingFilesApiClient().getRecordingsSince(sinceMs);
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not list recordings: $e')),
      );
    }
    return null;
  }
  if (!context.mounted) return null;
  return RecordingPickerSheet.show(
    context,
    files: files,
    excludeUris: excludeUris,
  );
}
