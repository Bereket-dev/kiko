import 'dart:io';

import 'package:drift/drift.dart' hide Column;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/providers.dart';
import '../../core/db/database.dart';
import '../../core/db/leads_repository.dart';
import '../../core/models/lead_status.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/widgets/app_bottom_sheet.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_content_container.dart';
import '../../core/widgets/app_empty_state.dart';
import '../../core/widgets/app_error_state.dart';
import '../../core/widgets/app_status_pill.dart';
import '../../l10n/app_localizations.dart';
import '../search/lead_filter.dart';
import '../search/lead_filter_sheet.dart';
import 'leads_list_controller.dart';

// ─────────────────────────────────────────────────────────────────────────────
// LeadsListScreen
// ─────────────────────────────────────────────────────────────────────────────

class LeadsListScreen extends ConsumerStatefulWidget {
  const LeadsListScreen({super.key});

  @override
  ConsumerState<LeadsListScreen> createState() => _LeadsListScreenState();
}

class _LeadsListScreenState extends ConsumerState<LeadsListScreen> {
  final TextEditingController _searchController = TextEditingController();
  late final LeadsListController _controller;
  String _searchQuery = '';
  LeadStatus? _selectedStatusFilter;
  String? _selectedBusinessType;
  LeadFilter _advancedFilter = LeadFilter.empty;

  @override
  void initState() {
    super.initState();
    _controller = LeadsListController(
      leadsRepo: ref.read(leadsRepositoryProvider),
      lookupIndexService: ref.read(lookupIndexServiceProvider),
    );
    _controller.addListener(_onControllerChanged);
  }

