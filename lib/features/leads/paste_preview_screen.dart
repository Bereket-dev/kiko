import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/lead_status.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_content_container.dart';
import '../../core/widgets/app_status_pill.dart';
import '../../features/parser/lead_text_parser.dart';
import '../../features/parser/phone_normalizer.dart';
import '../../l10n/app_localizations.dart';
import 'add_edit_lead_screen.dart';
import 'lead_draft.dart';
import 'sections_crud_widget.dart';
import 'status_chip.dart';

// ─────────────────────────────────────────────────────────────────────────────
// PastePreviewScreen
// ─────────────────────────────────────────────────────────────────────────────
//
// Spec requirement (Phase 5):
// - Top: collapsible raw-text card with Paste from clipboard and Clear buttons.
//   Text field has max height and scrolls inside itself.
// - Below: "Detected" cards for name, business type, phones, and sections.
//   Phones appear as chips; invalid numbers flagged "Not valid" and removable.
//   Sections are editable blocks that can be added, removed and reordered.
// - Persistence note: "Everything here is editable. Your edits are kept when you continue."
//   Editing raw text shows Re-parse button; confirms before replacing edited fields.
//   Going back from Add/Edit preserves preview state.
// - Sticky bottom bar with Continue (allowed when name or >=1 phone is present).
// - Designed states: empty clipboard, nothing detected, parse error with retry.
// ─────────────────────────────────────────────────────────────────────────────

class PastePreviewScreen extends ConsumerStatefulWidget {
  const PastePreviewScreen({super.key});

  @override
  ConsumerState<PastePreviewScreen> createState() => _PastePreviewScreenState();
}

class _PastePreviewScreenState extends ConsumerState<PastePreviewScreen> {
  final _parser = LeadTextParser();
  final _normalizer = const PhoneNormalizer();

  final _rawTextCtrl = TextEditingController();
  final _rawScrollCtrl = ScrollController();

  bool _isRawTextCollapsed = false;
  bool _hasParsed = false;
  bool _userEditedParsedFields = false;
  bool _parseError = false;
  String? _parseErrorMessage;

  // Track the text that was last parsed, so we know if user edited raw text
  String _lastParsedRawText = '';

  // Parsed field controllers
  late TextEditingController _nameCtrl;
  late TextEditingController _businessTypeCtrl;
  late TextEditingController _notesCtrl;
  LeadStatus _status = LeadStatus.newLead;

  List<_EditablePhone> _phones = [];
  List<_EditableSection> _sections = [];

