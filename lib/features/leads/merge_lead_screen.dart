import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../core/db/database.dart';
import '../../core/models/lead_status.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/widgets/adaptive_merge_row.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_content_container.dart';
import '../../core/widgets/app_status_pill.dart';
import '../../l10n/app_localizations.dart';
import 'lead_draft.dart';

// ─────────────────────────────────────────────────────────────────────────────
// MergeLeadScreen
// ─────────────────────────────────────────────────────────────────────────────
//
// Spec requirement (Phase 5):
// - AdaptiveMergeRow (stacked on narrow screens or large text).
// - Quick actions at top in a Wrap: Keep existing, Replace with new, Merge all.
// - Groups: Name, Company, Business type, Status, Phones (checkbox list with
//   Existing/New badge), Sections (cards with badges, keep toggle, inline edit,
//   move up/down, merge two, add section).
// - "Result preview" card showing the merged lead as it will be saved, updating live.
// - Selected choices shown with filled container plus check icon, not by color alone.
// - Sticky bottom bar "Save merged lead" with short summary ("3 phones, 4 sections").
// - Retains existing undo snackbar behavior.
// ─────────────────────────────────────────────────────────────────────────────

class MergeLeadScreen extends ConsumerStatefulWidget {
  const MergeLeadScreen({
    super.key,
    required this.targetLead,
    required this.existingPhones,
    required this.existingSections,
    required this.draft,
    required this.draftPhones,
    required this.draftSections,
  });

  final Lead targetLead;
  final List<LeadPhone> existingPhones;
  final List<LeadSection> existingSections;
  final LeadDraft draft;
  final List<({String e164, String? label, bool isPrimary})> draftPhones;
  final List<({String title, String body})> draftSections;

  @override
  ConsumerState<MergeLeadScreen> createState() => _MergeLeadScreenState();
}

class _MergeLeadScreenState extends ConsumerState<MergeLeadScreen> {
  // Field pickers (true = use draft; false = keep existing)
  bool _useDraftName = false;
  bool _useDraftBusinessType = false;
  bool _useDraftStatus = false;
  bool _useDraftNotes = false;

  // Phone union: Set of e164s the user wants to keep
  late Set<String> _keepPhones;