  void _onControllerChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerChanged);
    _controller.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) =>
      setState(() => _searchQuery = value.trim());

  void _clearSearchAndFilters() {
    _searchController.clear();
    setState(() {
      _searchQuery = '';
      _selectedStatusFilter = null;
      _selectedBusinessType = null;
      _advancedFilter = LeadFilter.empty;
    });
  }

  Future<void> _openAdvancedFilterSheet() async {
    final result = await LeadFilterSheet.show(context, _advancedFilter);
    if (result != null) setState(() => _advancedFilter = result);
  }

  void _showAddLeadOptions() {
    AppBottomSheet.show<void>(
      context: context,
      builder: (ctx) => AppBottomSheet(
        title: 'New Lead',
        subtitle: 'Choose how to add a contact',
        scrollable: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _AddOptionTile(
              icon: Icons.person_add_rounded,
              title: 'Add Manually',
              subtitle: 'Type name, phones, and notes',
              onTap: () {
                Navigator.of(ctx).pop();
                context.push('/leads/add');
              },
            ),
            const SizedBox(height: AppSpacing.xs),
            _AddOptionTile(
              icon: Icons.content_paste_rounded,
              title: 'Paste from Clipboard',
              subtitle: 'Auto-extract name, phone, and text',
              onTap: () {
                Navigator.of(ctx).pop();
                context.push('/leads/paste');
              },
            ),
            const SizedBox(height: AppSpacing.xs),
            _AddOptionTile(
              icon: Icons.upload_file_rounded,
              title: 'Import from File',
              subtitle: 'Import CSV or Excel spreadsheets',
              onTap: () {
                Navigator.of(ctx).pop();
                context.push('/import');
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final leadsAsync = ref.watch(watchLeadsProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          l10n?.appTitle ?? 'Kiko',
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
            color: cs.primary,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.upload_file_rounded),
            tooltip: l10n?.importLeads ?? 'Import Leads',
            onPressed: () => context.push('/import'),
          ),
          IconButton(
            icon: const Icon(Icons.download_rounded),
            tooltip: l10n?.exportLeads ?? 'Export Leads',
            onPressed: () => context.push('/export'),
          ),
        ],
      ),
      body: AppContentContainer(
        child: leadsAsync.when(
          loading: () => const _SkeletonList(),
          error: (err, _) => AppErrorState(
            error: err,
            onRetry: () => ref.invalidate(watchLeadsProvider),
          ),
          data: (allLeads) {
            final businessTypes = allLeads
                .map((l) => l.businessType?.trim())
                .where((b) => b != null && b.isNotEmpty)
                .cast<String>()
                .toSet()
                .toList()
              ..sort();

            final hasAnyFilter = _searchQuery.isNotEmpty ||
                _selectedStatusFilter != null ||
                _selectedBusinessType != null ||
                _advancedFilter.hasActiveFilters;

            final combinedFilter = _advancedFilter.copyWith(
              keyword: _searchQuery,
              statuses: _selectedStatusFilter != null
                  ? {_selectedStatusFilter!}
                  : _advancedFilter.statuses,
            );

            Widget buildList(List<Lead> leads) {
              final visible = leads
                  .where((l) => !_controller.isPendingDelete(l.id))
                  .toList();

              if (visible.isEmpty) {
                return allLeads.isEmpty
                    ? _PinboardEmptyState(
                        onAddLead: () => context.push('/leads/add'),
                        onPasteLead: () => context.push('/leads/paste'),
                      )
                    : AppEmptyState(
                        icon: Icons.search_off_rounded,
                        title: 'No matching leads',
                        message:
                            'Try different search terms or clear filters.',
                        primaryActionLabel: 'Clear filters',
                        onPrimaryAction: _clearSearchAndFilters,
                      );
              }

              final ids = visible.map((l) => l.id).toList();
              // TODO(F8): stabilize the key — a new List<String> is allocated
              // on every rebuild, so Riverpod treats each rebuild as a new
              // family argument and may refetch unnecessarily. Fix: derive the
              // key as a sorted, joined id string or use a dedicated notifier.
              final extrasAsync = ref.watch(leadListExtrasProvider(ids));

              return RefreshIndicator(
                onRefresh: () async => ref.invalidate(watchLeadsProvider),
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg, AppSpacing.xs, AppSpacing.lg, 96),
                  itemCount: visible.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(height: AppSpacing.pinCardGap),
                  itemBuilder: (context, i) {
                    final lead = visible[i];
                    final extras = extrasAsync.whenOrNull(
                              data: (m) => m[lead.id],
                            ) ??
                        LeadListExtras.empty;
                    return _SwipeableLeadCard(
                      lead: lead,
                      extras: extras,
                      controller: _controller,
                    );
                  },
                ),
              );
            }

            return Column(
              children: [
                // ── Search bar ─────────────────────────────────────────────
                Padding(
                  padding: const EdgeInsets.fromLTRB(AppSpacing.lg,
                      AppSpacing.xs, AppSpacing.lg, AppSpacing.xs),
                  child: Container(
                    decoration: BoxDecoration(
                      color: cs.surfaceContainerHigh,
                      borderRadius: AppRadii.borderPill,
                      border: Border.all(
                          color: cs.outlineVariant.withValues(alpha: 0.5),
                          width: 1),
                    ),
                    padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md),
                    child: Row(
                      children: [
                        Icon(Icons.search_rounded,
                            color: cs.onSurfaceVariant),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: TextField(
                            controller: _searchController,
                            onChanged: _onSearchChanged,
                            textInputAction: TextInputAction.search,
                            decoration: InputDecoration(
                              hintText: l10n?.search != null
                                  ? '${l10n!.search}…'
                                  : 'Search leads…',
                              hintStyle: theme.textTheme.bodyMedium
                                  ?.copyWith(color: cs.outline),
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              filled: false,
                              contentPadding: const EdgeInsets.symmetric(
                                  vertical: AppSpacing.md),
                            ),
                          ),
                        ),
                        if (_searchQuery.isNotEmpty)
                          IconButton(
                            icon: const Icon(Icons.clear_rounded, size: 20),
                            tooltip: 'Clear search',
                            onPressed: () {
                              _searchController.clear();
                              _onSearchChanged('');
                            },
                          ),
                        IconButton(
                          icon: Badge(
                            isLabelVisible:
                                _advancedFilter.hasActiveFilters,
                            label: Text(
                              _advancedFilter.statuses.length.toString(),
                              style: const TextStyle(fontSize: 10),
                            ),
                            child: Icon(
                              Icons.tune_rounded,
                              color: _advancedFilter.hasActiveFilters
                                  ? cs.primary
                                  : cs.onSurfaceVariant,
                            ),
                          ),
                          tooltip: 'Filter leads',
                          onPressed: _openAdvancedFilterSheet,
                        ),
                      ],
                    ),
                  ),
                ),

                // ── Filter chips ───────────────────────────────────────────
                SizedBox(
                  height: 48,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.lg),
                    children: [
                      Padding(
                        padding:
                            const EdgeInsets.only(right: AppSpacing.sm),
                        child: FilterChip(
                          selected: _selectedStatusFilter == null,
                          label: Text('All (${allLeads.length})'),
                          onSelected: (_) => setState(
                              () => _selectedStatusFilter = null),
                        ),
                      ),
                      ...LeadStatus.values.map((status) {
                        final count = allLeads
                            .where((l) =>
                                LeadStatus.fromDb(l.status) == status)
                            .length;
                        return Padding(
                          padding: const EdgeInsets.only(
                              right: AppSpacing.sm),
                          child: FilterChip(
                            selected: _selectedStatusFilter == status,
                            label: Text('${status.label} ($count)'),
                            onSelected: (selected) => setState(() =>
                                _selectedStatusFilter =
                                    selected ? status : null),
                          ),
                        );
                      }),
                      ...businessTypes.map((biz) {
                        final selected = _selectedBusinessType == biz;
                        return Padding(
                          padding: const EdgeInsets.only(
                              right: AppSpacing.sm),
                          child: FilterChip(
                            selected: selected,
                            avatar: const Icon(
                                Icons.business_outlined,
                                size: 16),
                            label: Text(biz),
                            onSelected: (v) => setState(() =>
                                _selectedBusinessType = v ? biz : null),
                          ),
                        );
                      }),
                      if (hasAnyFilter)
                        Padding(
                          padding: const EdgeInsets.only(
                              right: AppSpacing.sm),
                          child: ActionChip(
                            avatar: const Icon(
                                Icons.filter_alt_off_rounded,
                                size: 16),
                            label: const Text('Clear All'),
                            onPressed: _clearSearchAndFilters,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),

                // ── Lead list ──────────────────────────────────────────────
                Expanded(
                  child: !hasAnyFilter
                      ? buildList(
                          _advancedFilter.includeArchived
                              ? allLeads
                              : allLeads
                                  .where((l) => !l.archived)
                                  .toList(),
                        )
                      : FutureBuilder<List<Lead>>(
                          future: ref
                              .read(leadsRepositoryProvider)
                              .queryLeads(combinedFilter),
                          builder: (context, snapshot) {
                            if (snapshot.connectionState ==
                                    ConnectionState.waiting &&
                                !snapshot.hasData) {
                              return const _SkeletonList();
                            }
                            var results = snapshot.data ?? [];
                            if (_selectedBusinessType != null) {
                              results = results
                                  .where((l) =>
                                      l.businessType ==
                                      _selectedBusinessType)
                                  .toList();
                            }
                            return buildList(results);
                          },
                        ),
                ),
              ],
            );
          },
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab_add_lead',
        onPressed: _showAddLeadOptions,
        tooltip: 'Add or paste lead',
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add / Paste'),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _AddOptionTile
// ─────────────────────────────────────────────────────────────────────────────

class _AddOptionTile extends StatelessWidget {
  const _AddOptionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ListTile(
      leading: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: cs.primaryContainer,
          borderRadius: AppRadii.borderMd,
        ),
        child: Icon(icon, color: cs.onPrimaryContainer),
      ),
      title: Text(title,
          style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(subtitle),
      onTap: onTap,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _PinboardEmptyState — first-run board with ghost pin illustration
// ─────────────────────────────────────────────────────────────────────────────

class _PinboardEmptyState extends StatelessWidget {
  const _PinboardEmptyState({
    required this.onAddLead,
    required this.onPasteLead,
  });

  final VoidCallback onAddLead;
  final VoidCallback onPasteLead;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final boardColor = isDark
        ? AppPinboardColors.boardDark
        : AppPinboardColors.boardLight;
    final pinColor =
        isDark ? AppPinboardColors.pinDark : AppPinboardColors.pinLight;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Ghost pin-board illustration
            SizedBox(
              width: 180,
              height: 110,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Positioned(
                    top: 18,
                    right: 0,
                    child: _GhostPin(
                        width: 140, height: 68, color: boardColor),
                  ),
                  Positioned(
                    top: 10,
                    left: 8,
                    child: _GhostPin(
                        width: 150, height: 68, color: pinColor),
                  ),
                  Positioned(
                    top: 0,
                    left: 0,
                    child: _GhostPin(
                      width: 160,
                      height: 72,
                      color: cs.primaryContainer,
                      child: Center(
                        child: Icon(
                          Icons.people_outline_rounded,
                          size: 32,
                          color: cs.onPrimaryContainer,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            Text(
              'Your board is empty',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
                color: cs.onSurface,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 300),
              child: Text(
                'Pin your first lead — type it in or paste contact info straight from your clipboard.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: cs.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: AppSpacing.md,
              runSpacing: AppSpacing.sm,
              children: [
                FilledButton.icon(
                  onPressed: onPasteLead,
                  icon: const Icon(Icons.content_paste_rounded),
                  label: const Text('Paste Lead'),
                ),
                OutlinedButton.icon(
                  onPressed: onAddLead,
                  icon: const Icon(Icons.person_add_rounded),
                  label: const Text('Add Manually'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _GhostPin extends StatelessWidget {
  const _GhostPin({
    required this.width,
    required this.height,
    required this.color,
    this.child,
  });

  final double width;
  final double height;
  final Color color;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: color,
        borderRadius: AppRadii.pinCard,
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF000000).withValues(alpha: 0.06),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: child,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _SkeletonList — 4 animated skeleton pin cards while loading
// ─────────────────────────────────────────────────────────────────────────────

class _SkeletonList extends StatelessWidget {
  const _SkeletonList();

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg, AppSpacing.xs, AppSpacing.lg, 96),
      itemCount: 4,
      separatorBuilder: (_, _) =>
          const SizedBox(height: AppSpacing.pinCardGap),
      itemBuilder: (_, _) => const _SkeletonPinCard(),
    );
  }
}

class _SkeletonPinCard extends StatefulWidget {
  const _SkeletonPinCard();

  @override
  State<_SkeletonPinCard> createState() => _SkeletonPinCardState();
}

class _SkeletonPinCardState extends State<_SkeletonPinCard>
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

        return AppPinCard(
          enablePressScale: false,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Avatar bone
              Container(
                width: AppSpacing.pinAvatarMd,
                height: AppSpacing.pinAvatarMd,
                decoration:
                    BoxDecoration(color: shimmer, shape: BoxShape.circle),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                            flex: 3,
                            child: _Bone(height: 14, color: shimmer)),
                        const SizedBox(width: AppSpacing.sm),
                        _Bone(
                            width: 60,
                            height: 22,
                            color: shimmer,
                            radius: AppRadii.borderPill),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    _Bone(width: 100, height: 11, color: shimmer),
                    const SizedBox(height: AppSpacing.sm),
                    _Bone(width: 130, height: 11, color: shimmer),
                    const SizedBox(height: AppSpacing.xs),
                    _Bone(width: 90, height: 10, color: shimmer),
                  ],
                ),
              ),
            ],
          ),
        );
      },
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
// Avatar helpers
// ─────────────────────────────────────────────────────────────────────────────

const _kAvatarPairs = <(Color, Color)>[
  (Color(0xFFD8EFDF), Color(0xFF1B4332)),
  (Color(0xFFFAE0D6), Color(0xFF6B2D14)),
  (Color(0xFFE3F2FD), Color(0xFF0D47A1)),
  (Color(0xFFF3E5F5), Color(0xFF4A148C)),
  (Color(0xFFE0F2F1), Color(0xFF00695C)),
  (Color(0xFFFFF8E1), Color(0xFF795548)),
  (Color(0xFFECE8E3), Color(0xFF3E2723)),
  (Color(0xFFE8F5E9), Color(0xFF1B5E20)),
];

(Color, Color) _avatarColors(String name) {
  if (name.isEmpty) return _kAvatarPairs[0];
  final idx =
      name.codeUnits.fold(0, (sum, c) => sum + c) % _kAvatarPairs.length;
  return _kAvatarPairs[idx];
}

String _initials(String name) {
  final parts = name.trim().split(RegExp(r'\s+'));
  if (parts.isEmpty || parts.first.isEmpty) return '?';
  if (parts.length == 1) return parts.first[0].toUpperCase();
  return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
}

String? _relativeContact(int? ms) {
  if (ms == null) return null;
  final diff = DateTime.now()
      .difference(DateTime.fromMillisecondsSinceEpoch(ms));
  if (diff.inSeconds < 60) return 'Just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  if (diff.inHours < 24) return '${diff.inHours}h ago';
  if (diff.inDays == 1) return 'Yesterday';
  if (diff.inDays < 7) return '${diff.inDays}d ago';
  if (diff.inDays < 30) return '${(diff.inDays / 7).floor()}w ago';
  if (diff.inDays < 365) return '${(diff.inDays / 30).floor()}mo ago';
  return '${(diff.inDays / 365).floor()}y ago';
}

// ─────────────────────────────────────────────────────────────────────────────
// _LeadAvatar — photo if file exists, initials otherwise
// ─────────────────────────────────────────────────────────────────────────────

class _LeadAvatar extends StatelessWidget {
  const _LeadAvatar({
    required this.name,
    required this.imagePath,
  });

  final String name;
  final String? imagePath;
  static const double size = AppSpacing.pinAvatarMd;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = _avatarColors(name);

    if (imagePath != null) {
      final file = File(imagePath!);
      if (file.existsSync()) {
        return ClipOval(
          child: Image.file(
            file,
            width: size,
            height: size,
            fit: BoxFit.cover,
            errorBuilder: (context, error, _) =>
                _InitialsCircle(name: name, size: size, bg: bg, fg: fg),
          ),
        );
      }
    }

    return _InitialsCircle(name: name, size: size, bg: bg, fg: fg);
  }
}

class _InitialsCircle extends StatelessWidget {
  const _InitialsCircle({
    required this.name,
    required this.size,
    required this.bg,
    required this.fg,
  });

  final String name;
  final double size;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
      alignment: Alignment.center,
      child: Text(
        _initials(name),
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: fg,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
            ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _SwipeableLeadCard
//
// Key changes from previous version:
//   • Accepts LeadListExtras (batched) — no per-row leadPhonesProvider watch
//   • Photo avatar via _LeadAvatar
//   • PopupMenuButton removed — long-press sheet covers all actions
// ─────────────────────────────────────────────────────────────────────────────

class _SwipeableLeadCard extends ConsumerWidget {
  const _SwipeableLeadCard({
    required this.lead,
    required this.extras,
    required this.controller,
  });

  final Lead lead;
  final LeadListExtras extras;
  final LeadsListController controller;

  Future<void> _callLead(BuildContext context, WidgetRef ref) async {
    final phone = extras.primaryPhone;
    if (phone != null) {
      final uri = Uri(scheme: 'tel', path: phone);
      if (await canLaunchUrl(uri)) await launchUrl(uri);
    } else if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('No phone number recorded for this lead')),
      );
    }
  }

  Future<void> _changeStatus(BuildContext context, WidgetRef ref) async {
    final current = LeadStatus.fromDb(lead.status);
    final next = await AppStatusPickerSheet.show(context, current);
    if (next != null && next != current && context.mounted) {
      await ref.read(leadsRepositoryProvider).updateLead(
            lead.id,
            status: Value(next.dbValue),
          );
    }
  }

  Future<void> _confirmAndDelete(
      BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Lead?'),
        content: Text(
          'Delete "${lead.name}"?\n\nThis permanently removes call history, '
          'images, reminders, and recording links.',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: Theme.of(ctx).colorScheme.error),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      await controller.startDelete(
        lead,
        scaffoldMessenger: ScaffoldMessenger.of(context),
        actionTextColor: Theme.of(context).colorScheme.primary,
      );
    }
  }

  void _showContextSheet(BuildContext context, WidgetRef ref) {
    final status = LeadStatus.fromDb(lead.status);
    final cs = Theme.of(context).colorScheme;
    AppBottomSheet.show<void>(
      context: context,
      builder: (ctx) => AppBottomSheet(
        title: lead.name,
        subtitle: lead.businessType ?? status.label,
        scrollable: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(Icons.call_rounded, color: cs.primary),
              title: const Text('Call'),
              subtitle: Text(extras.primaryPhone ?? 'No number saved'),
              onTap: () {
                Navigator.of(ctx).pop();
                _callLead(context, ref);
              },
            ),
            ListTile(
              leading:
                  Icon(Icons.swap_horiz_rounded, color: cs.secondary),
              title: const Text('Change status'),
              subtitle: Text('Current: ${status.label}'),
              onTap: () {
                Navigator.of(ctx).pop();
                _changeStatus(context, ref);
              },
            ),
            ListTile(
              leading:
                  Icon(Icons.delete_outline_rounded, color: cs.error),
              title:
                  Text('Delete', style: TextStyle(color: cs.error)),
              subtitle: const Text('Removes lead with undo option'),
              onTap: () {
                Navigator.of(ctx).pop();
                _confirmAndDelete(context, ref);
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = LeadStatus.fromDb(lead.status);
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final contactLabel = _relativeContact(lead.lastContactAt);

    return Dismissible(
      key: ValueKey('lead_${lead.id}'),
      direction: DismissDirection.horizontal,
      confirmDismiss: (direction) async {
        if (direction == DismissDirection.startToEnd) {
          await _callLead(context, ref);
          return false;
        }
        return true;
      },
      onDismissed: (direction) {
        if (direction == DismissDirection.endToStart) {
          controller.startDelete(
            lead,
            scaffoldMessenger: ScaffoldMessenger.of(context),
            actionTextColor: cs.primary,
          );
        }
      },
      background: Container(
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
        decoration: BoxDecoration(
          color: cs.primaryContainer,
          borderRadius: AppRadii.pinCard,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.call_rounded, color: cs.onPrimaryContainer),
            const SizedBox(width: AppSpacing.sm),
            Text('Call',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: cs.onPrimaryContainer,
                  fontWeight: FontWeight.w700,
                )),
          ],
        ),
      ),
      secondaryBackground: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
        decoration: BoxDecoration(
          color: cs.errorContainer,
          borderRadius: AppRadii.pinCard,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Text('Delete',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: cs.onErrorContainer,
                  fontWeight: FontWeight.w700,
                )),
            const SizedBox(width: AppSpacing.sm),
            Icon(Icons.delete_outline_rounded,
                color: cs.onErrorContainer),
          ],
        ),
      ),
      child: AppPinCard(
        onTap: () => context.push('/leads/${lead.id}'),
        onLongPress: () => _showContextSheet(context, ref),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.md,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Avatar ────────────────────────────────────────────────────
            _LeadAvatar(
              name: lead.name,
              imagePath: extras.firstImagePath,
            ),
            const SizedBox(width: AppSpacing.md),

            // ── Content ───────────────────────────────────────────────────
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Name + tappable status pill (no PopupMenuButton)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Text(
                          lead.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Semantics(
                        button: true,
                        label: 'Status: ${status.label}. Tap to change',
                        child: AppStatusPill(
                          status: status,
                          compact: true,
                          onTap: () => _changeStatus(context, ref),
                        ),
                      ),
                    ],
                  ),

                  // Business type
                  if (lead.businessType != null &&
                      lead.businessType!.trim().isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      lead.businessType!.trim(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: cs.onSurfaceVariant),
                    ),
                  ],

                  const SizedBox(height: AppSpacing.xs),

                  // Primary phone + extra badge
                  if (extras.primaryPhone != null)
                    Row(
                      children: [
                        Icon(Icons.phone_outlined,
                            size: 13, color: cs.onSurfaceVariant),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            extras.primaryPhone!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: cs.onSurface,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        if (extras.extraPhoneCount > 0) ...[
                          const SizedBox(width: AppSpacing.xs),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 5, vertical: 1),
                            decoration: BoxDecoration(
                              color: cs.surfaceContainerHighest,
                              borderRadius: AppRadii.borderPill,
                            ),
                            child: Text(
                              '+${extras.extraPhoneCount}',
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),

                  // Last-contact time + notes preview
                  if (contactLabel != null ||
                      (lead.notes != null &&
                          lead.notes!.trim().isNotEmpty)) ...[
                    const SizedBox(height: AppSpacing.xs),
                    Row(
                      children: [
                        if (contactLabel != null) ...[
                          Icon(Icons.access_time_rounded,
                              size: 12, color: cs.outline),
                          const SizedBox(width: 3),
                          Text(
                            contactLabel,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: cs.outline,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                        if (contactLabel != null &&
                            lead.notes != null &&
                            lead.notes!.trim().isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.xs),
                            child: Text('·',
                                style: TextStyle(color: cs.outline)),
                          ),
                        if (lead.notes != null &&
                            lead.notes!.trim().isNotEmpty)
                          Expanded(
                            child: Text(
                              lead.notes!.trim(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall
                                  ?.copyWith(color: cs.outline),
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
