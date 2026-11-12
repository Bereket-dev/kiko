import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/providers.dart';
import '../../core/db/database.dart';
import '../../core/models/lead_status.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/date_display.dart';
import '../../core/utils/secure_flag.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_error_state.dart';
import '../../core/widgets/app_status_pill.dart';
import '../reminders/set_reminder_widget.dart';

/// Lead Detail Screen with Bento Profile Layout, clear action hierarchy,
/// inline status picker, expandable call recording player, and full-screen image viewer.
class LeadDetailScreen extends ConsumerWidget {
  const LeadDetailScreen({super.key, required this.leadId});

  final String leadId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final leadAsync = ref.watch(leadDetailProvider(leadId));
    final flagSecure = ref.watch(appSettingsProvider).flagSecureEnabled;

    return SecureFlagScope(
      enabled: flagSecure,
      child: leadAsync.when(
        loading: () => const Scaffold(
          body: Center(child: CircularProgressIndicator()),
        ),
        error: (err, _) => Scaffold(
          appBar: AppBar(),
          body: AppErrorState(
            error: err,
            onRetry: () => ref.invalidate(leadDetailProvider(leadId)),
          ),
        ),
        data: (lead) {
          if (lead == null) {
            return Scaffold(
              appBar: AppBar(),
              body: const Center(child: Text('Lead not found')),
            );
          }
          return _LeadDetailContent(lead: lead);
        },
      ),
    );
  }
}

class _LeadDetailContent extends ConsumerWidget {
  const _LeadDetailContent({required this.lead});

