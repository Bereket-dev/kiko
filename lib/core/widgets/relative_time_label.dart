import 'package:flutter/material.dart';

/// Formats a millisecond epoch as a short relative string ("2h ago").
String? formatRelativeContact(int? ms) {
  if (ms == null) return null;
  final diff =
      DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(ms));
  if (diff.inSeconds < 60) return 'Just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  if (diff.inHours < 24) return '${diff.inHours}h ago';
  if (diff.inDays == 1) return 'Yesterday';
  if (diff.inDays < 7) return '${diff.inDays}d ago';
  if (diff.inDays < 30) return '${(diff.inDays / 7).floor()}w ago';
  if (diff.inDays < 365) return '${(diff.inDays / 30).floor()}mo ago';
  return '${(diff.inDays / 365).floor()}y ago';
}

/// Formats a future due time ("in 25m", "in 2h", "Tomorrow").
String? formatRelativeDue(int? ms) {
  if (ms == null) return null;
  final due = DateTime.fromMillisecondsSinceEpoch(ms);
  final now = DateTime.now();
  final diff = due.difference(now);
  if (diff.isNegative) {
    final late = now.difference(due);
    if (late.inMinutes < 60) return 'Overdue ${late.inMinutes}m';
    if (late.inHours < 24) return 'Overdue ${late.inHours}h';
    return 'Overdue';
  }
  if (diff.inSeconds < 60) return 'Due now';
  if (diff.inMinutes < 60) return 'in ${diff.inMinutes}m';
  if (diff.inHours < 24) {
    final today = DateTime(now.year, now.month, now.day);
    final dueDay = DateTime(due.year, due.month, due.day);
    if (dueDay == today) return 'in ${diff.inHours}h';
    return 'Tomorrow';
  }
  if (diff.inDays == 1) return 'Tomorrow';
  if (diff.inDays < 7) return 'in ${diff.inDays}d';
  return 'in ${(diff.inDays / 7).floor()}w';
}

/// Optional Text widget wrapping [formatRelativeContact].
class RelativeTimeLabel extends StatelessWidget {
  const RelativeTimeLabel({
    super.key,
    required this.timestampMs,
    this.style,
    this.prefix,
    this.fallback,
  });

  final int? timestampMs;
  final TextStyle? style;
  final String? prefix;
  final String? fallback;

  @override
  Widget build(BuildContext context) {
    final label = formatRelativeContact(timestampMs) ?? fallback;
    if (label == null) return const SizedBox.shrink();

    final text = prefix == null ? label : '$prefix$label';
    return Text(
      text,
      style: style ??
          Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
}

/// Phone · relative-time meta line used on lead pins.
class LeadMetaLine extends StatelessWidget {
  const LeadMetaLine({
    super.key,
    this.phone,
    this.timestampMs,
    this.style,
  });

  final String? phone;
  final int? timestampMs;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final rel = formatRelativeContact(timestampMs);
    final parts = <String>[
      if (phone != null && phone!.isNotEmpty) phone!,
      ?rel,
    ];
    if (parts.isEmpty) return const SizedBox.shrink();

    return Text(
      parts.join(' · '),
      style: style ??
          Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
}
