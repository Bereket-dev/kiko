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
import 'lead_draft.dart';

// ─────────────────────────────────────────────────────────────────────────────
// MergeLeadScreen
// ─────────────────────────────────────────────────────────────────────────────
//
// Shown after the user picks "Review & merge" in DuplicateDetectionDialog.
//
// Route: /leads/merge?targetId=<uuid>  (extra args passed via GoRouter extra)
//
// Layout
//   ┌──────────────────────────────────────────┐
//   │  AppBar: Merge Lead  [Merge] action button│
//   ├──────────────────────────────────────────┤
//   │  Section: Name                           │
//   │    [Existing]  ←radio→  [Draft]          │
//   ├──────────────────────────────────────────┤
//   │  Section: Business Type                  │
//   │    [Existing]  ←radio→  [Draft]          │
//   ├──────────────────────────────────────────┤
//   │  Section: Status                         │
//   │    [Existing]  ←radio→  [Draft]          │
//   ├──────────────────────────────────────────┤
//   │  Section: Notes                          │
//   │    [Existing]  ←radio→  [Draft]          │
//   ├──────────────────────────────────────────┤
//   │  Section: Phones (union checkboxes)      │
//   │    [✓ +251...] existing                  │
//   │    [✓ +251...] draft (new)               │
//   ├──────────────────────────────────────────┤
//   │  Section: Sections (reorderable list)    │
//   │    kept = ✓; draggable handle            │
//   └──────────────────────────────────────────┘
//
// Quick-action bottom bar:
//   [Keep all existing]  [Take all from draft]  [Merge all]
// ─────────────────────────────────────────────────────────────────────────────

