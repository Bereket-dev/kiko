import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/providers.dart';
import '../../core/db/database.dart';
import '../../core/models/lead_status.dart';
import '../../core/pigeon/call_log_api.g.dart';
import '../../core/pigeon/recording_files_api.g.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/date_display.dart';
import '../../core/utils/secure_flag.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_error_state.dart';
import '../../core/widgets/app_status_pill.dart';
import '../../core/widgets/lead_avatar.dart';
import '../../core/widgets/relative_time_label.dart';
import '../calls/lead_recording_archive_service.dart';
import '../calls/recording_match_engine.dart';
import '../calls/recording_picker_sheet.dart';
import '../calls/recording_player_widget.dart';
import '../reminders/set_reminder_widget.dart';

// ─────────────────────────────────────────────────────────────────────────────
// LeadDetailScreen — entry point
// ─────────────────────────────────────────────────────────────────────────────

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
        loading: () => _LoadingScaffold(leadId: leadId),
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

// ─────────────────────────────────────────────────────────────────────────────
// Loading scaffold — skeleton while data arrives
// ─────────────────────────────────────────────────────────────────────────────

class _LoadingScaffold extends StatelessWidget {
  const _LoadingScaffold({required this.leadId});

  final String leadId;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(),
      body: const _SkeletonBody(),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _SkeletonBody — animated placeholder while lead loads
// ─────────────────────────────────────────────────────────────────────────────

class _SkeletonBody extends StatefulWidget {
  const _SkeletonBody();

  @override
  State<_SkeletonBody> createState() => _SkeletonBodyState();
}

class _SkeletonBodyState extends State<_SkeletonBody>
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
          cs.surfaceContainerHighest,
          cs.surfaceContainerHigh,
          _anim.value,
        )!;

        return ListView(
          padding: AppSpacing.screenPadding,
          children: [
            // Hero skeleton
            AppPinCard(
              enablePressScale: false,
              child: _SkeletonHero(shimmer: shimmer),
            ),
            const SizedBox(height: AppSpacing.md),
            // Three content bone rows
            _BoneCard(shimmer: shimmer),
            const SizedBox(height: AppSpacing.md),
            _BoneCard(shimmer: shimmer),
            const SizedBox(height: AppSpacing.md),
            _BoneCard(shimmer: shimmer),
          ],
        );
      },
    );
  }
}

class _SkeletonHero extends StatelessWidget {
  const _SkeletonHero({required this.shimmer});

  final Color shimmer;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: AppSpacing.pinAvatarLg,
              height: AppSpacing.pinAvatarLg,
              decoration: BoxDecoration(color: shimmer, shape: BoxShape.circle),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _Bone(height: 18, color: shimmer),
                  const SizedBox(height: AppSpacing.sm),
                  _Bone(width: 90, height: 22, color: shimmer,
                      radius: AppRadii.borderPill),
                  const SizedBox(height: AppSpacing.xs),
                  _Bone(width: 130, height: 11, color: shimmer),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        Row(
          children: [
            Expanded(
                flex: 2, child: _Bone(height: 44, color: shimmer,
                    radius: AppRadii.borderPill)),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
                child: _Bone(height: 44, color: shimmer,
                    radius: AppRadii.borderPill)),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
                child: _Bone(height: 44, color: shimmer,
                    radius: AppRadii.borderPill)),
          ],
        ),
      ],
    );
  }
}

class _BoneCard extends StatelessWidget {
  const _BoneCard({required this.shimmer});

  final Color shimmer;

  @override
  Widget build(BuildContext context) {
    return AppPinCard(
      enablePressScale: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Bone(width: 80, height: 11, color: shimmer),
          const SizedBox(height: AppSpacing.sm),
          _Bone(height: 14, color: shimmer),
          const SizedBox(height: AppSpacing.xs),
          _Bone(width: 200, height: 14, color: shimmer),
        ],
      ),
    );
  }
}

class _Bone extends StatelessWidget {
  const _Bone({
    required this.height,
    required this.color,
    this.width,
    this.radius,
  });

