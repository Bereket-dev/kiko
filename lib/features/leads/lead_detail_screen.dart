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
import '../../core/widgets/lead_avatar.dart';
import '../../core/widgets/relative_time_label.dart';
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

          // ── 7. Call history ────────────────────────────────────────────────
          callsAsync.maybeWhen(
            data: (calls) {
              if (calls.isEmpty) return const SizedBox.shrink();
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
                padding:
                    const EdgeInsets.only(top: AppSpacing.xs, left: 44),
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

// ─────────────────────────────────────────────────────────────────────────────
// _ExpandableRecordingPlayer — unchanged from previous version
// ─────────────────────────────────────────────────────────────────────────────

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
    final totalSec = widget.recording.durationMs > 0
        ? widget.recording.durationMs ~/ 1000
        : 90;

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
          // Compact player row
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
                      setState(() => _isPlaying = !_isPlaying);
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
                    tooltip:
                        _expanded ? 'Collapse player' : 'Expand player',
                    onPressed: () =>
                        setState(() => _expanded = !_expanded),
                  ),
                ],
              );
            },
          ),

          // Expanded: seek slider + speed controls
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
                onChanged: (val) => setState(() => _positionSec = val),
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
