import 'package:flutter/material.dart';

import '../../core/db/database.dart';
import '../../core/models/lead_status.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_status_pill.dart';
import '../../l10n/app_localizations.dart';
import 'lead_draft.dart';

// ─────────────────────────────────────────────────────────────────────────────
// DuplicateAction — what the user chose
// ─────────────────────────────────────────────────────────────────────────────

enum DuplicateAction {
  /// Open MergeLeadScreen and let the user reconcile fields.
  reviewAndMerge,

  /// Keep the existing lead untouched; discard the draft.
  keepExisting,

  /// Save the draft as a brand-new lead (only valid when the conflicting
  /// phones have been removed from the draft first — callers must verify).
  saveAsSeparate,

  /// Do nothing; return to the editor.
  cancel,
}

// ─────────────────────────────────────────────────────────────────────────────
// DuplicateDetectionResult
// ─────────────────────────────────────────────────────────────────────────────

class DuplicateDetectionResult {
  const DuplicateDetectionResult({
    required this.action,
    this.chosenTargetLeadId,
  });

  final DuplicateAction action;

  /// Set when [action] == [DuplicateAction.reviewAndMerge] and the user
  /// selected a specific target lead to merge into.
  final String? chosenTargetLeadId;
}

// ─────────────────────────────────────────────────────────────────────────────
// DuplicateDetectionDialog (Scrollable Bottom Sheet)
// ─────────────────────────────────────────────────────────────────────────────
//
// Spec requirement (Phase 5):
// - Becomes a scrollable bottom sheet.
// - Clear sentence: "This number already belongs to <Name>"
// - Stacked full-width buttons:
//   1. Review and merge (primary)
//   2. Keep existing
//   3. Save as separate lead (only when existing logic allows it)
//   4. Cancel
// - Must not clip at 2.0x text scale.
// ─────────────────────────────────────────────────────────────────────────────

class DuplicateDetectionDialog extends StatefulWidget {
  const DuplicateDetectionDialog({
    super.key,
    required this.draft,
    required this.duplicates,
    required this.canSaveAsSeparate,
  });

  final LeadDraft draft;
  final List<Lead> duplicates;
  final bool canSaveAsSeparate;

  static Future<DuplicateDetectionResult> show(
    BuildContext context, {
    required LeadDraft draft,
    required List<Lead> duplicates,
    required bool canSaveAsSeparate,
  }) async {
    final result = await showModalBottomSheet<DuplicateDetectionResult>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => DuplicateDetectionDialog(
        draft: draft,
        duplicates: duplicates,
        canSaveAsSeparate: canSaveAsSeparate,
      ),
    );
    return result ??
        const DuplicateDetectionResult(action: DuplicateAction.cancel);
  }

  @override
  State<DuplicateDetectionDialog> createState() =>
      _DuplicateDetectionDialogState();
}

class _DuplicateDetectionDialogState extends State<DuplicateDetectionDialog> {
  int _selectedIndex = 0;