class MergeLeadScreen extends ConsumerStatefulWidget {
  const MergeLeadScreen({
    super.key,
    required this.targetLead,
    required this.existingPhones,
    required this.existingSections,
    required this.draft,
    required this.draftPhones,   // normalized e164 phones from the draft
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

// ─────────────────────────────────────────────────────────────────────────────
// State
// ─────────────────────────────────────────────────────────────────────────────

class _MergeLeadScreenState extends ConsumerState<MergeLeadScreen> {
  // ── Field pickers (true = use draft; false = keep existing) ──────────────
  bool _useDraftName = false;
  bool _useDraftBusinessType = false;
  bool _useDraftStatus = false;
  bool _useDraftNotes = false;

  // ── Phone union: Set of e164s the user wants to keep ─────────────────────
  late Set<String> _keepPhones;

  // ── Merged sections list (reorderable, each entry has a keep flag) ────────
  late List<_MergedSection> _mergedSections;

  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _initPhones();
    _initSections();
  }

  void _initPhones() {
    // Start with all phones checked (union).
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
    // Existing sections first, then draft-only sections appended.
    final sections = <_MergedSection>[];

    for (final s in widget.existingSections) {
      sections.add(_MergedSection(
        title: s.title,
        body: s.body,
        source: _SectionSource.existing,
        keep: true,
      ));
    }

    // Find draft sections that don't exactly match any existing one.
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

  void _takeAllFromDraft() {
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
      _useDraftName =
          widget.draft.name.trim().isNotEmpty;
      _useDraftBusinessType =
          (widget.draft.businessType?.trim().isNotEmpty ?? false);
      _useDraftStatus = true;
      _useDraftNotes =
          (widget.draft.notes?.trim().isNotEmpty ?? false);
      // Union all phones.
      final all = <String>{};
      for (final p in widget.existingPhones) {
        all.add(p.e164);
      }
      for (final p in widget.draftPhones) {
        all.add(p.e164);
      }
      _keepPhones = all;
      // Keep all sections.
      for (final s in _mergedSections) {
        s.keep = true;
      }
    });
  }

  // ── Build final merged data ───────────────────────────────────────────────

  List<({String e164, String? label, bool isPrimary})> _buildMergedPhones() {
    final result = <({String e164, String? label, bool isPrimary})>[];

    // Existing phones first (preserves order).
    for (final p in widget.existingPhones) {
      if (_keepPhones.contains(p.e164)) {
        result.add((
          e164: p.e164,
          label: p.label,
          isPrimary: p.isPrimary,
        ));
      }
    }

    // Draft-only phones appended.
    final existingE164s = widget.existingPhones.map((p) => p.e164).toSet();
    for (final p in widget.draftPhones) {
      if (!existingE164s.contains(p.e164) && _keepPhones.contains(p.e164)) {
        result.add(p);
      }
    }

    // Ensure exactly one primary.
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

  // ── Save ──────────────────────────────────────────────────────────────────

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final repo = ref.read(leadsRepositoryProvider);
      final lookupService = ref.read(lookupIndexServiceProvider);
      final targetId = widget.targetLead.id;

      final name = _useDraftName
          ? widget.draft.name.trim()
          : null;
      final businessType = _useDraftBusinessType
          ? (widget.draft.businessType?.trim() ?? '')
          : null;
      final status = _useDraftStatus
          ? widget.draft.status.dbValue
          : null;
      final notes = _useDraftNotes
          ? (widget.draft.notes?.trim() ?? '')
          : null;

      final snapshot = await repo.mergeLead(
        targetLeadId: targetId,
        name: name,
        businessType: businessType,
        status: status,
        notes: notes,
        mergedPhones: _buildMergedPhones(),
        mergedSections: _buildMergedSections(),
      );

      // Upsert lookup index.
      final updatedLead = await repo.getLeadById(targetId);
      final updatedPhones = await repo.getPhonesForLead(targetId);
      if (updatedLead != null) {
        await lookupService.upsertLead(
            lead: updatedLead, phones: updatedPhones);
      }

      if (!mounted) return;

      // Pop back to list and show undo snackbar.
      context.go('/');

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Leads merged'),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () async {
              await repo.undoMerge(snapshot);
              // Re-sync lookup.
              final restoredLead = await repo.getLeadById(targetId);
              final restoredPhones = await repo.getPhonesForLead(targetId);
              if (restoredLead != null) {
                await lookupService.upsertLead(
                    lead: restoredLead, phones: restoredPhones);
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
    final existing = widget.targetLead;
    final draft = widget.draft;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Merge Lead'),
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
          padding: AppSpacing.screenPadding,
          children: [
            // ── Quick actions ────────────────────────────────────────────────
            _QuickActionsBar(
              onKeepExisting: _keepAllExisting,
              onTakeDraft: _takeAllFromDraft,
              onMergeAll: _mergeAll,
            ),
            const SizedBox(height: AppSpacing.md),

            // ── Column headers ───────────────────────────────────────────────
            _ColumnHeaders(theme: theme),
            const Divider(),

            // ── Name ─────────────────────────────────────────────────────────
            AdaptiveMergeRow(
              label: 'Name',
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

            // ── Business Type ─────────────────────────────────────────────────
            AdaptiveMergeRow(
              label: 'Business Type',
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
              onToggle: (v) => setState(() => _useDraftBusinessType = v),
            ),

            // ── Status ────────────────────────────────────────────────────────
            AdaptiveMergeRow(
              label: 'Status',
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

            // ── Notes ─────────────────────────────────────────────────────────
            AdaptiveMergeRow(
              label: 'Notes',
              existingWidget: Text(
                existing.notes?.isEmpty ?? true ? '—' : existing.notes!,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall,
              ),
              draftWidget: Text(
                draft.notes?.isEmpty ?? true ? '—' : draft.notes!,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontStyle:
                      (draft.notes?.isEmpty ?? true) ? FontStyle.italic : null,
                ),
              ),
              useDraft: _useDraftNotes,
              onToggle: (v) => setState(() => _useDraftNotes = v),
            ),

            const SizedBox(height: AppSpacing.md),
            const Divider(),

            // ── Phones ────────────────────────────────────────────────────────
            _PhoneUnionSection(
              existingPhones: widget.existingPhones,
              draftPhones: widget.draftPhones,
              keepPhones: _keepPhones,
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

            const SizedBox(height: AppSpacing.md),
            const Divider(),

            // ── Sections ──────────────────────────────────────────────────────
            _SectionsMergePanel(
              sections: _mergedSections,
              onReorder: (oldIndex, newIndex) {
                setState(() {
                  final item = _mergedSections.removeAt(oldIndex);
                  _mergedSections.insert(newIndex, item);
                });
              },
              onToggleKeep: (index, keep) {
                setState(() => _mergedSections[index].keep = keep);
              },
            ),

            const SizedBox(height: 80),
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
    required this.onTakeDraft,
    required this.onMergeAll,
  });

  final VoidCallback onKeepExisting;
  final VoidCallback onTakeDraft;
  final VoidCallback onMergeAll;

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
          label: const Text('Keep existing'),
          onPressed: onKeepExisting,
          visualDensity: VisualDensity.compact,
        ),
        ActionChip(
          avatar: const Icon(Icons.edit_note_outlined, size: 16),
          label: const Text('Take from draft'),
          onPressed: onTakeDraft,
          visualDensity: VisualDensity.compact,
        ),
        ActionChip(
          avatar: Icon(Icons.merge_type_rounded,
              size: 16, color: cs.secondary),
          label: Text('Merge all',
              style: TextStyle(color: cs.secondary, fontWeight: FontWeight.w600)),
          onPressed: onMergeAll,
          visualDensity: VisualDensity.compact,
          backgroundColor:
              cs.secondaryContainer.withValues(alpha: 0.4),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _ColumnHeaders
// ─────────────────────────────────────────────────────────────────────────────

class _ColumnHeaders extends StatelessWidget {
  const _ColumnHeaders({required this.theme});
  final ThemeData theme;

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
                'Existing',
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
                'Draft',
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
  });

  final List<LeadPhone> existingPhones;
  final List<({String e164, String? label, bool isPrimary})> draftPhones;
  final Set<String> keepPhones;
  final void Function(String e164, bool keep) onToggle;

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
          'Phones',
          style: theme.textTheme.titleSmall
              ?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Check phones to include in the merged lead.',
          style: theme.textTheme.bodySmall
              ?.copyWith(color: cs.onSurfaceVariant),
        ),
        const SizedBox(height: AppSpacing.sm),
        ...allPhones.map((p) {
          final isKept = keepPhones.contains(p.e164);
          return CheckboxListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            value: isKept,
            onChanged: (v) => onToggle(p.e164, v ?? false),
            title: Row(
              children: [
                Expanded(
                  child: Text(
                    p.e164,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.w600,
                      decoration: isKept ? null : TextDecoration.lineThrough,
                    ),
                  ),
                ),
                if (p.label != null && p.label!.isNotEmpty) ...[
                  const SizedBox(width: AppSpacing.xs),
                  Chip(
                    label: Text(p.label!),
                    padding: EdgeInsets.zero,
                    visualDensity: VisualDensity.compact,
                    labelStyle: theme.textTheme.labelSmall,
                  ),
                ],
              ],
            ),
            subtitle: Text(
              p.isExisting ? 'Existing' : 'From draft',
              style: theme.textTheme.labelSmall?.copyWith(
                color: p.isExisting ? cs.primary : cs.secondary,
                fontWeight: FontWeight.w600,
              ),
            ),
            secondary: Icon(
              p.isExisting ? Icons.history_outlined : Icons.edit_note_outlined,
              size: 20,
              color: p.isExisting ? cs.primary : cs.secondary,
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
// _SectionsMergePanel — reorderable list with keep toggles
// ─────────────────────────────────────────────────────────────────────────────

class _SectionsMergePanel extends StatelessWidget {
  const _SectionsMergePanel({
    required this.sections,
    required this.onReorder,
    required this.onToggleKeep,
  });

  final List<_MergedSection> sections;
  final ReorderCallback onReorder;
  final void Function(int index, bool keep) onToggleKeep;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Sections',
          style: theme.textTheme.titleSmall
              ?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Toggle to include/exclude. Drag to reorder.',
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
          ReorderableListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: sections.length,
            onReorderItem: (oldIndex, newIndex) =>
                onReorder(oldIndex, newIndex),
            proxyDecorator: (child, index, animation) => Material(
              elevation: 4,
              borderRadius: AppRadii.borderMd,
              child: child,
            ),
            itemBuilder: (context, index) {
              final s = sections[index];
              return _SectionMergeTile(
                key: ValueKey(s.stableKey),
                section: s,
                onToggle: (v) => onToggleKeep(index, v),
              );
            },
          ),
      ],
    );
  }
}

class _SectionMergeTile extends StatelessWidget {
  const _SectionMergeTile({
    super.key,
    required this.section,
    required this.onToggle,
  });

