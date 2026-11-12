import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../app/providers.dart';
import '../../core/models/lead_status.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/secure_flag.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_status_pill.dart';
import '../../features/parser/phone_normalizer.dart';
import 'duplicate_detection_dialog.dart';
import 'lead_draft.dart';
import 'merge_lead_screen.dart';
import 'sections_crud_widget.dart';

// ─────────────────────────────────────────────────────────────────────────────
// AddEditLeadScreen
// ─────────────────────────────────────────────────────────────────────────────

class AddEditLeadScreen extends ConsumerStatefulWidget {
  const AddEditLeadScreen({
    super.key,
    this.editLeadId,
    this.prefillPhone,
    this.initialDraft,
  });

  /// null → Add mode; non-null → Edit mode.
  final String? editLeadId;

  /// Pre-fill first phone (from native overlay intent).
  final String? prefillPhone;

  /// Pre-filled draft from paste preview.
  final LeadDraft? initialDraft;

  bool get isEdit => editLeadId != null;

  @override
  ConsumerState<AddEditLeadScreen> createState() => _AddEditLeadScreenState();
}

class _AddEditLeadScreenState extends ConsumerState<AddEditLeadScreen> {
  final _formKey = GlobalKey<FormState>();
  final _normalizer = const PhoneNormalizer();
  final _picker = ImagePicker();

  late LeadDraft _draft;
  late TextEditingController _nameCtrl;
  late TextEditingController _businessTypeCtrl;
  late TextEditingController _notesCtrl;
  final List<TextEditingController> _phoneCtrlList = [];
  final List<File> _newImages = [];
  bool _loading = false;
  bool _initialised = false;
  bool _hasUnsavedChanges = false;

  @override
  void initState() {
    super.initState();
    _draft = widget.initialDraft ??
        LeadDraft(
          phones: widget.prefillPhone != null
              ? [PhoneEntry(raw: widget.prefillPhone!, isPrimary: true)]
              : [],
        );
    if (_draft.phones.isEmpty) {
      _draft.phones.add(PhoneEntry(raw: '', isPrimary: true));
    }
    _nameCtrl = TextEditingController(text: _draft.name);
    _businessTypeCtrl = TextEditingController(text: _draft.businessType ?? '');
    _notesCtrl = TextEditingController(text: _draft.notes ?? '');

    _nameCtrl.addListener(_markDirty);
    _businessTypeCtrl.addListener(_markDirty);
    _notesCtrl.addListener(_markDirty);

    _rebuildPhoneControllers();
  }

  void _markDirty() {
    if (!_hasUnsavedChanges && mounted) {
      setState(() => _hasUnsavedChanges = true);
    }
  }