  // Phone regex to find phone-like candidate runs in text
  static final _candidatePhoneRe = RegExp(
    r'(?<![a-zA-Z\d])(\+?[\d][\d\s\-().]{5,20})(?![a-zA-Z\d])',
  );

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController();
    _businessTypeCtrl = TextEditingController();
    _notesCtrl = TextEditingController();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _tryPasteFromClipboard(silentOnEmpty: true);
    });
  }

  @override
  void dispose() {
    _rawTextCtrl.dispose();
    _rawScrollCtrl.dispose();
    _nameCtrl.dispose();
    _businessTypeCtrl.dispose();
    _notesCtrl.dispose();
    for (final s in _sections) {
      s.dispose();
    }
    super.dispose();
  }

  void _markEdited() {
    if (!_userEditedParsedFields) {
      setState(() => _userEditedParsedFields = true);
    }
  }

  // ── Clipboard operations ───────────────────────────────────────────────────

  Future<void> _tryPasteFromClipboard({bool silentOnEmpty = false}) async {
    final l10n = AppLocalizations.of(context);
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final clipText = data?.text?.trim();

    if (clipText != null && clipText.isNotEmpty) {
      _rawTextCtrl.text = clipText;
      _parseText();
    } else if (!silentOnEmpty && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.emptyClipboardMessage),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  void _clearRawText() {
    _rawTextCtrl.clear();
    setState(() {
      _lastParsedRawText = '';
      _hasParsed = false;
      _parseError = false;
      _userEditedParsedFields = false;
      _nameCtrl.clear();
      _businessTypeCtrl.clear();
      _notesCtrl.clear();
      _status = LeadStatus.newLead;
      _phones.clear();
      for (final s in _sections) {
        s.dispose();
      }
      _sections.clear();
    });
  }

  // ── Parsing ────────────────────────────────────────────────────────────────

  Future<void> _handleReparseTap() async {
    if (_userEditedParsedFields) {
      final l10n = AppLocalizations.of(context);
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(l10n.reparseConfirmTitle),
          content: Text(l10n.reparseConfirmMessage),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(l10n.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(l10n.reparse),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }
    _parseText();
  }

  void _parseText() {
    final text = _rawTextCtrl.text.trim();
    if (text.isEmpty) {
      setState(() {
        _hasParsed = false;
        _parseError = false;
      });
      return;
    }

    try {
      final parsed = _parser.parse(text);

      // Collect detected phones from parser
      final phoneEntries = <_EditablePhone>[];
      final seenE164s = <String>{};

      for (final p in parsed.phones) {
        phoneEntries.add(_EditablePhone(
          raw: p.raw,
          e164: p.e164,
          isValid: true,
        ));
        seenE164s.add(p.e164);
      }

      // Check raw text for invalid phone candidates that the parser skipped
      for (final match in _candidatePhoneRe.allMatches(text)) {
        final rawCandidate = match.group(1)?.trim();
        if (rawCandidate == null) continue;
        final normalized = _normalizer.tryNormalize(rawCandidate);
        if (normalized == null) {
          // It looks like a phone candidate but fails normalization
          final isAlreadyAdded = phoneEntries.any((ep) => ep.raw == rawCandidate);
          if (!isAlreadyAdded) {
            phoneEntries.add(_EditablePhone(
              raw: rawCandidate,
              e164: rawCandidate,
              isValid: false,
            ));
          }
        }
      }

      // Clear earlier sections
      for (final s in _sections) {
        s.dispose();
      }

      final newSections = parsed.sections
          .where((s) => s.title.trim().isNotEmpty)
          .map((s) => _EditableSection(
                title: s.title,
                body: s.body,
              ))
          .toList();

      setState(() {
        _hasParsed = true;
        _parseError = false;
        _parseErrorMessage = null;
        _lastParsedRawText = text;
        _userEditedParsedFields = false;

        _nameCtrl.text = parsed.name ?? '';
        _businessTypeCtrl.text = parsed.businessType ?? '';
        _notesCtrl.text = parsed.remainingBody;
        _phones = phoneEntries;
        _sections = newSections;
      });
    } catch (e) {
      setState(() {
        _hasParsed = true;
        _parseError = true;
        _parseErrorMessage = e.toString();
      });
    }
  }

  // ── Phone operations ───────────────────────────────────────────────────────

  void _removePhoneAt(int index) {
    setState(() {
      _phones.removeAt(index);
      _markEdited();
    });
  }

  Future<void> _showAddPhoneDialog() async {
    final l10n = AppLocalizations.of(context);
    final ctrl = TextEditingController();
    final added = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.phonesLabel),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.phone,
          autofocus: true,
          decoration: InputDecoration(
            labelText: l10n.phonesLabel,
            hintText: 'e.g. 0911 234 567',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () {
              final text = ctrl.text.trim();
              if (text.isNotEmpty) Navigator.of(ctx).pop(text);
            },
            child: Text(l10n.confirm),
          ),
        ],
      ),
    );

    if (added != null && added.isNotEmpty) {
      final normalized = _normalizer.tryNormalize(added);
      setState(() {
        _phones.add(_EditablePhone(
          raw: added,
          e164: normalized ?? added,
          isValid: normalized != null,
        ));
        _markEdited();
      });
    }
  }

  // ── Section operations ─────────────────────────────────────────────────────

  void _addSection() {
    setState(() {
      _sections.add(_EditableSection(title: '', body: ''));
      _markEdited();
    });
  }

  void _removeSectionAt(int index) {
    setState(() {
      final removed = _sections.removeAt(index);
      removed.dispose();
      _markEdited();
    });
  }

  void _moveSectionUp(int index) {
    if (index <= 0) return;
    setState(() {
      final item = _sections.removeAt(index);
      _sections.insert(index - 1, item);
      _markEdited();
    });
  }

  void _moveSectionDown(int index) {
    if (index >= _sections.length - 1) return;
    setState(() {
      final item = _sections.removeAt(index);
      _sections.insert(index + 1, item);
      _markEdited();
    });
  }

  // ── Navigation ─────────────────────────────────────────────────────────────

  bool get _canContinue {
    if (!_hasParsed || _parseError) return false;
    final hasName = _nameCtrl.text.trim().isNotEmpty;
    final hasPhones = _phones.where((p) => p.isValid).isNotEmpty;
    // Continue is allowed if there is a name or at least one valid phone
    return hasName || hasPhones;
  }

  void _proceedToSave() {
    final validPhones = _phones.where((p) => p.isValid).toList();
    final draft = LeadDraft(
      name: _nameCtrl.text.trim(),
      businessType: _businessTypeCtrl.text.trim().isEmpty
          ? null
          : _businessTypeCtrl.text.trim(),
      status: _status,
      notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
      phones: validPhones
          .asMap()
          .entries
          .map((e) => PhoneEntry(
                raw: e.value.e164,
                isPrimary: e.key == 0,
              ))
          .toList(),
      sections: _sections
          .map((s) => SectionEntry(
                title: s.titleCtrl.text.trim(),
                body: s.bodyCtrl.text.trim(),
              ))
          .where((s) => s.title.isNotEmpty || s.body.isNotEmpty)
          .toList(),
    );

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AddEditLeadScreen(initialDraft: draft),
      ),
    );
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    final rawTextCurrent = _rawTextCtrl.text.trim();
    final rawTextChangedAfterParse =
        _hasParsed && rawTextCurrent != _lastParsedRawText;

    final isNothingDetected = _hasParsed &&
        !_parseError &&
        _nameCtrl.text.trim().isEmpty &&
        _businessTypeCtrl.text.trim().isEmpty &&
        _phones.isEmpty &&
        _sections.isEmpty;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.pasteLead),
      ),
      resizeToAvoidBottomInset: true,
      body: AppContentContainer(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.md,
            AppSpacing.md,
            100, // Space for sticky bottom bar
          ),
          children: [
            // ── Top: Collapsible Raw-Text Card ───────────────────────────────
            _buildRawTextCard(
              context: context,
              l10n: l10n,
              theme: theme,
              rawTextChangedAfterParse: rawTextChangedAfterParse,
            ),
            const SizedBox(height: AppSpacing.md),

            // ── Parse Error State ────────────────────────────────────────────
            if (_parseError) ...[
              _buildParseErrorCard(context, l10n, cs),
              const SizedBox(height: AppSpacing.md),
            ],

            // ── Nothing Detected State ───────────────────────────────────────
            if (isNothingDetected) ...[
              _buildNothingDetectedCard(context, l10n, cs),
              const SizedBox(height: AppSpacing.md),
            ],

            // ── Persistence Notice Banner ────────────────────────────────────
            if (_hasParsed && !_parseError) ...[
              _buildPersistenceBanner(context, l10n, cs),
              const SizedBox(height: AppSpacing.md),
            ],

            // ── Detected Cards ───────────────────────────────────────────────
            if (_hasParsed && !_parseError) ...[
              _buildDetectedFields(context, l10n, theme),
            ],
          ],
        ),
      ),
      bottomNavigationBar: _buildStickyBottomBar(context, l10n, cs),
    );
  }

  // ── Widgets ────────────────────────────────────────────────────────────────

  Widget _buildRawTextCard({
    required BuildContext context,
    required AppLocalizations l10n,
    required ThemeData theme,
    required bool rawTextChangedAfterParse,
  }) {
    final cs = theme.colorScheme;
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header row with title & actions
          Row(
            children: [
              Icon(Icons.notes_rounded, size: 20, color: cs.primary),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  l10n.rawTextCardTitle,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              // Paste button
              IconButton(
                tooltip: l10n.pasteFromClipboard,
                icon: const Icon(Icons.content_paste_rounded, size: 20),
                onPressed: () => _tryPasteFromClipboard(silentOnEmpty: false),
                visualDensity: VisualDensity.compact,
              ),
              // Clear button
              if (_rawTextCtrl.text.isNotEmpty)
                IconButton(
                  tooltip: l10n.clear,
                  icon: const Icon(Icons.clear_rounded, size: 20),
                  onPressed: _clearRawText,
                  visualDensity: VisualDensity.compact,
                ),
              // Collapse / Expand toggle
              IconButton(
                tooltip: _isRawTextCollapsed
                    ? l10n.expandRawText
                    : l10n.collapseRawText,
                icon: Icon(
                  _isRawTextCollapsed
                      ? Icons.expand_more_rounded
                      : Icons.expand_less_rounded,
                  size: 22,
                ),
                onPressed: () =>
                    setState(() => _isRawTextCollapsed = !_isRawTextCollapsed),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),

          if (!_isRawTextCollapsed) ...[
            const SizedBox(height: AppSpacing.sm),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 160),
              child: Scrollbar(
                controller: _rawScrollCtrl,
                thumbVisibility: true,
                child: TextField(
                  controller: _rawTextCtrl,
                  scrollController: _rawScrollCtrl,
                  maxLines: null,
                  keyboardType: TextInputType.multiline,
                  textAlignVertical: TextAlignVertical.top,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    hintText:
                        'e.g.\nAbebe Kebede\n0911 234 567\nBusiness: Retailer\n\nMerkato, Addis Ababa',
                    border: OutlineInputBorder(),
                    contentPadding: EdgeInsets.all(AppSpacing.sm),
                    alignLabelWithHint: true,
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),

            // Action row: Re-parse or Parse button
            if (_rawTextCtrl.text.trim().isNotEmpty)
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  FilledButton.icon(
                    icon: Icon(
                      _hasParsed
                          ? Icons.refresh_rounded
                          : Icons.search_rounded,
                      size: 18,
                    ),
                    label: Text(l10n.reparse),
                    onPressed: _hasParsed ? _handleReparseTap : _parseText,
                  ),
                ],
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildPersistenceBanner(
    BuildContext context,
    AppLocalizations l10n,
    ColorScheme cs,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: cs.secondaryContainer.withValues(alpha: 0.35),
        borderRadius: AppRadii.borderMd,
        border: Border.all(
          color: cs.secondary.withValues(alpha: 0.4),
        ),
      ),
      child: Row(
        children: [
          Icon(Icons.edit_note_rounded, size: 20, color: cs.secondary),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              l10n.everythingEditableNotice,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: cs.onSecondaryContainer,
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildParseErrorCard(
    BuildContext context,
    AppLocalizations l10n,
    ColorScheme cs,
  ) {
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        children: [
          Icon(Icons.error_outline_rounded, size: 36, color: cs.error),
          const SizedBox(height: AppSpacing.xs),
          Text(
            l10n.parseErrorMessage,
            style: Theme.of(context)
                .textTheme
                .bodyMedium
                ?.copyWith(color: cs.error),
            textAlign: TextAlign.center,
          ),
          if (_parseErrorMessage != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              _parseErrorMessage!,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: cs.error.withValues(alpha: 0.8),
                  ),
              textAlign: TextAlign.center,
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          FilledButton.icon(
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: Text(l10n.retry),
            onPressed: _parseText,
          ),
        ],
      ),
    );
  }

  Widget _buildNothingDetectedCard(
    BuildContext context,
    AppLocalizations l10n,
    ColorScheme cs,
  ) {
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        children: [
          Icon(Icons.search_off_rounded, size: 28, color: cs.secondary),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.nothingDetectedTitle,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
                const SizedBox(height: 2),
                Text(
                  l10n.nothingDetectedMessage,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDetectedFields(
    BuildContext context,
    AppLocalizations l10n,
    ThemeData theme,
  ) {
    final cs = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ── Name & Business Type Card ────────────────────────────────────────
        AppCard(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.detectedFieldsTitle,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: _nameCtrl,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                  labelText: l10n.nameLabel,
                  prefixIcon: const Icon(Icons.person_outline_rounded),
                  border: const OutlineInputBorder(),
                ),
                onChanged: (_) => _markEdited(),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: _businessTypeCtrl,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                  labelText: l10n.businessTypeLabel,
                  prefixIcon: const Icon(Icons.business_center_outlined),
                  border: const OutlineInputBorder(),
                ),
                onChanged: (_) => _markEdited(),
              ),
              const SizedBox(height: AppSpacing.md),
              InkWell(
                onTap: () async {
                  final picked = await StatusPickerBottomSheet.show(
                    context,
                    _status,
                  );
                  if (picked != null) {
                    setState(() {
                      _status = picked;
                      _markEdited();
                    });
                  }
                },
                borderRadius: AppRadii.borderMd,
                child: InputDecorator(
                  decoration: InputDecoration(
                    labelText: l10n.statusLabel,
                    border: const OutlineInputBorder(),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      AppStatusPill(status: _status),
                      const Icon(Icons.arrow_drop_down_rounded),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),

        // ── Phones Card ──────────────────────────────────────────────────────
        AppCard(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    l10n.phonesLabel,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  ActionChip(
                    avatar: const Icon(Icons.add_rounded, size: 16),
                    label: Text(l10n.confirm),
                    visualDensity: VisualDensity.compact,
                    onPressed: _showAddPhoneDialog,
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              if (_phones.isEmpty)
                Text(
                  'No phones detected.',
                  style: theme.textTheme.bodySmall?.copyWith(color: cs.outline),
                )
              else
                Wrap(
                  spacing: AppSpacing.xs + 2,
                  runSpacing: AppSpacing.xs,
                  children: _phones.asMap().entries.map((entry) {
                    final i = entry.key;
                    final ph = entry.value;
                    final isPrimary = i == 0;

                    if (!ph.isValid) {
                      return InputChip(
                        avatar: Icon(
                          Icons.error_outline_rounded,
                          size: 16,
                          color: cs.error,
                        ),
                        label: Text(
                          '${l10n.notValidPhone}: ${ph.raw}',
                          style: TextStyle(
                            color: cs.error,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        backgroundColor: cs.errorContainer.withValues(alpha: 0.35),
                        deleteIcon: const Icon(Icons.close_rounded, size: 16),
                        deleteIconColor: cs.error,
                        onDeleted: () => _removePhoneAt(i),
                      );
                    }

                    return InputChip(
                      avatar: Icon(
                        isPrimary
                            ? Icons.star_rounded
                            : Icons.phone_outlined,
                        size: 16,
                        color: isPrimary ? cs.primary : null,
                      ),
                      label: Text(
                        ph.e164,
                        style: TextStyle(
                          fontWeight:
                              isPrimary ? FontWeight.bold : FontWeight.normal,
                        ),
                      ),
                      selected: isPrimary,
                      showCheckmark: false,
                      deleteIcon: const Icon(Icons.close_rounded, size: 16),
                      onDeleted: () => _removePhoneAt(i),
                    );
                  }).toList(),
                ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),

        // ── Sections Card ────────────────────────────────────────────────────
        AppCard(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    l10n.sectionsLabel,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  TextButton.icon(
                    icon: const Icon(Icons.add_rounded, size: 16),
                    label: Text(l10n.addSection),
                    onPressed: _addSection,
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              if (_sections.isEmpty)
                Text(
                  'No custom sections.',
                  style: theme.textTheme.bodySmall?.copyWith(color: cs.outline),
                )
              else
                ..._sections.asMap().entries.map((e) {
                  final i = e.key;
                  final s = e.value;
                  return _buildSectionItem(
                    context: context,
                    index: i,
                    section: s,
                    l10n: l10n,
                    theme: theme,
                  );
                }),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),

        // ── Notes Card ───────────────────────────────────────────────────────
        if (_notesCtrl.text.isNotEmpty) ...[
          AppCard(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.notesLabel,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  controller: _notesCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                    contentPadding: EdgeInsets.all(AppSpacing.sm),
                  ),
                  onChanged: (_) => _markEdited(),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildSectionItem({
    required BuildContext context,
    required int index,
    required _EditableSection section,
    required AppLocalizations l10n,
    required ThemeData theme,
  }) {
    final cs = theme.colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: AppRadii.borderMd,
        border: Border.all(
          color: cs.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Section ${index + 1}',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: cs.primary,
                  ),
                ),
              ),
              // Move Up
              IconButton(
                tooltip: l10n.moveUp,
                icon: const Icon(Icons.arrow_upward_rounded, size: 18),
                onPressed: index > 0 ? () => _moveSectionUp(index) : null,
                visualDensity: VisualDensity.compact,
              ),
              // Move Down
              IconButton(
                tooltip: l10n.moveDown,
                icon: const Icon(Icons.arrow_downward_rounded, size: 18),
                onPressed: index < _sections.length - 1
                    ? () => _moveSectionDown(index)
                    : null,
                visualDensity: VisualDensity.compact,
              ),
              // Delete
              IconButton(
                tooltip: l10n.delete,
                icon: Icon(Icons.delete_outline_rounded,
                    size: 18, color: cs.error),
                onPressed: () => _removeSectionAt(index),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          TextField(
            controller: section.titleCtrl,
            decoration: InputDecoration(
              labelText: l10n.sectionTitleHint,
              isDense: true,
              border: const OutlineInputBorder(),
            ),
            onChanged: (_) => _markEdited(),
          ),
          const SizedBox(height: AppSpacing.xs),
          TextField(
            controller: section.bodyCtrl,
            maxLines: 2,
            decoration: InputDecoration(
              labelText: l10n.sectionBodyHint,
              isDense: true,
              border: const OutlineInputBorder(),
            ),
            onChanged: (_) => _markEdited(),
          ),
        ],
      ),
    );
  }

  Widget _buildStickyBottomBar(
    BuildContext context,
    AppLocalizations l10n,
    ColorScheme cs,
  ) {
    return SafeArea(
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: cs.surface,
          border: Border(
            top: BorderSide(
              color: cs.outlineVariant.withValues(alpha: 0.4),
            ),
          ),
        ),
        child: FilledButton.icon(
          icon: const Icon(Icons.arrow_forward_rounded, size: 18),
          label: Text(l10n.continueButton),
          onPressed: _canContinue ? _proceedToSave : null,
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Supporting models
// ─────────────────────────────────────────────────────────────────────────────

class _EditablePhone {
  _EditablePhone({
    required this.raw,
    required this.e164,
    required this.isValid,
  });

  String raw;
  String e164;
  bool isValid;
}

class _EditableSection {
  _EditableSection({required this.title, required this.body})
      : titleCtrl = TextEditingController(text: title),
        bodyCtrl = TextEditingController(text: body);

  final String title;
  final String body;
  final TextEditingController titleCtrl;
  final TextEditingController bodyCtrl;

  void dispose() {
    titleCtrl.dispose();
    bodyCtrl.dispose();
  }
}