  // Merged sections list (each entry has title, body, keep flag, source)
  late List<_MergedSection> _mergedSections;

  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _initPhones();
    _initSections();
  }

  void _initPhones() {
    final all = <String>{};
    for (final p in widget.existingPhones) {
      all.add(p.e164);
    }
    for (final p in widget.draftPhones) {
      all.add(p.e164);
    }
    _keepPhones = all;
  }

  void _initSections() {
    final sections = <_MergedSection>[];

    for (final s in widget.existingSections) {
      sections.add(_MergedSection(
        title: s.title,
        body: s.body,
        source: _SectionSource.existing,
        keep: true,
      ));
    }

    for (final ds in widget.draftSections) {
      final isDuplicate = widget.existingSections.any(
        (es) =>
            es.title.trim().toLowerCase() == ds.title.trim().toLowerCase() &&
            es.body.trim() == ds.body.trim(),
      );
      if (!isDuplicate) {
        sections.add(_MergedSection(
          title: ds.title,
          body: ds.body,
          source: _SectionSource.draft,
          keep: true,
        ));
      }
    }

    _mergedSections = sections;
  }

  // ── Quick actions ─────────────────────────────────────────────────────────

  void _keepAllExisting() {
    setState(() {
      _useDraftName = false;
      _useDraftBusinessType = false;
      _useDraftStatus = false;
      _useDraftNotes = false;
      _keepPhones = widget.existingPhones.map((p) => p.e164).toSet();
      for (final s in _mergedSections) {
        s.keep = s.source == _SectionSource.existing;
      }
    });
  }

  void _replaceWithNew() {
    setState(() {
      _useDraftName = true;
      _useDraftBusinessType = true;
      _useDraftStatus = true;
      _useDraftNotes = true;
      _keepPhones = widget.draftPhones.map((p) => p.e164).toSet();
      for (final s in _mergedSections) {
        s.keep = s.source == _SectionSource.draft;
      }
    });
  }

  void _mergeAll() {
    setState(() {
      _useDraftName = widget.draft.name.trim().isNotEmpty;
      _useDraftBusinessType =
          (widget.draft.businessType?.trim().isNotEmpty ?? false);
      _useDraftStatus = true;
      _useDraftNotes = (widget.draft.notes?.trim().isNotEmpty ?? false);

      final all = <String>{};
      for (final p in widget.existingPhones) {
        all.add(p.e164);
      }
      for (final p in widget.draftPhones) {
        all.add(p.e164);
      }
      _keepPhones = all;

      for (final s in _mergedSections) {
        s.keep = true;
      }
    });
  }

  // ── Build final merged data ───────────────────────────────────────────────

  List<({String e164, String? label, bool isPrimary})> _buildMergedPhones() {
    final result = <({String e164, String? label, bool isPrimary})>[];

    for (final p in widget.existingPhones) {
      if (_keepPhones.contains(p.e164)) {
        result.add((
          e164: p.e164,
          label: p.label,
          isPrimary: p.isPrimary,
        ));
      }
    }

    final existingE164s = widget.existingPhones.map((p) => p.e164).toSet();
    for (final p in widget.draftPhones) {
      if (!existingE164s.contains(p.e164) && _keepPhones.contains(p.e164)) {
        result.add(p);
      }
    }

    if (result.isNotEmpty && !result.any((p) => p.isPrimary)) {
      final first = result.first;
      result[0] = (e164: first.e164, label: first.label, isPrimary: true);
    }

    return result;
  }

  List<({String title, String body})> _buildMergedSections() {
    return _mergedSections
        .where((s) => s.keep)
        .map((s) => (title: s.title, body: s.body))
        .toList();
  }

  // ── Section operations ─────────────────────────────────────────────────────

  void _moveSectionUp(int index) {
    if (index <= 0) return;
    setState(() {
      final item = _mergedSections.removeAt(index);
      _mergedSections.insert(index - 1, item);
    });
  }

  void _moveSectionDown(int index) {
    if (index >= _mergedSections.length - 1) return;
    setState(() {
      final item = _mergedSections.removeAt(index);
      _mergedSections.insert(index + 1, item);
    });
  }

  void _mergeSectionWithNext(int index) {
    if (index >= _mergedSections.length - 1) return;
    setState(() {
      final curr = _mergedSections[index];
      final next = _mergedSections.removeAt(index + 1);

      final combinedTitle = curr.title.isNotEmpty && next.title.isNotEmpty
          ? '${curr.title} & ${next.title}'
          : (curr.title.isNotEmpty ? curr.title : next.title);

      final combinedBody = [curr.body, next.body]
          .where((b) => b.trim().isNotEmpty)
          .join('\n\n');

      curr.title = combinedTitle;
      curr.body = combinedBody;
      curr.keep = true;
    });
  }

  Future<void> _editSection(int index) async {
    final s = _mergedSections[index];
    final titleCtrl = TextEditingController(text: s.title);
    final bodyCtrl = TextEditingController(text: s.body);

    final updated = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit Section'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titleCtrl,
              decoration: const InputDecoration(
                labelText: 'Section Title',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextField(
              controller: bodyCtrl,
              maxLines: 4,
              decoration: const InputDecoration(
                labelText: 'Section Details',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (updated == true) {
      setState(() {
        s.title = titleCtrl.text.trim();
        s.body = bodyCtrl.text.trim();
      });
    }
  }

  Future<void> _addSection() async {
    final titleCtrl = TextEditingController();
    final bodyCtrl = TextEditingController();

    final added = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Section'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titleCtrl,
              decoration: const InputDecoration(
                labelText: 'Section Title',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextField(
              controller: bodyCtrl,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Section Details',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Add'),
          ),
        ],
      ),
    );

    if (added == true &&
        (titleCtrl.text.trim().isNotEmpty || bodyCtrl.text.trim().isNotEmpty)) {
      setState(() {
        _mergedSections.add(_MergedSection(
          title: titleCtrl.text.trim(),
          body: bodyCtrl.text.trim(),
          source: _SectionSource.draft,
          keep: true,
        ));
      });
    }
  }

  // ── Save ──────────────────────────────────────────────────────────────────

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final repo = ref.read(leadsRepositoryProvider);
      final lookupService = ref.read(lookupIndexServiceProvider);
      final targetId = widget.targetLead.id;

      final name = _useDraftName ? widget.draft.name.trim() : null;
      final businessType = _useDraftBusinessType
          ? (widget.draft.businessType?.trim() ?? '')
          : null;
      final status = _useDraftStatus ? widget.draft.status.dbValue : null;
      final notes =
          _useDraftNotes ? (widget.draft.notes?.trim() ?? '') : null;

      final snapshot = await repo.mergeLead(
        targetLeadId: targetId,
        name: name,
        businessType: businessType,
        status: status,
        notes: notes,
        mergedPhones: _buildMergedPhones(),
        mergedSections: _buildMergedSections(),
      );

      final updatedLead = await repo.getLeadById(targetId);
      final updatedPhones = await repo.getPhonesForLead(targetId);
      if (updatedLead != null) {
        await lookupService.upsertLead(
          lead: updatedLead,
          phones: updatedPhones,
        );
      }

      if (!mounted) return;

      context.go('/');

      final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n?.leadsMerged ?? 'Leads merged'),
          action: SnackBarAction(
            label: l10n?.undo ?? 'Undo',
            onPressed: () async {
              await repo.undoMerge(snapshot);
              final restoredLead = await repo.getLeadById(targetId);
              final restoredPhones = await repo.getPhonesForLead(targetId);
              if (restoredLead != null) {
                await lookupService.upsertLead(
                  lead: restoredLead,
                  phones: restoredPhones,
                );
              }
            },
          ),
          duration: const Duration(seconds: 6),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Merge failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);

    final existing = widget.targetLead;
    final draft = widget.draft;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n?.mergeLead ?? 'Merge Lead'),
        actions: [
          if (_saving)
            const Padding(
              padding: EdgeInsets.all(AppSpacing.md),
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else
            FilledButton.icon(
              icon: const Icon(Icons.merge_type_rounded, size: 18),
              label: const Text('Merge'),
              onPressed: _save,
              style: FilledButton.styleFrom(
                visualDensity: VisualDensity.compact,
              ),
            ),
          const SizedBox(width: AppSpacing.sm),
        ],
      ),
      body: AppContentContainer(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.md,
            AppSpacing.md,
            110, // Generous padding for sticky bottom bar
          ),
          children: [
            // ── Live Result Preview Card ─────────────────────────────────────
            _buildResultPreviewCard(
              context: context,
              theme: theme,
              l10n: l10n,
            ),
            const SizedBox(height: AppSpacing.md),

            // ── Quick actions bar ────────────────────────────────────────────
            _QuickActionsBar(
              onKeepExisting: _keepAllExisting,
              onReplaceWithNew: _replaceWithNew,
              onMergeAll: _mergeAll,
              l10n: l10n,
            ),
            const SizedBox(height: AppSpacing.md),

            // ── Column headers ───────────────────────────────────────────────
            _ColumnHeaders(theme: theme, l10n: l10n),
            const Divider(),

            // ── Group: Identity ──────────────────────────────────────────────
            AppSectionCard(
              header: 'Identity',
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sm,
                vertical: AppSpacing.xs,
              ),
              child: Column(
                children: [
                  AdaptiveMergeRow(
                    label: l10n?.nameLabel ?? 'Name',
                    existingWidget: Text(
                      existing.name,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    draftWidget: Text(
                      draft.name.trim().isEmpty ? '—' : draft.name.trim(),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        fontStyle:
                            draft.name.trim().isEmpty ? FontStyle.italic : null,
                      ),
                    ),
                    useDraft: _useDraftName,
                    onToggle: (v) => setState(() => _useDraftName = v),
                  ),
                  AdaptiveMergeRow(
                    label: l10n?.businessTypeLabel ?? 'Business Type',
                    existingWidget: Text(
                      existing.businessType?.isEmpty ?? true
                          ? '—'
                          : existing.businessType!,
                      style: theme.textTheme.bodyMedium,
                    ),
                    draftWidget: Text(
                      draft.businessType?.isEmpty ?? true
                          ? '—'
                          : draft.businessType!,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontStyle: (draft.businessType?.isEmpty ?? true)
                            ? FontStyle.italic
                            : null,
                      ),
                    ),
                    useDraft: _useDraftBusinessType,
                    onToggle: (v) =>
                        setState(() => _useDraftBusinessType = v),
                  ),
                  AdaptiveMergeRow(
                    label: l10n?.statusLabel ?? 'Status',
                    existingWidget: Center(
                      child: AppStatusPill(
                        status: LeadStatus.fromDb(existing.status),
                      ),
                    ),
                    draftWidget: Center(
                      child: AppStatusPill(
                        status: draft.status,
                      ),
                    ),
                    useDraft: _useDraftStatus,
                    onToggle: (v) => setState(() => _useDraftStatus = v),
                  ),
                  AdaptiveMergeRow(
                    label: l10n?.notesLabel ?? 'Notes',
                    existingWidget: Text(
                      existing.notes?.isEmpty ?? true
                          ? '—'
                          : existing.notes!,
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                    draftWidget: Text(
                      draft.notes?.isEmpty ?? true ? '—' : draft.notes!,
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontStyle: (draft.notes?.isEmpty ?? true)
                            ? FontStyle.italic
                            : null,
                      ),
                    ),
                    useDraft: _useDraftNotes,
                    onToggle: (v) => setState(() => _useDraftNotes = v),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),

            // ── Group: Phones ────────────────────────────────────────────────
            AppSectionCard(
              header: l10n?.phonesLabel ?? 'Phones',
              padding: const EdgeInsets.all(AppSpacing.md),
              child: _PhoneUnionSection(
                existingPhones: widget.existingPhones,
                draftPhones: widget.draftPhones,
                keepPhones: _keepPhones,
                l10n: l10n,
                onToggle: (e164, keep) {
                  setState(() {
                    if (keep) {
                      _keepPhones.add(e164);
                    } else {
                      _keepPhones.remove(e164);
                    }
                  });
                },
              ),
            ),
            const SizedBox(height: AppSpacing.md),

            // ── Group: Sections ──────────────────────────────────────────────
            AppSectionCard(
              header: l10n?.sectionsLabel ?? 'Sections',
              padding: const EdgeInsets.all(AppSpacing.md),
              child: _SectionsMergePanel(
                sections: _mergedSections,
                l10n: l10n,
                onReorder: (oldIndex, newIndex) {
                  setState(() {
                    final item = _mergedSections.removeAt(oldIndex);
                    _mergedSections.insert(newIndex, item);
                  });
                },
                onToggleKeep: (index, keep) {
                  setState(() => _mergedSections[index].keep = keep);
                },
                onMoveUp: _moveSectionUp,
                onMoveDown: _moveSectionDown,
                onMergeTwo: _mergeSectionWithNext,
                onEdit: _editSection,
                onAdd: _addSection,
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: _buildStickyBottomBar(context, theme, l10n),
    );
  }

  // ── Result Preview Card ───────────────────────────────────────────────────

  Widget _buildResultPreviewCard({
    required BuildContext context,
    required ThemeData theme,
    required AppLocalizations? l10n,
  }) {
    final cs = theme.colorScheme;
    final mergedName =
        _useDraftName ? widget.draft.name.trim() : widget.targetLead.name;
    final mergedBusinessType = _useDraftBusinessType
        ? (widget.draft.businessType?.trim() ?? '')
        : (widget.targetLead.businessType ?? '');
    final mergedStatus = _useDraftStatus
        ? widget.draft.status
        : LeadStatus.fromDb(widget.targetLead.status);
    final mergedPhones = _buildMergedPhones();
    final mergedSections = _buildMergedSections();

    return AppSectionCard(
      header: l10n?.resultPreview ?? 'Result Preview',
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.preview_rounded, size: 20, color: cs.primary),
              const SizedBox(width: AppSpacing.xs),
              Text(
                l10n?.resultPreview ?? 'Result preview',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Spacer(),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: cs.primaryContainer,
                  borderRadius: AppRadii.borderPill,
                ),
                child: Text(
                  'LIVE',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: cs.onPrimaryContainer,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: cs.primaryContainer,
                child: Text(
                  mergedName.isNotEmpty ? mergedName[0].toUpperCase() : '?',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: cs.onPrimaryContainer,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      mergedName.isEmpty ? '(no name)' : mergedName,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (mergedBusinessType.isNotEmpty)
                      Text(
                        mergedBusinessType,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              AppStatusPill(status: mergedStatus),
            ],
          ),
          if (mergedPhones.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: mergedPhones.map((p) {
                return Chip(
                  avatar: Icon(
                    p.isPrimary ? Icons.star_rounded : Icons.phone_outlined,
                    size: 14,
                    color: p.isPrimary ? cs.primary : null,
                  ),
                  label: Text(p.e164),
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  labelStyle: theme.textTheme.labelSmall,
                );
              }).toList(),
            ),
          ],
          if (mergedSections.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              '${mergedSections.length} sections: ${mergedSections.map((s) => s.title.isEmpty ? '(untitled)' : s.title).join(', ')}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: cs.onSurfaceVariant,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ],
      ),
    );
  }

  // ── Sticky Bottom Bar ─────────────────────────────────────────────────────

  Widget _buildStickyBottomBar(
    BuildContext context,
    ThemeData theme,
    AppLocalizations? l10n,
  ) {
    final cs = theme.colorScheme;
    final activePhones = _buildMergedPhones();
    final activeSections = _buildMergedSections();

    return SafeArea(
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: cs.surfaceContainerLowest,
          border: Border(
            top: BorderSide(
              color: cs.outlineVariant.withValues(alpha: 0.5),
              width: 0.5,
            ),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Text(
                l10n?.mergedSummary(
                      activePhones.length,
                      activeSections.length,
                    ) ??
                    '${activePhones.length} phones, ${activeSections.length} sections',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: cs.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(height: 6),
            FilledButton.icon(
              icon: const Icon(Icons.merge_type_rounded, size: 20),
              label: Text(l10n?.saveMergedLead ?? 'Save merged lead'),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
              onPressed: _saving ? null : _save,
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _QuickActionsBar
// ─────────────────────────────────────────────────────────────────────────────

class _QuickActionsBar extends StatelessWidget {
  const _QuickActionsBar({
    required this.onKeepExisting,
    required this.onReplaceWithNew,
    required this.onMergeAll,
    required this.l10n,
  });

  final VoidCallback onKeepExisting;
  final VoidCallback onReplaceWithNew;
  final VoidCallback onMergeAll;
  final AppLocalizations? l10n;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.xs,
      children: [
        ActionChip(
          avatar: const Icon(Icons.history_outlined, size: 16),
          label: Text(l10n?.keepExisting ?? 'Keep existing'),
          onPressed: onKeepExisting,
          visualDensity: VisualDensity.compact,
        ),
        ActionChip(
          avatar: const Icon(Icons.edit_note_outlined, size: 16),
          label: Text(l10n?.replaceWithNew ?? 'Take from draft'),
          onPressed: onReplaceWithNew,
          visualDensity: VisualDensity.compact,
        ),
        ActionChip(
          avatar: Icon(Icons.merge_type_rounded,
              size: 16, color: cs.secondary),
          label: Text(
            l10n?.mergeAll ?? 'Merge all',
            style: TextStyle(
              color: cs.secondary,
              fontWeight: FontWeight.w600,
            ),
          ),
          onPressed: onMergeAll,
          visualDensity: VisualDensity.compact,
          backgroundColor: cs.secondaryContainer.withValues(alpha: 0.4),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _ColumnHeaders
// ─────────────────────────────────────────────────────────────────────────────

class _ColumnHeaders extends StatelessWidget {
  const _ColumnHeaders({required this.theme, required this.l10n});
  final ThemeData theme;
  final AppLocalizations? l10n;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Row(
        children: [
          const SizedBox(width: 72),
          Expanded(
            child: Center(
              child: Text(
                l10n?.existingBadge ?? 'Existing',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.primary,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
          const SizedBox(width: 48),
          Expanded(
            child: Center(
              child: Text(
                l10n?.draftBadge ?? 'Draft',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.secondary,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _PhoneUnionSection
// ─────────────────────────────────────────────────────────────────────────────

class _PhoneUnionSection extends StatelessWidget {
  const _PhoneUnionSection({
    required this.existingPhones,
    required this.draftPhones,
    required this.keepPhones,
    required this.onToggle,
    required this.l10n,
  });

  final List<LeadPhone> existingPhones;
  final List<({String e164, String? label, bool isPrimary})> draftPhones;
  final Set<String> keepPhones;
  final void Function(String e164, bool keep) onToggle;
  final AppLocalizations? l10n;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final existingE164s = existingPhones.map((p) => p.e164).toSet();

    final allPhones = <({String e164, String? label, bool isExisting})>[];
    for (final p in existingPhones) {
      allPhones.add((e164: p.e164, label: p.label, isExisting: true));
    }
    for (final p in draftPhones) {
      if (!existingE164s.contains(p.e164)) {
        allPhones.add((e164: p.e164, label: p.label, isExisting: false));
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Check phones to include in the merged lead.',
          style: theme.textTheme.bodySmall
              ?.copyWith(color: cs.onSurfaceVariant),
        ),
        const SizedBox(height: AppSpacing.sm),
        ...allPhones.map((p) {
          final isKept = keepPhones.contains(p.e164);
          return Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.xs),
            child: InkWell(
              onTap: () => onToggle(p.e164, !isKept),
              borderRadius: AppRadii.borderMd,
              child: AnimatedContainer(
                duration: AppDurations.quick,
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: AppSpacing.xs + 2,
                ),
                decoration: BoxDecoration(
                  color: isKept
                      ? (p.isExisting
                          ? cs.primaryContainer.withValues(alpha: 0.35)
                          : cs.secondaryContainer.withValues(alpha: 0.35))
                      : cs.surfaceContainerLowest,
                  borderRadius: AppRadii.borderMd,
                  border: Border.all(
                    color: isKept
                        ? (p.isExisting ? cs.primary : cs.secondary)
                        : cs.outlineVariant.withValues(alpha: 0.4),
                    width: isKept ? 2 : 1,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      isKept
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked_rounded,
                      size: 20,
                      color: isKept
                          ? (p.isExisting ? cs.primary : cs.secondary)
                          : cs.outline,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            p.e164,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontFamily: 'monospace',
                              fontWeight: FontWeight.w600,
                              decoration:
                                  isKept ? null : TextDecoration.lineThrough,
                            ),
                          ),
                          if (p.label != null && p.label!.isNotEmpty)
                            Text(
                              p.label!,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    // Badge: Existing or New
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: (p.isExisting ? cs.primary : cs.secondary)
                            .withValues(alpha: 0.15),
                        borderRadius: AppRadii.borderPill,
                      ),
                      child: Text(
                        p.isExisting
                            ? (l10n?.existingBadge ?? 'Existing')
                            : (l10n?.newBadge ?? 'New'),
                        style: TextStyle(
                          fontSize: 10,
                          color: p.isExisting ? cs.primary : cs.secondary,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }),
        if (allPhones.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
            child: Text(
              'No phones.',
              style: theme.textTheme.bodySmall?.copyWith(color: cs.outline),
            ),
          ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _SectionsMergePanel
// ─────────────────────────────────────────────────────────────────────────────

class _SectionsMergePanel extends StatelessWidget {
  const _SectionsMergePanel({
    required this.sections,
    required this.onReorder,
    required this.onToggleKeep,
    required this.onMoveUp,
    required this.onMoveDown,
    required this.onMergeTwo,
    required this.onEdit,
    required this.onAdd,
    required this.l10n,
  });

  final List<_MergedSection> sections;
  final ReorderCallback onReorder;
  final void Function(int index, bool keep) onToggleKeep;
  final void Function(int index) onMoveUp;
  final void Function(int index) onMoveDown;
  final void Function(int index) onMergeTwo;
  final void Function(int index) onEdit;
  final VoidCallback onAdd;
  final AppLocalizations? l10n;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            TextButton.icon(
              icon: const Icon(Icons.add_rounded, size: 16),
              label: Text(l10n?.addSection ?? 'Add section'),
              onPressed: onAdd,
            ),
          ],
        ),
        Text(
          'Toggle to keep, reorder, edit, or merge sections.',
          style: theme.textTheme.bodySmall
              ?.copyWith(color: cs.onSurfaceVariant),
        ),
        const SizedBox(height: AppSpacing.sm),
        if (sections.isEmpty)
          Text(
            'No sections.',
            style: theme.textTheme.bodySmall?.copyWith(color: cs.outline),
          )
        else
          ...sections.asMap().entries.map((entry) {
            final i = entry.key;
            final s = entry.value;
            return _SectionMergeCard(
              key: ValueKey(s.stableKey),
              index: i,
              section: s,
              totalSections: sections.length,
              l10n: l10n,
              onToggle: (v) => onToggleKeep(i, v),
              onMoveUp: () => onMoveUp(i),
              onMoveDown: () => onMoveDown(i),
              onMergeTwo: () => onMergeTwo(i),
              onEdit: () => onEdit(i),
            );
          }),
      ],
    );
  }
}

class _SectionMergeCard extends StatelessWidget {
  const _SectionMergeCard({
    super.key,
    required this.index,
    required this.section,
    required this.totalSections,
    required this.l10n,
    required this.onToggle,
    required this.onMoveUp,
    required this.onMoveDown,
    required this.onMergeTwo,
    required this.onEdit,
  });

  final int index;
  final _MergedSection section;
  final int totalSections;
  final AppLocalizations? l10n;
  final ValueChanged<bool> onToggle;
  final VoidCallback onMoveUp;
  final VoidCallback onMoveDown;
  final VoidCallback onMergeTwo;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    final isExisting = section.source == _SectionSource.existing;
    final sourceColor = isExisting ? cs.primary : cs.secondary;
    final sourceLabel = isExisting
        ? (l10n?.existingBadge ?? 'Existing')
        : (l10n?.newBadge ?? 'New');

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: AnimatedContainer(
        duration: AppDurations.quick,
        padding: const EdgeInsets.all(AppSpacing.sm),
        decoration: BoxDecoration(
          color: section.keep
              ? sourceColor.withValues(alpha: 0.08)
              : cs.surfaceContainerLowest,
          borderRadius: AppRadii.borderMd,
          border: Border.all(
            color: section.keep
                ? sourceColor
                : cs.outlineVariant.withValues(alpha: 0.4),
            width: section.keep ? 1.5 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                // Selection indicator checkbox + filled icon
                Checkbox(
                  value: section.keep,
                  onChanged: (v) => onToggle(v ?? true),
                  visualDensity: VisualDensity.compact,
                ),
                Expanded(
                  child: Text(
                    section.title.isEmpty ? '(untitled)' : section.title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      decoration:
                          section.keep ? null : TextDecoration.lineThrough,
                    ),
                  ),
                ),
                // Badge: Existing or New
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: sourceColor.withValues(alpha: 0.15),
                    borderRadius: AppRadii.borderPill,
                  ),
                  child: Text(
                    sourceLabel,
                    style: TextStyle(
                      fontSize: 10,
                      color: sourceColor,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            if (section.body.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: 2,
                ),
                child: Text(
                  section.body,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                    decoration:
                        section.keep ? null : TextDecoration.lineThrough,
                  ),
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.xs),
            // Actions: Move up, Move down, Merge two, Edit
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                IconButton(
                  tooltip: l10n?.moveUp ?? 'Move up',
                  icon: const Icon(Icons.arrow_upward_rounded, size: 16),
                  onPressed: index > 0 ? onMoveUp : null,
                  visualDensity: VisualDensity.compact,
                ),
                IconButton(
                  tooltip: l10n?.moveDown ?? 'Move down',
                  icon: const Icon(Icons.arrow_downward_rounded, size: 16),
                  onPressed: index < totalSections - 1 ? onMoveDown : null,
                  visualDensity: VisualDensity.compact,
                ),
                if (index < totalSections - 1)
                  IconButton(
                    tooltip: l10n?.mergeSections ?? 'Merge with next',
                    icon: const Icon(Icons.merge_rounded, size: 16),
                    onPressed: onMergeTwo,
                    visualDensity: VisualDensity.compact,
                  ),
                IconButton(
                  tooltip: l10n?.edit ?? 'Edit',
                  icon: const Icon(Icons.edit_outlined, size: 16),
                  onPressed: onEdit,
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Supporting data classes
// ─────────────────────────────────────────────────────────────────────────────

enum _SectionSource { existing, draft }

class _MergedSection {
  _MergedSection({
    required this.title,
    required this.body,
    required this.source,
    required this.keep,
  }) : stableKey = UniqueKey().toString();

  final String stableKey;
  String title;
  String body;
  final _SectionSource source;
  bool keep;
}