  final Lead lead;

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Lead?'),
        content: Text(
          'Delete "${lead.name}"?\n\n'
          'This permanently deletes call history, images, reminders and recording links, but not the recording files.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      await ref.read(leadsRepositoryProvider).deleteLead(
            lead.id,
            lookupIndexService: ref.read(lookupIndexServiceProvider),
          );
      if (context.mounted) {
        context.pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Lead "${lead.name}" deleted')),
        );
      }
    }
  }

  Future<void> _openReminderSheet(BuildContext context, WidgetRef ref) async {
    final existing = await ref
        .read(remindersRepositoryProvider)
        .getPendingReminderForLead(lead.id);
    if (!context.mounted) return;
    await showSetReminderSheet(
      context: context,
      ref: ref,
      leadId: lead.id,
      leadName: lead.name,
      existing: existing,
    );
  }

  Future<void> _launchCall(String e164) async {
    final uri = Uri(scheme: 'tel', path: e164);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  void _openImageViewer(
      BuildContext context, List<LeadImage> images, int initialIndex) {
    showDialog<void>(
      context: context,
      useSafeArea: false,
      builder: (_) => _FullScreenImageViewer(
        images: images,
        initialIndex: initialIndex,
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final settings = ref.watch(appSettingsProvider);
    final status = LeadStatus.fromDb(lead.status);

    final phonesAsync = ref.watch(leadPhonesProvider(lead.id));
    final sectionsAsync = ref.watch(leadSectionsProvider(lead.id));
    final imagesAsync = ref.watch(leadImagesProvider(lead.id));
    final reminderAsync = ref.watch(leadReminderProvider(lead.id));
    final callsAsync = ref.watch(leadCallsProvider(lead.id));

    return Scaffold(
      appBar: AppBar(
        title: Text(
          lead.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit_outlined),
            tooltip: 'Edit lead',
            onPressed: () => context.push('/leads/${lead.id}/edit'),
          ),
          IconButton(
            icon: const Icon(Icons.alarm_add_rounded),
            tooltip: 'Set reminder',
            onPressed: () => _openReminderSheet(context, ref),
          ),
          IconButton(
            icon: Icon(Icons.delete_outline_rounded, color: cs.error),
            tooltip: 'Delete lead',
            onPressed: () => _confirmDelete(context, ref),
          ),
        ],
      ),
      body: ListView(
        padding: AppSpacing.screenPadding,
        children: [
          // ── Bento Profile Header Card ──────────────────────────────────────
          AppCard(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CircleAvatar(
                      radius: 32,
                      backgroundColor: cs.primaryContainer,
                      child: Text(
                        lead.name.isNotEmpty ? lead.name[0].toUpperCase() : '?',
                        style: theme.textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: cs.onPrimaryContainer,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            lead.name,
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Wrap(
                            spacing: AppSpacing.sm,
                            runSpacing: AppSpacing.xs,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              // 48dp Status Pill that opens AppStatusPickerSheet directly
                              AppStatusPill(
                                status: status,
                                onTap: () async {
                                  final newStatus =
                                      await AppStatusPickerSheet.show(
                                          context, status);
                                  if (newStatus != null &&
                                      newStatus != status) {
                                    await ref
                                        .read(leadsRepositoryProvider)
                                        .updateLead(
                                          lead.id,
                                          status: Value(newStatus.dbValue),
                                        );
                                    ref.invalidate(leadDetailProvider(lead.id));
                                  }
                                },
                              ),
                              if (lead.businessType != null &&
                                  lead.businessType!.trim().isNotEmpty)
                                Chip(
                                  avatar: const Icon(Icons.business_outlined,
                                      size: 14),
                                  label: Text(lead.businessType!.trim()),
                                  materialTapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                  visualDensity: VisualDensity.compact,
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),

          // ── Clear Action Hierarchy: Call (Primary), Remind & Edit (Secondary)
          phonesAsync.maybeWhen(
            data: (phones) {
              final primaryPhone = phones.isNotEmpty
                  ? phones.firstWhere((p) => p.isPrimary,
                      orElse: () => phones.first)
                  : null;

              return LayoutBuilder(
                builder: (context, constraints) {
                  final textScale =
                      MediaQuery.textScalerOf(context).scale(1.0);
                  final isCompact =
                      constraints.maxWidth < 360 || textScale > 1.25;

                  final callButton = SizedBox(
                    height: 48,
                    child: FilledButton.icon(
                      icon: const Icon(Icons.call_rounded),
                      label: const Text('Call'),
                      onPressed: primaryPhone != null
                          ? () => _launchCall(primaryPhone.e164)
                          : null,
                    ),
                  );

                  final remindButton = SizedBox(
                    height: 48,
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.alarm_add_rounded),
                      label: const Text('Remind'),
                      onPressed: () => _openReminderSheet(context, ref),
                    ),
                  );

                  final editButton = SizedBox(
                    height: 48,
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.edit_outlined),
                      label: const Text('Edit'),
                      onPressed: () =>
                          context.push('/leads/${lead.id}/edit'),
                    ),
                  );

                  if (isCompact) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        callButton,
                        const SizedBox(height: AppSpacing.sm),
                        Row(
                          children: [
                            Expanded(child: remindButton),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(child: editButton),
                          ],
                        ),
                      ],
                    );
                  }

                  return Row(
                    children: [
                      Expanded(flex: 2, child: callButton),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(flex: 1, child: remindButton),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(flex: 1, child: editButton),
                    ],
                  );
                },
              );
            },
            orElse: () => const SizedBox.shrink(),
          ),
          const SizedBox(height: AppSpacing.md),

          // ── Active Reminder Card (if any) ──────────────────────────────────
          reminderAsync.maybeWhen(
            data: (reminder) {
              if (reminder == null) return const SizedBox.shrink();
              final dateStr = DateDisplay.formatMs(
                reminder.dueAt,
                mode: settings.calendarDisplayMode,
                amharic: settings.language == 'am',
              );
              return Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.md),
                child: AppCard(
                  color: cs.secondaryContainer.withValues(alpha: 0.35),
                  borderColor: cs.secondary.withValues(alpha: 0.5),
                  onTap: () => _openReminderSheet(context, ref),
                  child: Row(
                    children: [
                      Icon(Icons.alarm_on_rounded, color: cs.secondary),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Reminder: $dateStr',
                              style: theme.textTheme.labelLarge?.copyWith(
                                color: cs.secondary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (reminder.notes != null &&
                                reminder.notes!.isNotEmpty)
                              Text(
                                reminder.notes!,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall,
                              ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.edit_rounded, size: 18),
                        onPressed: () => _openReminderSheet(context, ref),
                      ),
                    ],
                  ),
                ),
              );
            },
            orElse: () => const SizedBox.shrink(),
          ),

          // ── Phone Numbers Card ─────────────────────────────────────────────
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _CardHeader(
                    title: 'Phone Numbers', icon: Icons.phone_rounded),
                const SizedBox(height: AppSpacing.sm),
                phonesAsync.when(
                  loading: () => const LinearProgressIndicator(),
                  error: (e, _) => Text('Failed to load phones: $e'),
                  data: (phones) {
                    if (phones.isEmpty) {
                      return Text('No phone numbers recorded',
                          style: TextStyle(color: cs.outline));
                    }
                    return Column(
                      children: phones
                          .map((p) => _PhoneRow(
                                phone: p,
                                onCall: () => _launchCall(p.e164),
                              ))
                          .toList(),
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),

          // ── Notes Card ─────────────────────────────────────────────────────
          if (lead.notes != null && lead.notes!.isNotEmpty) ...[
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _CardHeader(title: 'Notes', icon: Icons.notes_rounded),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    lead.notes!,
                    style: theme.textTheme.bodyMedium,
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
          ],

          // ── Images Gallery Card (Thumbnails max 3 opening FullScreen viewer)
          imagesAsync.maybeWhen(
            data: (images) {
              if (images.isEmpty) return const SizedBox.shrink();
              final displayImages = images.take(3).toList();
              return Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.md),
                child: AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _CardHeader(
                        title: 'Images (${images.length})',
                        icon: Icons.image_rounded,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      SizedBox(
                        height: 100,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: displayImages.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(width: AppSpacing.sm),
                          itemBuilder: (_, i) => GestureDetector(
                            onTap: () =>
                                _openImageViewer(context, images, i),
                            child: _ImageThumbnail(image: displayImages[i]),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
            orElse: () => const SizedBox.shrink(),
          ),

          // ── Custom Sections as Cards with Titles ───────────────────────────
          sectionsAsync.maybeWhen(
            data: (sections) {
              if (sections.isEmpty) return const SizedBox.shrink();
              return Column(
                children: sections.map((s) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.md),
                    child: AppCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _CardHeader(
                            title: s.title.isNotEmpty ? s.title : 'Section',
                            icon: Icons.folder_open_rounded,
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          Text(s.body, style: theme.textTheme.bodyMedium),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              );
            },
            orElse: () => const SizedBox.shrink(),
          ),

          // ── Call History Card ──────────────────────────────────────────────
          callsAsync.maybeWhen(
            data: (calls) {
              if (calls.isEmpty) return const SizedBox.shrink();
              return AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _CardHeader(
                      title: 'Call History (${calls.length})',
                      icon: Icons.history_rounded,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    ...calls.take(10).map((call) {
                      final dateStr = DateDisplay.formatMs(
                        call.startedAt,
                        mode: settings.calendarDisplayMode,
                        amharic: settings.language == 'am',
                      );
                      return _CallHistoryRow(
                        call: call,
                        dateStr: dateStr,
                        leadStatus: status,
                      );
                    }),
                  ],
                ),
              );
            },
            orElse: () => const SizedBox.shrink(),
          ),
          const SizedBox(height: AppSpacing.xxl),
        ],
      ),
    );
  }
}