  void _rebuildPhoneControllers() {
    for (final c in _phoneCtrlList) {
      c.dispose();
    }
    _phoneCtrlList.clear();
    for (final ph in _draft.phones) {
      final ctrl = TextEditingController(text: ph.raw);
      ctrl.addListener(_markDirty);
      _phoneCtrlList.add(ctrl);
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _businessTypeCtrl.dispose();
    _notesCtrl.dispose();
    for (final c in _phoneCtrlList) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadExistingLead(String id) async {
    if (_initialised) return;
    _initialised = true;
    final repo = ref.read(leadsRepositoryProvider);
    final lead = await repo.getLeadById(id);
    if (lead == null || !mounted) return;

    final phones = await repo.getPhonesForLead(id);
    final sections = await repo.getSectionsForLead(id);
    final images = await repo.getImagesForLead(id);

    setState(() {
      _draft = LeadDraft(
        name: lead.name,
        businessType: lead.businessType,
        status: LeadStatus.fromDb(lead.status),
        notes: lead.notes,
        phones: phones.isNotEmpty
            ? phones
                .map((p) => PhoneEntry(
                      raw: p.e164,
                      label: p.label,
                      isPrimary: p.isPrimary,
                    ))
                .toList()
            : [PhoneEntry(raw: '', isPrimary: true)],
        sections: sections
            .map((s) => SectionEntry(title: s.title, body: s.body))
            .toList(),
        existingImagePaths: images.map((i) => i.filePath).toList(),
      );
      _nameCtrl.text = _draft.name;
      _businessTypeCtrl.text = _draft.businessType ?? '';
      _notesCtrl.text = _draft.notes ?? '';
      _rebuildPhoneControllers();
      _hasUnsavedChanges = false;
    });
  }

  Future<bool> _onWillPop() async {
    if (!_hasUnsavedChanges) return true;

    final discard = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Discard changes?'),
        content: const Text(
          'You have unsaved changes. Are you sure you want to discard them?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Keep Editing'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );

    return discard == true;
  }

  @override
  Widget build(BuildContext context) {
    if (widget.isEdit && !_initialised) {
      _loadExistingLead(widget.editLeadId!);
    }

    final businessTypesAsync = ref.watch(businessTypesProvider);
    final flagSecure = ref.watch(appSettingsProvider).flagSecureEnabled;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return SecureFlagScope(
      enabled: flagSecure,
      child: PopScope(
        canPop: !_hasUnsavedChanges,
        onPopInvokedWithResult: (didPop, result) async {
          if (didPop) return;
          final shouldPop = await _onWillPop();
          if (shouldPop && context.mounted) {
            setState(() => _hasUnsavedChanges = false);
            context.pop();
          }
        },
        child: Scaffold(
          appBar: AppBar(
            title: Text(widget.isEdit ? 'Edit Lead' : 'Add Lead'),
            actions: [
              if (_hasUnsavedChanges)
                IconButton(
                  icon: const Icon(Icons.check_rounded),
                  tooltip: 'Save',
                  onPressed: _loading ? null : _save,
                ),
            ],
          ),
          body: Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.md,
                AppSpacing.lg,
                100, // Bottom padding so sticky bar never obscures form fields
              ),
              children: [
                // ── Lead Name ───────────────────────────────────────────────
                TextFormField(
                  controller: _nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Name *',
                    hintText: 'e.g. Bethlehem Tilahun',
                    prefixIcon: Icon(Icons.person_outline_rounded),
                  ),
                  textCapitalization: TextCapitalization.words,
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? 'Name is required'
                      : null,
                ),
                const SizedBox(height: AppSpacing.md),

                // ── Business Type Autocomplete ──────────────────────────────
                _BusinessTypeField(
                  controller: _businessTypeCtrl,
                  businessTypesAsync: businessTypesAsync,
                ),
                const SizedBox(height: AppSpacing.md),

                // ── Status Picker (Direct sheet selection) ──────────────────
                InkWell(
                  onTap: () async {
                    final picked = await AppStatusPickerSheet.show(
                      context,
                      _draft.status,
                    );
                    if (picked != null && picked != _draft.status) {
                      setState(() {
                        _draft.status = picked;
                        _markDirty();
                      });
                    }
                  },
                  borderRadius: AppRadii.borderMd,
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Status',
                      prefixIcon: Icon(Icons.swap_horiz_rounded),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        AppStatusPill(status: _draft.status, compact: true),
                        const Icon(Icons.keyboard_arrow_down_rounded),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),

                // ── Phones Field (survives 320dp, Primary chip + 1 overflow menu)
                _PhonesField(
                  phones: _draft.phones,
                  controllers: _phoneCtrlList,
                  onAdd: () {
                    setState(() {
                      _draft.phones.add(PhoneEntry(raw: ''));
                      final ctrl = TextEditingController();
                      ctrl.addListener(_markDirty);
                      _phoneCtrlList.add(ctrl);
                      _markDirty();
                    });
                  },
                  onMakePrimary: (index) {
                    setState(() {
                      for (var i = 0; i < _draft.phones.length; i++) {
                        _draft.phones[i].isPrimary = (i == index);
                      }
                      _markDirty();
                    });
                  },
                  onRemove: (index) {
                    if (_draft.phones.length <= 1) return;
                    setState(() {
                      final wasPrimary = _draft.phones[index].isPrimary;
                      _draft.phones.removeAt(index);
                      _phoneCtrlList[index].dispose();
                      _phoneCtrlList.removeAt(index);
                      if (wasPrimary && _draft.phones.isNotEmpty) {
                        _draft.phones.first.isPrimary = true;
                      }
                      _markDirty();
                    });
                  },
                ),
                const SizedBox(height: AppSpacing.lg),

                // ── Lead Notes ──────────────────────────────────────────────
                TextFormField(
                  controller: _notesCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Notes',
                    hintText: 'Customer preferences, quotes, follow-up notes…',
                    prefixIcon: Icon(Icons.notes_rounded),
                    alignLabelWithHint: true,
                  ),
                  maxLines: 3,
                  textCapitalization: TextCapitalization.sentences,
                ),
                const SizedBox(height: AppSpacing.lg),

                // ── Images (up to 3 images with thumbnails + remove buttons)
                _ImagesField(
                  existingPaths: _draft.existingImagePaths,
                  newImages: _newImages,
                  onPick: _pickImage,
                  onRemoveExisting: (i) {
                    setState(() {
                      _draft.existingImagePaths.removeAt(i);
                      _markDirty();
                    });
                  },
                  onRemoveNew: (i) {
                    setState(() {
                      _newImages.removeAt(i);
                      _markDirty();
                    });
                  },
                ),
                const SizedBox(height: AppSpacing.lg),

                // ── Custom Sections (Edited inline, NO nested dialogs) ───────
                _InlineSectionsField(
                  sections: _draft.sections,
                  onAdd: () {
                    setState(() {
                      _draft.sections.add(SectionEntry(title: '', body: ''));
                      _markDirty();
                    });
                  },
                  onTitleChanged: (i, text) {
                    _draft.sections[i].title = text;
                    _markDirty();
                  },
                  onBodyChanged: (i, text) {
                    _draft.sections[i].body = text;
                    _markDirty();
                  },
                  onRemove: (i) {
                    setState(() {
                      _draft.sections.removeAt(i);
                      _markDirty();
                    });
                  },
                ),
              ],
            ),
          ),

          // ── Sticky Bottom Save Bar (Stays visible above keyboard) ──────────
          bottomNavigationBar: SafeArea(
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: AppSpacing.sm,
              ),
              decoration: BoxDecoration(
                color: cs.surface,
                border: Border(
                  top: BorderSide(
                    color: cs.outlineVariant.withValues(alpha: 0.5),
                    width: 1,
                  ),
                ),
              ),
              child: SizedBox(
                height: 48,
                child: FilledButton(
                  onPressed: _loading ? null : _save,
                  child: _loading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(widget.isEdit ? 'Save Changes' : 'Save Lead'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ── Image picking ─────────────────────────────────────────────────────────

  Future<void> _pickImage() async {
    final total = _draft.existingImagePaths.length + _newImages.length;
    if (total >= 3) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Maximum 3 images per lead')),
      );
      return;
    }
    final picked = await _picker.pickImage(source: ImageSource.gallery);
    if (picked != null) {
      setState(() {
        _newImages.add(File(picked.path));
        _markDirty();
      });
    }
  }

  // ── Save ──────────────────────────────────────────────────────────────────

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    // Sync phone controllers → draft.
    for (var i = 0; i < _phoneCtrlList.length; i++) {
      if (i < _draft.phones.length) {
        _draft.phones[i].raw = _phoneCtrlList[i].text;
      }
    }

    // Validate phone formats.
    bool phoneError = false;
    for (final ph in _draft.phones) {
      if (ph.raw.trim().isEmpty) continue;
      final e164 = _normalizer.tryNormalize(ph.raw);
      if (e164 == null) {
        ph.errorText = 'Invalid number';
        phoneError = true;
      } else {
        ph.errorText = null;
      }
    }
    if (phoneError) {
      setState(() {});
      return;
    }

    setState(() => _loading = true);
    try {
      await _doSave();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error saving: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _doSave() async {
    final repo = ref.read(leadsRepositoryProvider);
    final imageService = ref.read(imageServiceProvider);
    final lookupService = ref.read(lookupIndexServiceProvider);

    final name = _nameCtrl.text.trim();
    final businessType = _businessTypeCtrl.text.trim().isEmpty
        ? null
        : _businessTypeCtrl.text.trim();
    final notes =
        _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim();

    // Sync + normalize phones.
    for (var i = 0; i < _phoneCtrlList.length; i++) {
      if (i < _draft.phones.length) {
        _draft.phones[i].raw = _phoneCtrlList[i].text;
      }
    }
    final validPhones = _draft.phones
        .where((p) => p.raw.trim().isNotEmpty)
        .map((p) {
          final e164 = _normalizer.tryNormalize(p.raw) ?? p.raw;
          return (e164: e164, label: p.label, isPrimary: p.isPrimary);
        })
        .toList();

    // Ensure at least one phone is primary if phones are present
    if (validPhones.isNotEmpty && !validPhones.any((p) => p.isPrimary)) {
      validPhones[0] = (
        e164: validPhones[0].e164,
        label: validPhones[0].label,
        isPrimary: true,
      );
    }

    final sections = _draft.sections
        .where((s) => s.title.trim().isNotEmpty || s.body.trim().isNotEmpty)
        .map((s) => (title: s.title.trim(), body: s.body.trim()))
        .toList();

    // ── Duplicate detection (Add mode only; Edit mode skips own phones) ──
    final e164s = validPhones.map((p) => p.e164).toList();
    final duplicates = await repo.findDuplicatesByPhones(
      e164s,
      excludeLeadId: widget.editLeadId,
    );

    if (duplicates.isNotEmpty && mounted) {
      final allExistingE164s = <String>{};
      for (final dup in duplicates) {
        final phones = await repo.getPhonesForLead(dup.id);
        allExistingE164s.addAll(phones.map((p) => p.e164));
      }
      final draftE164s = e164s.toSet();
      final canSaveAsSeparate =
          draftE164s.intersection(allExistingE164s).isEmpty;

      if (!mounted) return;
      final result = await DuplicateDetectionDialog.show(
        context,
        draft: _draft,
        duplicates: duplicates,
        canSaveAsSeparate: canSaveAsSeparate,
      );

      switch (result.action) {
        case DuplicateAction.cancel:
          return;

        case DuplicateAction.keepExisting:
          if (mounted) context.pop();
          return;

        case DuplicateAction.saveAsSeparate:
          break;

        case DuplicateAction.reviewAndMerge:
          final targetId = result.chosenTargetLeadId!;
          final targetLead = await repo.getLeadById(targetId);
          if (targetLead == null || !mounted) return;

          final existingPhones = await repo.getPhonesForLead(targetId);
          final existingSections = await repo.getSectionsForLead(targetId);

          _draft.name = name;
          _draft.businessType = businessType;
          _draft.notes = notes;

          if (!mounted) return;
          await Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => MergeLeadScreen(
                targetLead: targetLead,
                existingPhones: existingPhones,
                existingSections: existingSections,
                draft: _draft,
                draftPhones: validPhones,
                draftSections: sections,
              ),
            ),
          );
          return;
      }
    }

    // ── No conflict (or user chose Save as separate) → persist normally ──
    final source = widget.initialDraft != null ? 'PASTE' : 'MANUAL';

    String leadId;
    if (widget.isEdit) {
      final saved = await repo.updateLead(
        widget.editLeadId!,
        name: Value(name),
        businessType: Value(businessType),
        status: Value(_draft.status.dbValue),
        notes: Value(notes),
      );
      await repo.replaceAllPhones(widget.editLeadId!, validPhones);
      await repo.replaceAllSections(widget.editLeadId!, sections);
      leadId = saved.id;
    } else {
      final saved = await repo.createLead(
        name: name,
        businessType: businessType,
        status: _draft.status.dbValue,
        source: source,
        notes: notes,
        phones: validPhones,
        sections: sections,
      );
      leadId = saved.id;
    }

    // Process new images (compress + store).
    final existingCount = _draft.existingImagePaths.length;
    for (final (i, file) in _newImages.indexed) {
      try {
        final path = await imageService.processAndStore(
          sourceFile: file,
          leadId: leadId,
          position: existingCount + i,
        );
        await repo.addImage(leadId, path);
      } catch (e) {
        debugPrint('Image processing error: $e');
      }
    }

    // Upsert native lookup index.
    final lead = await repo.getLeadById(leadId);
    final phones = await repo.getPhonesForLead(leadId);
    if (lead != null) {
      await lookupService.upsertLead(lead: lead, phones: phones);
    }

    _hasUnsavedChanges = false;
    if (mounted) context.pop();
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Sub-widgets
// ─────────────────────────────────────────────────────────────────────────────

class _BusinessTypeField extends StatelessWidget {
  const _BusinessTypeField({
    required this.controller,
    required this.businessTypesAsync,
  });

  final TextEditingController controller;
  final AsyncValue<List<String>> businessTypesAsync;

  @override
  Widget build(BuildContext context) {
    final suggestions = businessTypesAsync.valueOrNull ?? [];
    return Autocomplete<String>(
      initialValue: TextEditingValue(text: controller.text),
      optionsBuilder: (value) {
        if (value.text.isEmpty) return suggestions;
        final q = value.text.toLowerCase();
        return suggestions.where((t) => t.toLowerCase().contains(q));
      },
      onSelected: (v) => controller.text = v,
      fieldViewBuilder: (_, fieldCtrl, focusNode, onSubmit) {
        return TextFormField(
          controller: fieldCtrl,
          focusNode: focusNode,
          onFieldSubmitted: (_) => onSubmit(),
          onChanged: (v) => controller.text = v,
          decoration: const InputDecoration(
            labelText: 'Business Type',
            hintText: 'e.g. Footwear, Wholesale, Cafe',
            prefixIcon: Icon(Icons.business_outlined),
          ),
          textCapitalization: TextCapitalization.words,
        );
      },
    );
  }
}

/// Phone rows that survive 320dp width:
/// Field + "Primary" chip + ONE overflow menu (Make primary, Remove).
class _PhonesField extends StatelessWidget {
  const _PhonesField({
    required this.phones,
    required this.controllers,
    required this.onAdd,
    required this.onMakePrimary,
    required this.onRemove,
  });

  final List<PhoneEntry> phones;
  final List<TextEditingController> controllers;
  final VoidCallback onAdd;
  final ValueChanged<int> onMakePrimary;
  final ValueChanged<int> onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              'Phones',
              style: theme.textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            const Spacer(),
            TextButton.icon(
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Add Phone'),
              onPressed: onAdd,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        ...phones.asMap().entries.map((e) {
          final i = e.key;
          final ph = e.value;
          final isPrimary = ph.isPrimary || (i == 0 && !phones.any((p) => p.isPrimary));

          return Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: Container(
              decoration: BoxDecoration(
                color: isPrimary
                    ? cs.primaryContainer.withValues(alpha: 0.25)
                    : cs.surfaceContainerLowest,
                borderRadius: AppRadii.borderMd,
                border: Border.all(
                  color: isPrimary
                      ? cs.primary.withValues(alpha: 0.6)
                      : cs.outlineVariant.withValues(alpha: 0.6),
                  width: isPrimary ? 1.5 : 1,
                ),
              ),
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sm,
                vertical: AppSpacing.xs,
              ),
              child: Row(
                children: [
                  Icon(
                    isPrimary ? Icons.star_rounded : Icons.phone_outlined,
                    size: 20,
                    color: isPrimary ? cs.primary : cs.outline,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: TextField(
                      controller:
                          i < controllers.length ? controllers[i] : null,
                      decoration: InputDecoration(
                        labelText: isPrimary ? 'Primary Phone *' : 'Phone ${i + 1}',
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        filled: false,
                        contentPadding: const EdgeInsets.symmetric(
                          vertical: AppSpacing.xs,
                        ),
                        errorText: ph.errorText,
                      ),
                      keyboardType: TextInputType.phone,
                    ),
                  ),
                  if (isPrimary)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: cs.primary,
                        borderRadius: AppRadii.borderPill,
                      ),
                      child: Text(
                        'Primary',
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: cs.onPrimary,
                        ),
                      ),
                    ),
                  PopupMenuButton<String>(
                    icon: const Icon(Icons.more_vert_rounded, size: 20),
                    padding: EdgeInsets.zero,
                    constraints:
                        const BoxConstraints(minWidth: 40, minHeight: 40),
                    tooltip: 'Phone options',
                    onSelected: (val) {
                      if (val == 'primary') onMakePrimary(i);
                      if (val == 'remove') onRemove(i);
                    },
                    itemBuilder: (ctx) => [
                      if (!isPrimary)
                        const PopupMenuItem(
                          value: 'primary',
                          child: Row(
                            children: [
                              Icon(Icons.star_outline_rounded, size: 18),
                              SizedBox(width: 8),
                              Text('Make primary'),
                            ],
                          ),
                        ),
                      if (phones.length > 1)
                        PopupMenuItem(
                          value: 'remove',
                          child: Row(
                            children: [
                              Icon(Icons.delete_outline_rounded,
                                  size: 18, color: cs.error),
                              const SizedBox(width: 8),
                              Text('Remove', style: TextStyle(color: cs.error)),
                            ],
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }
}

/// Up to 3 images with clean thumbnails and remove buttons.
class _ImagesField extends StatelessWidget {
  const _ImagesField({
    required this.existingPaths,
    required this.newImages,
    required this.onPick,
    required this.onRemoveExisting,
    required this.onRemoveNew,
  });

  final List<String> existingPaths;
  final List<File> newImages;
  final VoidCallback onPick;
  final ValueChanged<int> onRemoveExisting;
  final ValueChanged<int> onRemoveNew;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final total = existingPaths.length + newImages.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              'Images',
              style: theme.textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(width: AppSpacing.xs),
            Text(
              '($total/3)',
              style: theme.textTheme.labelSmall?.copyWith(color: cs.outline),
            ),
            const Spacer(),
            if (total < 3)
              TextButton.icon(
                icon: const Icon(Icons.add_photo_alternate_outlined, size: 18),
                label: const Text('Add Image'),
                onPressed: onPick,
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        if (total > 0)
          SizedBox(
            height: 96,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                ...existingPaths.asMap().entries.map((e) => _ImageThumbCard(
                      child: Image.file(
                        File(e.value),
                        width: 96,
                        height: 96,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) =>
                            const Icon(Icons.broken_image_rounded),
                      ),
                      onRemove: () => onRemoveExisting(e.key),
                    )),
                ...newImages.asMap().entries.map((e) => _ImageThumbCard(
                      child: Image.file(
                        e.value,
                        width: 96,
                        height: 96,
                        fit: BoxFit.cover,
                      ),
                      onRemove: () => onRemoveNew(e.key),
                    )),
              ],
            ),
          ),
      ],
    );
  }
}

class _ImageThumbCard extends StatelessWidget {
  const _ImageThumbCard({required this.child, required this.onRemove});

  final Widget child;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: AppSpacing.sm),
      child: Stack(
        children: [
          ClipRRect(
            borderRadius: AppRadii.borderMd,
            child: child,
          ),
          Positioned(
            top: 4,
            right: 4,
            child: GestureDetector(
              onTap: onRemove,
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.7),
                  shape: BoxShape.circle,
                ),
                padding: const EdgeInsets.all(4),
                child: const Icon(
                  Icons.close_rounded,
                  color: Colors.white,
                  size: 16,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Custom sections edited inline directly in the form (NO nested dialogs).
class _InlineSectionsField extends StatelessWidget {
  const _InlineSectionsField({
    required this.sections,
    required this.onAdd,
    required this.onTitleChanged,
    required this.onBodyChanged,
    required this.onRemove,
  });

  final List<SectionEntry> sections;
  final VoidCallback onAdd;
  final void Function(int index, String text) onTitleChanged;
  final void Function(int index, String text) onBodyChanged;
  final ValueChanged<int> onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              'Custom Sections',
              style: theme.textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            const Spacer(),
            TextButton.icon(
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Add Section'),
              onPressed: onAdd,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        if (sections.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
            child: Text(
              'No custom sections yet. Add tax numbers, shipping addresses, or contracts.',
              style: theme.textTheme.bodySmall?.copyWith(color: cs.outline),
            ),
          )
        else
          ...sections.asMap().entries.map((e) {
            final i = e.key;
            final s = e.value;

            return Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: AppCard(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.folder_open_rounded,
                            size: 18, color: cs.primary),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: TextFormField(
                            initialValue: s.title,
                            decoration: const InputDecoration(
                              labelText: 'Section Title',
                              hintText: 'e.g. VAT / TIN or Delivery Address',
                              isDense: true,
                            ),
                            onChanged: (text) => onTitleChanged(i, text),
                          ),
                        ),
                        IconButton(
                          icon: Icon(Icons.delete_outline_rounded,
                              color: cs.error, size: 20),
                          tooltip: 'Remove section',
                          onPressed: () => onRemove(i),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    TextFormField(
                      initialValue: s.body,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: 'Content',
                        hintText: 'Enter section content here…',
                        alignLabelWithHint: true,
                      ),
                      onChanged: (text) => onBodyChanged(i, text),
                    ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }
}
