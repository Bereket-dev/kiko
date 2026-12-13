import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_tokens.dart';
import '../../core/widgets/app_card.dart';
import 'recording_playback_controller.dart';

export 'recording_playback_controller.dart' show callSupportsRecordingAttach;

// ─────────────────────────────────────────────────────────────────────────────
// RecordingPlayIconButton — compact in-app play for list cards
// ─────────────────────────────────────────────────────────────────────────────

/// Compact play/pause for list cards. Uses the shared in-app player.
class RecordingPlayIconButton extends ConsumerWidget {
  const RecordingPlayIconButton({
    super.key,
    required this.uri,
    this.tooltip = 'Play recording',
  });

  final String uri;
  final String tooltip;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    final playback = ref.watch(recordingPlaybackProvider);
    final active = playback.isActive(uri);
    final loading = active && playback.loading;
    final playing = active && playback.playing;

    return IconButton.filledTonal(
      icon: loading
          ? SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: cs.primary,
              ),
            )
          : Icon(
              playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
              size: 22,
            ),
      onPressed: loading
          ? null
          : () => ref.read(recordingPlaybackProvider.notifier).toggle(uri),
      tooltip: playing ? 'Pause' : tooltip,
      style: IconButton.styleFrom(
        minimumSize: const Size(40, 40),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// InCardRecordingProgress — scrubbable bottom strip on the active call card
// ─────────────────────────────────────────────────────────────────────────────

/// Progress strip shown at the bottom of a call card while its URI is active.
/// Drag the slider to seek without fighting live position updates.
class InCardRecordingProgress extends ConsumerStatefulWidget {
  const InCardRecordingProgress({super.key, required this.uri});

  final String uri;

  @override
  ConsumerState<InCardRecordingProgress> createState() =>
      _InCardRecordingProgressState();
}

class _InCardRecordingProgressState
    extends ConsumerState<InCardRecordingProgress> {
  /// Local 0..1 while the user is dragging; null when following playback.
  double? _scrubRatio;

  @override
  Widget build(BuildContext context) {
    final playback = ref.watch(recordingPlaybackProvider);
    if (!playback.isActive(widget.uri)) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final totalMs = playback.duration.inMilliseconds;
    final posMs = playback.position.inMilliseconds;
    final liveRatio = totalMs > 0 ? (posMs / totalMs).clamp(0.0, 1.0) : 0.0;
    final ratio = _scrubRatio ?? liveRatio;
    final displayPos = _scrubRatio != null && totalMs > 0
        ? Duration(milliseconds: (ratio * totalMs).round())
        : playback.position;

    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 3,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
              activeTrackColor: cs.primary,
              inactiveTrackColor: cs.surfaceContainerHighest,
              thumbColor: cs.primary,
              overlayColor: cs.primary.withValues(alpha: 0.12),
              // Keep layout height stable so the card doesn't jump.
              trackShape: const RoundedRectSliderTrackShape(),
            ),
            child: SizedBox(
              height: 28,
              child: Slider(
                value: ratio,
                onChangeStart: totalMs <= 0
                    ? null
                    : (v) => setState(() => _scrubRatio = v),
                onChanged: totalMs <= 0
                    ? null
                    : (v) => setState(() => _scrubRatio = v),
                onChangeEnd: totalMs <= 0
                    ? null
                    : (v) async {
                        final ms = (v * totalMs).round();
                        await ref
                            .read(recordingPlaybackProvider.notifier)
                            .seek(Duration(milliseconds: ms));
                        if (mounted) setState(() => _scrubRatio = null);
                      },
              ),
            ),
          ),
          Row(
            children: [
              Text(
                formatPlaybackClock(displayPos),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: cs.primary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              Text(
                ' / ',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: cs.onSurfaceVariant,
                ),
              ),
              Text(
                formatPlaybackClock(
                  playback.duration > Duration.zero
                      ? playback.duration
                      : Duration.zero,
                ),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: cs.onSurfaceVariant,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const Spacer(),
              if (playback.error != null)
                Text(
                  playback.error!,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: cs.error,
                  ),
                )
              else if (playback.playing)
                Text(
                  'Playing',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: cs.primary,
                    fontWeight: FontWeight.w600,
                  ),
                )
              else if (!playback.loading && playback.uri != null)
                Text(
                  'Paused',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// AttachRecordingButton — unmatched rows
// ─────────────────────────────────────────────────────────────────────────────

class AttachRecordingButton extends StatelessWidget {
  const AttachRecordingButton({
    super.key,
    required this.onPressed,
    this.tooltip = 'Attach recording',
  });

  final VoidCallback onPressed;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    return IconButton.filledTonal(
      icon: const Icon(Icons.link_rounded, size: 20),
      onPressed: onPressed,
      tooltip: tooltip,
      style: IconButton.styleFrom(
        minimumSize: const Size(40, 40),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// RecordingPlayerWidget — richer card with metadata
// ─────────────────────────────────────────────────────────────────────────────

class RecordingPlayerWidget extends ConsumerWidget {
  const RecordingPlayerWidget({
    super.key,
    required this.uri,
    required this.displayName,
    required this.durationMs,
    this.isMissing = false,
    this.onReattach,
    this.onRemove,
  });

  final String uri;
  final String displayName;
  final int durationMs;
  final bool isMissing;
  final VoidCallback? onReattach;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    if (isMissing) {
      return _MissingRecordingCard(
        displayName: displayName,
        onReattach: onReattach,
        onRemove: onRemove,
      );
    }

    final playback = ref.watch(recordingPlaybackProvider);
    final active = playback.isActive(uri);
    final loading = active && playback.loading;
    final playing = active && playback.playing;
    final knownDuration = durationMs > 0
        ? Duration(milliseconds: durationMs)
        : playback.duration;

    return AppPinCard(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconButton.filled(
                icon: loading
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Icon(
                        playing
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                      ),
                onPressed: loading
                    ? null
                    : () => ref
                        .read(recordingPlaybackProvider.notifier)
                        .toggle(uri),
                tooltip: playing ? 'Pause' : 'Play',
                style: IconButton.styleFrom(
                  backgroundColor: cs.primary,
                  foregroundColor: cs.onPrimary,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      active
                          ? '${formatPlaybackClock(playback.position)} / '
                              '${formatPlaybackClock(knownDuration)}'
                          : formatPlaybackClock(knownDuration),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: cs.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              if (onRemove != null)
                IconButton(
                  icon: Icon(Icons.link_off_outlined, color: cs.error),
                  tooltip: 'Remove link',
                  onPressed: onRemove,
                ),
            ],
          ),
          if (active) InCardRecordingProgress(uri: uri),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _MissingRecordingCard
// ─────────────────────────────────────────────────────────────────────────────

class _MissingRecordingCard extends StatelessWidget {
  const _MissingRecordingCard({
    required this.displayName,
    this.onReattach,
    this.onRemove,
  });

  final String displayName;
  final VoidCallback? onReattach;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return AppPinCard(
      color: cs.errorContainer.withValues(alpha: 0.3),
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        children: [
          Icon(Icons.broken_image_outlined, color: cs.error),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.onErrorContainer,
                    decoration: TextDecoration.lineThrough,
                  ),
                ),
                Text(
                  'File not found',
                  style:
                      theme.textTheme.labelSmall?.copyWith(color: cs.error),
                ),
              ],
            ),
          ),
          if (onReattach != null)
            TextButton(
              onPressed: onReattach,
              child: const Text('Re-attach'),
            ),
          if (onRemove != null)
            TextButton(
              style: TextButton.styleFrom(foregroundColor: cs.error),
              onPressed: onRemove,
              child: const Text('Remove'),
            ),
        ],
      ),
    );
  }
}