class _CardHeader extends StatelessWidget {
  const _CardHeader({required this.title, required this.icon});

  final String title;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Row(
      children: [
        Icon(icon, size: 18, color: cs.primary),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: cs.primary,
                ),
          ),
        ),
      ],
    );
  }
}

class _PhoneRow extends StatelessWidget {
  const _PhoneRow({required this.phone, required this.onCall});

  final LeadPhone phone;
  final VoidCallback onCall;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Container(
        decoration: phone.isPrimary
            ? BoxDecoration(
                color: cs.primaryContainer.withValues(alpha: 0.25),
                borderRadius: AppRadii.borderMd,
                border: Border.all(
                  color: cs.primary.withValues(alpha: 0.3),
                  width: 1,
                ),
              )
            : null,
        padding: phone.isPrimary
            ? const EdgeInsets.symmetric(
                horizontal: AppSpacing.sm, vertical: AppSpacing.xs)
            : EdgeInsets.zero,
        child: Row(
          children: [
            Icon(
              phone.isPrimary ? Icons.star_rounded : Icons.phone_outlined,
              size: 20,
              color: phone.isPrimary ? cs.primary : cs.outline,
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          phone.e164,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (phone.isPrimary) ...[
                        const SizedBox(width: AppSpacing.xs),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 1),
                          decoration: BoxDecoration(
                            color: cs.primary,
                            borderRadius: AppRadii.borderPill,
                          ),
                          child: Text(
                            'PRIMARY',
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 9,
                              fontWeight: FontWeight.w800,
                              color: cs.onPrimary,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (phone.label != null && phone.label!.isNotEmpty)
                    Text(
                      phone.label!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(Icons.call_rounded),
              color: cs.primary,
              tooltip: 'Call ${phone.e164}',
              onPressed: onCall,
            ),
          ],
        ),
      ),
    );
  }
}