  final _MergedSection section;
  final ValueChanged<bool> onToggle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    final sourceColor = section.source == _SectionSource.existing
        ? cs.primary
        : cs.secondary;
    final sourceLabel = section.source == _SectionSource.existing
        ? 'Existing'
        : 'From draft';

    return Opacity(
      opacity: section.keep ? 1.0 : 0.45,
      child: AppCard(
        margin: const EdgeInsets.only(bottom: AppSpacing.sm),
        padding: const EdgeInsets.all(AppSpacing.sm),
        child: Row(
          children: [
            const Icon(Icons.drag_handle_rounded),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    section.title.isEmpty ? '(untitled)' : section.title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      decoration:
                          section.keep ? null : TextDecoration.lineThrough,
                    ),
                  ),
                  if (section.body.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      section.body,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: cs.onSurfaceVariant,
                        decoration:
                            section.keep ? null : TextDecoration.lineThrough,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sm,
                vertical: 2,
              ),
              decoration: BoxDecoration(
                color: sourceColor.withValues(alpha: 0.12),
                borderRadius: AppRadii.borderPill,
              ),
              child: Text(
                sourceLabel,
                style: TextStyle(
                  fontSize: 10,
                  color: sourceColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Checkbox(
              value: section.keep,
              onChanged: (v) => onToggle(v ?? true),
              visualDensity: VisualDensity.compact,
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
  final String title;
  final String body;
  final _SectionSource source;
  bool keep;
}
