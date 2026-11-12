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

/// Lead Detail Screen with Pinterest-inspired Bento Profile Layout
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
        content: Text('Delete "${lead.name}"? This cannot be undone.'),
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
      await ref.read(leadsRepositoryProvider).deleteLead(lead.id);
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
                              AppStatusPill(
                                status: status,
                                onTap: () async {
                                  final newStatus = await AppStatusPickerSheet.show(
                                      context, status);
                                  if (newStatus != null && newStatus != status) {
                                    await ref.read(leadsRepositoryProvider).updateLead(
                                          lead.id,
                                          status: Value(newStatus.dbValue),
                                        );
                                    ref.invalidate(leadDetailProvider(lead.id));
                                  }
                                },
                              ),
                              if (lead.businessType != null &&
                                  lead.businessType!.isNotEmpty)
                                Chip(
                                  label: Text(lead.businessType!),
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

          // ── Quick Actions Row ──────────────────────────────────────────────
          phonesAsync.maybeWhen(
            data: (phones) {
              final primaryPhone = phones.isNotEmpty
                  ? phones.firstWhere((p) => p.isPrimary, orElse: () => phones.first)
                  : null;

              return Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      icon: const Icon(Icons.call_rounded),
                      label: const Text('Call'),
                      onPressed: primaryPhone != null
                          ? () async {
                              final uri = Uri(scheme: 'tel', path: primaryPhone.e164);
                              if (await canLaunchUrl(uri)) await launchUrl(uri);
                            }
                          : null,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.alarm_add_rounded),
                      label: const Text('Remind'),
                      onPressed: () => _openReminderSheet(context, ref),
                    ),
                  ),
                ],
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
                            if (reminder.notes != null && reminder.notes!.isNotEmpty)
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
                _CardHeader(title: 'Phone Numbers', icon: Icons.phone_rounded),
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
                      children: phones.map((p) => _PhoneRow(phone: p)).toList(),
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
                  _CardHeader(title: 'Notes', icon: Icons.notes_rounded),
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

          // ── Images Gallery Card ────────────────────────────────────────────
          imagesAsync.maybeWhen(
            data: (images) {
              if (images.isEmpty) return const SizedBox.shrink();
              return Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.md),
                child: AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _CardHeader(title: 'Images (${images.length})', icon: Icons.image_rounded),
                      const SizedBox(height: AppSpacing.sm),
                      SizedBox(
                        height: 100,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: images.length,
                          separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.sm),
                          itemBuilder: (_, i) => _ImageThumbnail(image: images[i]),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
            orElse: () => const SizedBox.shrink(),
          ),

          // ── Custom Sections Cards ──────────────────────────────────────────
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
                          if (s.title.isNotEmpty)
                            _CardHeader(title: s.title, icon: Icons.folder_open_rounded),
                          if (s.title.isNotEmpty) const SizedBox(height: AppSpacing.sm),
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

          // ── Call History ───────────────────────────────────────────────────
          callsAsync.maybeWhen(
            data: (calls) {
              if (calls.isEmpty) return const SizedBox.shrink();
              return AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _CardHeader(title: 'Call History (${calls.length})', icon: Icons.history_rounded),
                    const SizedBox(height: AppSpacing.sm),
                    ...calls.take(5).map((call) {
                      final dateStr = DateDisplay.formatMs(
                        call.startedAt,
                        mode: settings.calendarDisplayMode,
                        amharic: settings.language == 'am',
                      );
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          call.callType == 'OUTGOING'
                              ? Icons.call_made_rounded
                              : (call.callType == 'MISSED'
                                  ? Icons.call_missed_rounded
                                  : Icons.call_received_rounded),
                          color: call.callType == 'MISSED' ? cs.error : cs.primary,
                        ),
                        title: Text(call.e164),
                        subtitle: Text(
                          '$dateStr · ${call.durationSec > 0 ? '${call.durationSec}s' : 'Missed'}',
                          style: theme.textTheme.bodySmall,
                        ),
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
        Text(
          title,
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: cs.primary,
              ),
        ),
      ],
    );
  }
}

class _PhoneRow extends StatelessWidget {
  const _PhoneRow({required this.phone});

  final LeadPhone phone;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Row(
        children: [
          Icon(
            phone.isPrimary ? Icons.star_rounded : Icons.phone_outlined,
            size: 20,
            color: phone.isPrimary ? cs.primary : cs.outline,
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  phone.e164,
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                ),
                if (phone.label != null && phone.label!.isNotEmpty)
                  Text(
                    phone.label!,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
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
            onPressed: () async {
              final uri = Uri(scheme: 'tel', path: phone.e164);
              if (await canLaunchUrl(uri)) await launchUrl(uri);
            },
          ),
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
            child: const Icon(Icons.broken_image_rounded),
          );
        },
      ),
    );
  }
}