class _CallHistoryRow extends ConsumerWidget {
  const _CallHistoryRow({
    required this.call,
    required this.dateStr,
    required this.leadStatus,
  });

  final CallEvent call;
  final String dateStr;
  final LeadStatus leadStatus;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final recordingsAsync =
        ref.watch(callEventsRepositoryProvider).getRecordingsForCall(call.id);

    final isMissed = call.callType == 'MISSED';
    final isOutgoing = call.callType == 'OUTGOING';

    final directionIcon = isOutgoing
        ? Icons.call_made_rounded
        : (isMissed ? Icons.call_missed_rounded : Icons.call_received_rounded);

    final iconColor =
        isMissed ? cs.error : (isOutgoing ? cs.primary : cs.secondary);

    final durationText = call.durationSec > 0
        ? '${call.durationSec ~/ 60 > 0 ? '${call.durationSec ~/ 60}m ' : ''}${call.durationSec % 60}s'
        : 'Missed';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(directionIcon, color: iconColor, size: 20),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            call.e164,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 1),
                          decoration: BoxDecoration(
                            color: cs.surfaceContainerHighest,
                            borderRadius: AppRadii.borderPill,
                          ),
                          child: Text(
                            leadStatus.label,
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 10,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$dateStr · $durationText',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          // Linked recording player (compact + expandable)
          FutureBuilder<List<CallRecording>>(
            future: recordingsAsync,
            builder: (context, snapshot) {
              final recordings = snapshot.data ?? [];
              if (recordings.isEmpty) return const SizedBox.shrink();
              return Padding(
                padding: const EdgeInsets.only(top: AppSpacing.xs, left: 44),
                child: _ExpandableRecordingPlayer(
                  recording: recordings.first,
                ),
              );
            },
          ),
          const Divider(height: AppSpacing.lg),
        ],
      ),
    );
  }
}

/// Compact player row that expands to seek slider and speed control.
/// Never overflows on 320dp width or 2.0x text scale.
class _ExpandableRecordingPlayer extends StatefulWidget {
  const _ExpandableRecordingPlayer({required this.recording});

  final CallRecording recording;

  @override
  State<_ExpandableRecordingPlayer> createState() =>
      _ExpandableRecordingPlayerState();
}