  Lead get _selectedLead => widget.duplicates.isNotEmpty
      ? widget.duplicates[_selectedIndex.clamp(0, widget.duplicates.length - 1)]
      : widget.duplicates.first;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);

    final firstDuplicateName =
        widget.duplicates.isNotEmpty ? widget.duplicates.first.name : '';

    final conflictSentence = widget.duplicates.length == 1
        ? (l10n?.numberBelongsTo(firstDuplicateName) ??
            'This number already belongs to $firstDuplicateName')
        : (l10n?.multipleNumbersBelong(widget.duplicates.length) ??
            '${widget.duplicates.length} leads share this phone number');

    return Container(
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.15),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.md,
            AppSpacing.lg,
            AppSpacing.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Top drag handle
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

              // Title Header
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: cs.secondaryContainer.withValues(alpha: 0.5),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.merge_type_rounded,
                      color: cs.secondary,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Text(
                      l10n?.duplicatePhoneDetected ?? 'Duplicate phone detected',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),

              // Clear sentence describing conflict
              Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHighest.withValues(alpha: 0.5),
                  borderRadius: AppRadii.borderMd,
                  border: Border.all(
                    color: cs.outlineVariant.withValues(alpha: 0.4),
                  ),
                ),
                child: Text(
                  conflictSentence,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: cs.onSurface,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),

              // List of conflicting leads (single lead card or radio tiles)
              if (widget.duplicates.length == 1)
                _LeadCard(
                  lead: widget.duplicates.first._asSummary,
                  theme: theme,
                )
              else ...[
                Text(
                  'Select existing lead to merge into:',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                RadioGroup<int>(
                  groupValue: _selectedIndex,
                  onChanged: (v) {
                    if (v != null) setState(() => _selectedIndex = v);
                  },
                  child: Column(
                    children: widget.duplicates.asMap().entries.map((e) {
                      final i = e.key;
                      final lead = e.value;
                      final isSelected = _selectedIndex == i;
                      return Padding(
                        padding: const EdgeInsets.only(
                            bottom: AppSpacing.pinCardGap),
                        child: GestureDetector(
                          onTap: () => setState(() => _selectedIndex = i),
                          child: AppPinCard(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.md,
                              vertical: AppSpacing.sm,
                            ),
                            color: isSelected
                                ? cs.primaryContainer.withValues(alpha: 0.35)
                                : null,
                            child: Row(
                              children: [
                                Radio<int>(
                                  value: i,
                                  visualDensity: VisualDensity.compact,
                                ),
                                const SizedBox(width: AppSpacing.xs),
                                _InitialsAvatar(name: lead.name),
                                const SizedBox(width: AppSpacing.sm),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        lead.name,
                                        style: theme.textTheme.bodyMedium
                                            ?.copyWith(
                                                fontWeight: FontWeight.w700),
                                      ),
                                      if (lead.businessType != null &&
                                          lead.businessType!.isNotEmpty)
                                        Text(
                                          lead.businessType!,
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                  color:
                                                      cs.onSurfaceVariant),
                                        ),
                                    ],
                                  ),
                                ),
                                AppStatusPill(
                                  status: LeadStatus.fromDb(lead.status),
                                  compact: true,
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ],

              const SizedBox(height: AppSpacing.md),

              // Draft Summary Card
              Text(
                'Your draft:',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: cs.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              _LeadCard(
                lead: _DraftSummaryLead(widget.draft),
                theme: theme,
                isDraft: true,
              ),

              const SizedBox(height: AppSpacing.lg),

              // ── Stacked Full-Width Buttons ──────────────────────────────────
              // 1. Review & merge (primary)
              FilledButton.icon(
                icon: const Icon(Icons.merge_type_rounded, size: 20),
                label: Text(l10n?.reviewAndMerge ?? 'Review & merge'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                ),
                onPressed: () => Navigator.of(context).pop(
                  DuplicateDetectionResult(
                    action: DuplicateAction.reviewAndMerge,
                    chosenTargetLeadId: _selectedLead.id,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),

              // 2. Keep existing (outlined)
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                ),
                onPressed: () => Navigator.of(context).pop(
                  const DuplicateDetectionResult(
                    action: DuplicateAction.keepExisting,
                  ),
                ),
                child: Text(l10n?.keepExisting ?? 'Keep existing'),
              ),
              const SizedBox(height: AppSpacing.sm),

              // 3. Save as separate lead (only when logic allows)
              if (widget.canSaveAsSeparate) ...[
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: () => Navigator.of(context).pop(
                    const DuplicateDetectionResult(
                      action: DuplicateAction.saveAsSeparate,
                    ),
                  ),
                  child: Text(l10n?.saveAsSeparateLead ?? 'Save as separate'),
                ),
                const SizedBox(height: AppSpacing.sm),
              ],

              // 4. Cancel
              TextButton(
                style: TextButton.styleFrom(
                  minimumSize: const Size.fromHeight(44),
                ),
                onPressed: () => Navigator.of(context).pop(
                  const DuplicateDetectionResult(
                    action: DuplicateAction.cancel,
                  ),
                ),
                child: Text(l10n?.cancel ?? 'Cancel'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _LeadCard — compact summary of a lead or draft
// ─────────────────────────────────────────────────────────────────────────────

class _LeadCard extends StatelessWidget {
  const _LeadCard({
    required this.lead,
    required this.theme,
    this.isDraft = false,
  });

  final _LeadSummary lead;
  final ThemeData theme;
  final bool isDraft;

  @override
  Widget build(BuildContext context) {
    final cs = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: isDraft
            ? cs.secondaryContainer.withValues(alpha: 0.35)
            : cs.surfaceContainerHighest.withValues(alpha: 0.6),
        borderRadius: AppRadii.borderMd,
        border: Border.all(
          color: isDraft
              ? cs.secondary.withValues(alpha: 0.4)
              : cs.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  lead.name,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (lead.businessType != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    lead.businessType!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (!isDraft && lead.status != null)
            AppStatusPill(status: lead.status!),
          if (isDraft)
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sm,
                vertical: AppSpacing.xs,
              ),
              decoration: BoxDecoration(
                color: cs.secondaryContainer,
                borderRadius: AppRadii.borderSm,
                border: Border.all(
                  color: cs.secondary.withValues(alpha: 0.5),
                ),
              ),
              child: Text(
                'Draft',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: cs.onSecondaryContainer,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _InitialsAvatar — hashed-colour circle with name initials
// ─────────────────────────────────────────────────────────────────────────────

const _kAvatarPairs = <(Color, Color)>[
  (Color(0xFFE3F2FD), Color(0xFF1565C0)),
  (Color(0xFFFCE4EC), Color(0xFFC2185B)),
  (Color(0xFFE8F5E9), Color(0xFF2E7D32)),
  (Color(0xFFFFF3E0), Color(0xFFE65100)),
  (Color(0xFFF3E5F5), Color(0xFF6A1B9A)),
  (Color(0xFFE0F2F1), Color(0xFF00695C)),
  (Color(0xFFFFF8E1), Color(0xFF795548)),
  (Color(0xFFECE8E3), Color(0xFF3E2723)),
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

class _InitialsAvatar extends StatelessWidget {
  const _InitialsAvatar({required this.name});

  final String name;
  static const double size = 36;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = _avatarColors(name);
    return CircleAvatar(
      radius: size / 2,
      backgroundColor: bg,
      child: Text(
        _initials(name),
        style: TextStyle(
          color: fg,
          fontWeight: FontWeight.w700,
          fontSize: 13,
        ),
      ),
    );
  }
}

abstract class _LeadSummary {
  String get name;
  String? get businessType;
  LeadStatus? get status;
}

extension on Lead {
  _LeadSummary get _asSummary => _DbLeadSummary(this);
}

class _DbLeadSummary implements _LeadSummary {
  const _DbLeadSummary(this._lead);
  final Lead _lead;
  @override
  String get name => _lead.name;
  @override
  String? get businessType => _lead.businessType;
  @override
  LeadStatus? get status => LeadStatus.fromDb(_lead.status);
}

class _DraftSummaryLead implements _LeadSummary {
  const _DraftSummaryLead(this._draft);
  final LeadDraft _draft;
  @override
  String get name => _draft.name.isEmpty ? '(no name)' : _draft.name;
  @override
  String? get businessType =>
      (_draft.businessType?.isEmpty ?? true) ? null : _draft.businessType;
  @override
  LeadStatus? get status => null;
}