  final double? width;
  final double height;
  final Color color;
  final BorderRadius? radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: color,
        borderRadius: radius ?? AppRadii.borderSm,
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _LeadDetailContent — main content scaffold
// ─────────────────────────────────────────────────────────────────────────────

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
          'This permanently deletes call history, images, reminders and '
          'recording links, but not the recording files.',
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
    final deviceCallsAsync = ref.watch(leadDeviceCallLogProvider(lead.id));

    // Determine hero image: first lead image file that exists on disk.
    final Widget? heroImageWidget = imagesAsync.whenOrNull(
      data: (images) {
        if (images.isEmpty) return null;
        final firstPath = images.first.filePath;
        if (File(firstPath).existsSync()) {
          return Image.file(
            File(firstPath),
            fit: BoxFit.cover,
            cacheWidth: 800,
          );
        }
        return null;
      },
    );

    final hasHeroImage = heroImageWidget != null;
    final heroImagePath =
        hasHeroImage ? imagesAsync.value!.first.filePath : null;

    final avatarWidget = LeadAvatar(
      name: lead.name,
      imagePath: heroImagePath,
      size: AppSpacing.pinAvatarLg,
    );

    final businessLine = lead.businessType?.trim();
    final relContact = formatRelativeContact(lead.lastContactAt);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          lead.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          PopupMenuButton<_OverflowAction>(
            icon: const Icon(Icons.more_horiz_rounded),
            tooltip: 'More actions',
            onSelected: (action) {
              if (action == _OverflowAction.delete) {
                _confirmDelete(context, ref);
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: _OverflowAction.delete,
                child: Row(
                  children: [
                    Icon(Icons.delete_outline_rounded,
                        color: cs.error, size: 20),
                    const SizedBox(width: AppSpacing.sm),
                    Text('Delete', style: TextStyle(color: cs.error)),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: AppSpacing.screenPadding,
        children: [
          // ── 1. Hero pin header ─────────────────────────────────────────────
          AppHeroPin(
            heroImage: heroImageWidget,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    avatarWidget,
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            lead.name,
                            style: theme.textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (businessLine != null &&
                              businessLine.isNotEmpty) ...[
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              [
                                businessLine,
                                ?relContact,
                              ].join(' · '),
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: cs.onSurfaceVariant,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ] else if (relContact != null) ...[
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              relContact,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          ],
                          const SizedBox(height: AppSpacing.sm),
                          AppStatusPill(
                            status: status,
                            onTap: () async {
                              final newStatus =
                                  await AppStatusPickerSheet.show(
                                      context, status);
                              if (newStatus != null && newStatus != status) {
                                await ref
                                    .read(leadsRepositoryProvider)
                                    .updateLead(
                                      lead.id,
                                      status: Value(newStatus.dbValue),
                                    );
                                if (newStatus == LeadStatus.won ||
                                    newStatus == LeadStatus.lost) {
                                  await ref
                                      .read(reminderServiceProvider)
                                      .cancelForLead(lead.id);
                                  ref.invalidate(
                                      leadReminderProvider(lead.id));
                                }
                                ref.invalidate(leadDetailProvider(lead.id));
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),

                // ── Action row: Call / Remind / Edit (Stitch tonal hierarchy)
                phonesAsync.maybeWhen(
                  data: (phones) {
                    final primaryPhone = phones.isNotEmpty
                        ? phones.firstWhere((p) => p.isPrimary,
                            orElse: () => phones.first)
                        : null;

                    final callButton = FilledButton.icon(
                      icon: const Icon(Icons.call_rounded, size: 18),
                      label: const Text('Call'),
                      style: FilledButton.styleFrom(
                        shape: const StadiumBorder(),
                      ),
                      onPressed: primaryPhone != null
                          ? () => _launchCall(primaryPhone.e164)
                          : null,
                    );

                    final remindButton = FilledButton.tonalIcon(
                      icon: const Icon(Icons.notifications_active_rounded,
                          size: 18),
                      label: const Text('Remind'),
                      style: FilledButton.styleFrom(
                        shape: const StadiumBorder(),
                        backgroundColor: cs.secondaryContainer,
                        foregroundColor: cs.onSecondaryContainer,
                      ),
                      onPressed: () => _openReminderSheet(context, ref),
                    );

                    final editButton = FilledButton.tonalIcon(
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      label: const Text('Edit'),
                      style: FilledButton.styleFrom(
                        shape: const StadiumBorder(),
                        backgroundColor: cs.primaryContainer,
                        foregroundColor: cs.onPrimaryContainer,
                      ),
                      onPressed: () =>
                          context.push('/leads/${lead.id}/edit'),
                    );

                    return LayoutBuilder(
                      builder: (context, constraints) {
                        final textScale =
                            MediaQuery.textScalerOf(context).scale(1.0);
                        final isCompact = constraints.maxWidth < 360 ||
                            textScale > 1.25;

                        if (isCompact) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              SizedBox(height: 48, child: callButton),
                              const SizedBox(height: AppSpacing.sm),
                              Row(
                                children: [
                                  Expanded(
                                      child: SizedBox(
                                          height: 48,
                                          child: remindButton)),
                                  const SizedBox(width: AppSpacing.sm),
                                  Expanded(
                                      child: SizedBox(
                                          height: 48, child: editButton)),
                                ],
                              ),
                            ],
                          );
                        }

                        return Row(
                          children: [
                            Expanded(
                                flex: 2,
                                child: SizedBox(
                                    height: 48, child: callButton)),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                                child: SizedBox(
                                    height: 48, child: remindButton)),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                                child: SizedBox(
                                    height: 48, child: editButton)),
                          ],
                        );
                      },
                    );
                  },
                  orElse: () => const SizedBox.shrink(),
                ),
              ],
            ),
          ),

          // ── 2. Active reminder ─────────────────────────────────────────────
          reminderAsync.maybeWhen(
            data: (reminder) {
              if (reminder == null) return const SizedBox.shrink();
              final dateStr = DateDisplay.formatMs(
                reminder.dueAt,
                mode: settings.calendarDisplayMode,
                amharic: settings.language == 'am',
              );
              return Padding(
                padding: const EdgeInsets.only(top: AppSpacing.md),
                child: AppSectionCard(
                  child: Row(
                    children: [
                      Icon(Icons.event_available_rounded,
                          color: cs.secondary, size: 20),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Reminder',
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              dateStr,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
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
                      FilledButton.tonal(
                        onPressed: () => _openReminderSheet(context, ref),
                        style: FilledButton.styleFrom(
                          shape: const StadiumBorder(),
                          visualDensity: VisualDensity.compact,
                        ),
                        child: const Text('Reschedule'),
                      ),
                    ],
                  ),
                ),
              );
            },
            orElse: () => const SizedBox.shrink(),
          ),

          // ── 3. Notes ───────────────────────────────────────────────────────
          if (lead.notes != null && lead.notes!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.md),
              child: AppSectionCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Notes',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      lead.notes!,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),

          // ── 4. Phones ──────────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.md),
            child: AppSectionCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Phones',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  phonesAsync.when(
                    loading: () => const LinearProgressIndicator(),
                    error: (e, _) => Text('Failed to load phones: $e'),
                    data: (phones) {
                      if (phones.isEmpty) {
                        return SizedBox(
                          width: double.infinity,
                          child: Text(
                            'No phone numbers recorded',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        );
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
          ),

          // ── 5. Photos ──────────────────────────────────────────────────────
          imagesAsync.maybeWhen(
            data: (images) {
              if (images.isEmpty) return const SizedBox.shrink();
              return Padding(
                padding: const EdgeInsets.only(top: AppSpacing.md),
                child: AppSectionCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            'Photos',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            '${images.length} attached',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      SizedBox(
                        height: 100,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: images.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(width: AppSpacing.sm),
                          itemBuilder: (_, i) => GestureDetector(
                            onTap: () =>
                                _openImageViewer(context, images, i),
                            child: _ImageThumbnail(image: images[i]),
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

          // ── 6. Custom sections ─────────────────────────────────────────────
          sectionsAsync.maybeWhen(
            data: (sections) {
              if (sections.isEmpty) return const SizedBox.shrink();
              return Padding(
                padding: const EdgeInsets.only(top: AppSpacing.md),
                child: AppSectionCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Custom Sections',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      ...sections.map((s) {
                        return Padding(
                          padding:
                              const EdgeInsets.only(bottom: AppSpacing.md),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                s.title.isNotEmpty ? s.title : 'Section',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              Text(
                                s.body,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              );
            },
            orElse: () => const SizedBox.shrink(),
          ),

          // ── 7. Call history (device log preferred; CallEvents as fallback)
          _LeadCallHistorySection(
            leadId: lead.id,
            leadStatus: status,
            deviceCallsAsync: deviceCallsAsync,
            callsAsync: callsAsync,
            calendarMode: settings.calendarDisplayMode,
            amharic: settings.language == 'am',
          ),

          const SizedBox(height: AppSpacing.xxl),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Overflow menu actions
// ─────────────────────────────────────────────────────────────────────────────

enum _OverflowAction { delete }

// ─────────────────────────────────────────────────────────────────────────────
// _PhoneRow
// ─────────────────────────────────────────────────────────────────────────────

class _PhoneRow extends StatelessWidget {
  const _PhoneRow({required this.phone, required this.onCall});

  final LeadPhone phone;
  final VoidCallback onCall;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isPrimary = phone.isPrimary;

    // Solid primaryContainer + onPrimaryContainer keeps WCAG contrast in dark.
    final fg = isPrimary ? cs.onPrimaryContainer : cs.onSurface;
    final metaFg =
        isPrimary ? cs.onPrimaryContainer : cs.onSurfaceVariant;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Container(
        decoration: BoxDecoration(
          color: isPrimary ? cs.primaryContainer : null,
          borderRadius: AppRadii.borderLg,
        ),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          phone.e164,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: fg,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      if (isPrimary) ...[
                        const SizedBox(width: AppSpacing.xs),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.sm, vertical: 2),
                          decoration: BoxDecoration(
                            color: cs.surface,
                            borderRadius: AppRadii.borderPill,
                          ),
                          child: Text(
                            'Primary',
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: cs.onPrimaryContainer,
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
                        color: metaFg,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Material(
              color: isPrimary ? cs.primary : cs.surfaceContainerHighest,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: onCall,
                child: SizedBox(
                  width: 44,
                  height: 44,
                  child: Icon(
                    Icons.call_rounded,
                    size: 20,
                    color: isPrimary ? cs.onPrimary : cs.onSurface,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _LeadCallHistorySection — device call log + recording play
// ─────────────────────────────────────────────────────────────────────────────

class _LeadCallHistorySection extends ConsumerStatefulWidget {
  const _LeadCallHistorySection({
    required this.leadId,
    required this.leadStatus,
    required this.deviceCallsAsync,
    required this.callsAsync,
    required this.calendarMode,
    required this.amharic,
  });

  final String leadId;
  final LeadStatus leadStatus;
  final AsyncValue<List<CallLogEntry>> deviceCallsAsync;
  final AsyncValue<List<CallEvent>> callsAsync;
  final String calendarMode;
  final bool amharic;

  @override
  ConsumerState<_LeadCallHistorySection> createState() =>
      _LeadCallHistorySectionState();
}

class _LeadCallHistorySectionState
    extends ConsumerState<_LeadCallHistorySection> {
  static const _engine = RecordingMatchEngine();
  Map<int, RecordingFile> _recordingByTs = const {};
  List<RecordingFile> _files = const [];
  bool _matched = false;
  bool _attaching = false;

  @override
  void didUpdateWidget(covariant _LeadCallHistorySection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.deviceCallsAsync != widget.deviceCallsAsync) {
      _matched = false;
      _maybeMatchRecordings();
    }
  }

  @override
  void initState() {
    super.initState();
    _maybeMatchRecordings();
  }

  Future<void> _maybeMatchRecordings() async {
    final entries = widget.deviceCallsAsync.asData?.value;
    if (entries == null || entries.isEmpty || _matched) return;
    _matched = true;
    try {
      // Prefer locked copies already attached in DB (batched).
      final callEvents = ref.read(callEventsRepositoryProvider);
      final map = <int, RecordingFile>{};
      try {
        final eventsByKey = await callEvents.findByLeadAndStartedAts([
          for (final e in entries)
            (leadId: widget.leadId, startedAtMs: e.timestampMs),
        ]);
        final recordingsByEvent = await callEvents.getRecordingsForCalls(
          eventsByKey.values.map((ev) => ev.id),
        );
        for (final e in entries) {
          final event = eventsByKey['${widget.leadId}|${e.timestampMs}'];
          if (event == null) continue;
          final attached = recordingsByEvent[event.id] ?? const [];
          final r = LeadRecordingArchiveService.preferLocked(attached);
          if (r == null) continue;
          map[e.timestampMs] = RecordingFile(
            uri: r.uri,
            displayName: r.displayName,
            durationMs: r.durationMs,
            sizeBytes: r.sizeBytes,
            lastModifiedMs: e.timestampMs,
          );
        }
      } catch (_) {}

      final oldest =
          entries.map((e) => e.timestampMs).reduce((a, b) => a < b ? a : b);
      final files =
          await RecordingFilesApiClient().getRecordingsSince(oldest);
      final archive = ref.read(leadRecordingArchiveServiceProvider);
      if (files.isNotEmpty) {
        final unmatched =
            entries.where((e) => !map.containsKey(e.timestampMs)).toList();
        final rematched = _engine.matchRemainingCalls(
          entries: unmatched,
          files: files,
          usedUris: map.values.map((f) => f.uri).toSet(),
          minScore: 0.50,
        );
        for (final e in unmatched) {
          final file = rematched[e.timestampMs];
          if (file == null) continue;
          map[e.timestampMs] = file;
          try {
            await archive.archiveMatchedFile(
              leadId: widget.leadId,
              e164: e.e164,
              callType: e.callType,
              startedAtMs: e.timestampMs,
              durationSec: e.durationSec,
              file: file,
            );
          } catch (_) {}
        }
      }

      if (!mounted) return;
      setState(() {
        _recordingByTs = map;
        _files = files;
      });
    } catch (_) {
      // Audio / folder optional.
    }
  }

  Future<void> _attachFor(CallLogEntry entry) async {
    if (_attaching) return;
    final entries = widget.deviceCallsAsync.asData?.value;
    if (entries == null || entries.isEmpty) return;
    setState(() => _attaching = true);
    try {
      final oldest =
          entries.map((e) => e.timestampMs).reduce((a, b) => a < b ? a : b);
      final files = _files.isNotEmpty
          ? _files
          : await RecordingFilesApiClient().getRecordingsSince(oldest);
      if (!mounted) return;

      final selected = await pickRecordingForCall(
        context,
        sinceMs: oldest,
        excludeUris: _recordingByTs.values.map((f) => f.uri).toSet(),
      );
      if (selected == null || !mounted) return;

      final archive = ref.read(leadRecordingArchiveServiceProvider);
      final next = await archive.attachAndRematch(
        phoneCalls: entries,
        targetStartedAtMs: entry.timestampMs,
        selected: selected,
        allFiles: files,
        alreadyMatched: _recordingByTs,
        leadId: widget.leadId,
      );
      if (!mounted) return;
      setState(() {
        _files = files;
        _recordingByTs = next;
      });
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final device = widget.deviceCallsAsync.asData?.value;
    final events = widget.callsAsync.asData?.value;

    if (device != null && device.isNotEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: AppSpacing.md),
        child: AppSectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Call History',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              ...device.take(20).map((entry) {
                final dateStr = DateDisplay.formatMs(
                  entry.timestampMs,
                  mode: widget.calendarMode,
                  amharic: widget.amharic,
                );
                return _DeviceCallHistoryRow(
                  entry: entry,
                  dateStr: dateStr,
                  leadStatus: widget.leadStatus,
                  recording: _recordingByTs[entry.timestampMs],
                  attaching: _attaching,
                  onAttach: () => _attachFor(entry),
                );
              }),
            ],
          ),
        ),
      );
    }

    if (events != null && events.isNotEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: AppSpacing.md),
        child: AppSectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Call History',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              ...events.take(10).map((call) {
                final dateStr = DateDisplay.formatMs(
                  call.startedAt,
                  mode: widget.calendarMode,
                  amharic: widget.amharic,
                );
                return _CallHistoryRow(
                  call: call,
                  dateStr: dateStr,
                  leadStatus: widget.leadStatus,
                );
              }),
            ],
          ),
        ),
      );
    }

    return const SizedBox.shrink();
  }
}

class _DeviceCallHistoryRow extends StatelessWidget {
  const _DeviceCallHistoryRow({
    required this.entry,
    required this.dateStr,
    required this.leadStatus,
    this.recording,
    this.attaching = false,
    this.onAttach,
  });

  final CallLogEntry entry;
  final String dateStr;
  final LeadStatus leadStatus;
  final RecordingFile? recording;
  final bool attaching;
  final VoidCallback? onAttach;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isMissed = entry.callType == 'MISSED';
    final isOutgoing = entry.callType == 'OUTGOING';
    final directionIcon = isOutgoing
        ? Icons.call_made_rounded
        : (isMissed ? Icons.call_missed_rounded : Icons.call_received_rounded);
    final iconColor =
        isMissed ? cs.error : (isOutgoing ? cs.primary : cs.secondary);
    final durationText = entry.durationSec > 0
        ? '${entry.durationSec ~/ 60 > 0 ? '${entry.durationSec ~/ 60}m ' : ''}${entry.durationSec % 60}s'
        : 'Missed';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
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
                            entry.e164,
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
              if (recording != null)
                RecordingPlayIconButton(
                  uri: recording!.uri,
                  tooltip: LeadRecordingArchiveService.isLockedUri(
                          recording!.uri)
                      ? 'Play (saved in Kiko)'
                      : 'Play (on device)',
                )
              else if (onAttach != null &&
                  callSupportsRecordingAttach(
                      entry.callType, entry.durationSec))
                attaching
                    ? const SizedBox(
                        width: 40,
                        height: 40,
                        child: Padding(
                          padding: EdgeInsets.all(10),
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    : AttachRecordingButton(onPressed: onAttach!),
            ],
          ),
          if (recording != null) InCardRecordingProgress(uri: recording!.uri),
          const Divider(height: AppSpacing.lg),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _CallHistoryRow
// ─────────────────────────────────────────────────────────────────────────────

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
    final recordingsAsync = ref.watch(callRecordingsProvider(call.id));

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

          // Linked recording — in-app player
          recordingsAsync.when(
            loading: () => const SizedBox.shrink(),
            error: (_, _) => const SizedBox.shrink(),
            data: (recordings) {
              final rec =
                  LeadRecordingArchiveService.preferLocked(recordings);
              if (rec == null) return const SizedBox.shrink();
              return Padding(
                padding:
                    const EdgeInsets.only(top: AppSpacing.xs, left: 44),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        RecordingPlayIconButton(uri: rec.uri),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Text(
                            rec.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    InCardRecordingProgress(uri: rec.uri),
                  ],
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

// ─────────────────────────────────────────────────────────────────────────────
// _ImageThumbnail
// ─────────────────────────────────────────────────────────────────────────────

class _ImageThumbnail extends StatelessWidget {
  const _ImageThumbnail({required this.image});

  final LeadImage image;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final file = File(image.filePath);

    return ClipRRect(
      borderRadius: AppRadii.borderMd,
      child: file.existsSync()
          ? Image.file(
              file,
              width: 100,
              height: 100,
              fit: BoxFit.cover,
              cacheWidth: 200,
            )
          : Container(
              width: 100,
              height: 100,
              color: cs.surfaceContainerHigh,
              child: const Icon(Icons.image_outlined),
            ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _FullScreenImageViewer — unchanged from previous version
// ─────────────────────────────────────────────────────────────────────────────

class _FullScreenImageViewer extends StatefulWidget {
  const _FullScreenImageViewer({
    required this.images,
    required this.initialIndex,
  });

  final List<LeadImage> images;
  final int initialIndex;

  @override
  State<_FullScreenImageViewer> createState() =>
      _FullScreenImageViewerState();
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
              child: file.existsSync()
                  ? Image.file(file)
                  : const Icon(
                      Icons.broken_image_rounded,
                      color: Colors.white54,
                      size: 64,
                    ),
            ),
          );
        },
      ),
    );
  }
}