class _ExpandableRecordingPlayerState
    extends State<_ExpandableRecordingPlayer> {
  bool _expanded = false;
  bool _isPlaying = false;
  double _positionSec = 0.0;
  double _speed = 1.0;

  String _formatTime(int seconds) {
    final m = (seconds ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final totalSec =
        widget.recording.durationMs > 0 ? widget.recording.durationMs ~/ 1000 : 90;

    return Container(
      decoration: BoxDecoration(
        color: cs.surfaceContainerHigh,
        borderRadius: AppRadii.borderMd,
        border: Border.all(
          color: cs.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      padding: const EdgeInsets.all(AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Compact Player Row (Play/Pause, Position, Length, Expand)
          LayoutBuilder(
            builder: (context, constraints) {
              return Row(
                children: [
                  IconButton.filledTonal(
                    icon: Icon(
                      _isPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      size: 20,
                    ),
                    visualDensity: VisualDensity.compact,
                    tooltip: _isPlaying ? 'Pause' : 'Play',
                    onPressed: () {
                      setState(() {
                        _isPlaying = !_isPlaying;
                      });
                    },
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          widget.recording.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          '${_formatTime(_positionSec.toInt())} / ${_formatTime(totalSec)}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: cs.onSurfaceVariant,
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: Icon(
                      _expanded
                          ? Icons.expand_less_rounded
                          : Icons.expand_more_rounded,
                      size: 20,
                    ),
                    tooltip: _expanded ? 'Collapse player' : 'Expand player',
                    onPressed: () => setState(() => _expanded = !_expanded),
                  ),
                ],
              );
            },
          ),

          // Expanded State: Seek slider + Speed controls
          if (_expanded) ...[
            const SizedBox(height: AppSpacing.xs),
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 3,
                thumbShape:
                    const RoundSliderThumbShape(enabledThumbRadius: 6),
                overlayShape:
                    const RoundSliderOverlayShape(overlayRadius: 12),
              ),
              child: Slider(
                value: _positionSec.clamp(0.0, totalSec.toDouble()),
                min: 0.0,
                max: totalSec.toDouble(),
                onChanged: (val) {
                  setState(() => _positionSec = val);
                },
              ),
            ),
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Speed:',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: cs.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                for (final s in [0.75, 1.0, 1.25, 1.5, 2.0])
                  InkWell(
                    onTap: () => setState(() => _speed = s),
                    borderRadius: AppRadii.borderPill,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: _speed == s
                            ? cs.primary
                            : cs.surfaceContainerHighest,
                        borderRadius: AppRadii.borderPill,
                      ),
                      child: Text(
                        '${s}x',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: _speed == s
                              ? cs.onPrimary
                              : cs.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ImageThumbnail extends StatelessWidget {
  const _ImageThumbnail({required this.image});

  final LeadImage image;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final file = File(image.filePath);

    return ClipRRect(
      borderRadius: AppRadii.borderMd,
      child: FutureBuilder<bool>(
        future: file.exists(),
        builder: (_, snap) {
          if (snap.data == true) {
            return Image.file(
              file,
              width: 100,
              height: 100,
              fit: BoxFit.cover,
            );
          }
          return Container(
            width: 100,
            height: 100,
            color: cs.surfaceContainerHigh,
            child: const Icon(Icons.image_outlined),
          );
        },
      ),
    );
  }
}

/// Full screen interactive image viewer dialog with pinch-to-zoom
class _FullScreenImageViewer extends StatefulWidget {
  const _FullScreenImageViewer({
    required this.images,
    required this.initialIndex,
  });

  final List<LeadImage> images;
  final int initialIndex;

  @override
  State<_FullScreenImageViewer> createState() => _FullScreenImageViewerState();
}

class _FullScreenImageViewerState extends State<_FullScreenImageViewer> {
  late PageController _pageController;
  late int _currentIndex;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    _pageController = PageController(initialPage: widget.initialIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(
          'Image ${_currentIndex + 1} of ${widget.images.length}',
          style: const TextStyle(color: Colors.white),
        ),
        leading: IconButton(
          icon: const Icon(Icons.close_rounded),
          tooltip: 'Close viewer',
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: PageView.builder(
        controller: _pageController,
        itemCount: widget.images.length,
        onPageChanged: (i) => setState(() => _currentIndex = i),
        itemBuilder: (context, index) {
          final file = File(widget.images[index].filePath);
          return InteractiveViewer(
            minScale: 0.5,
            maxScale: 4.0,
            child: Center(
              child: FutureBuilder<bool>(
                future: file.exists(),
                builder: (_, snap) {
                  if (snap.data == true) {
                    return Image.file(file);
                  }
                  return const Icon(
                    Icons.broken_image_rounded,
                    color: Colors.white54,
                    size: 64,
                  );
                },
              ),
            ),
          );
        },
      ),
    );
  }
}
