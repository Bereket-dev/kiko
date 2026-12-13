import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import '../calls/pending_recording_attaches.dart';
import 'duplicate_detection_dialog.dart';
import 'lead_draft.dart';
import 'merge_lead_screen.dart';

// ─────────────────────────────────────────────────────────────────────────────
// AddEditLeadScreen
// ─────────────────────────────────────────────────────────────────────────────

class AddEditLeadScreen extends ConsumerStatefulWidget {
  const AddEditLeadScreen({
    super.key,
    this.editLeadId,
    this.prefillPhone,
    this.prefillName,
    this.initialDraft,
  });

  final String? editLeadId;
  final String? prefillPhone;
  final String? prefillName;
  final LeadDraft? initialDraft;

  bool get isEdit => editLeadId != null;

  /// True when opened from a recent / unregistered call.
  bool get isCallOrigin =>
      prefillPhone != null && prefillPhone!.trim().isNotEmpty;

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
          name: widget.prefillName?.trim() ?? '',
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
            'You have unsaved changes. Are you sure you want to discard them?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Keep Editing'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: Theme.of(ctx).colorScheme.error),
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
                100,
              ),
              children: [
                if (widget.isCallOrigin && !widget.isEdit) ...[
                  _CallOriginBanner(phone: widget.prefillPhone!),
                  const SizedBox(height: AppSpacing.pinCardGap),
                ],

                // ── Identity ────────────────────────────────────────────────
                AppSectionCard(
                  header: 'Identity',
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextFormField(
                        controller: _nameCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Name *',
                          hintText: 'e.g. Bethlehem Tilahun',
                          prefixIcon: Icon(Icons.person_outline_rounded),
                        ),
                        textCapitalization: TextCapitalization.words,
                        validator: (v) =>
                            (v == null || v.trim().isEmpty)
                                ? 'Name is required'
                                : null,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      _BusinessTypeField(
                        controller: _businessTypeCtrl,
                        businessTypesAsync: businessTypesAsync,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      // Status: pill-forward row, no InputDecorator chrome
                      _StatusRow(
                        status: _draft.status,
                        onTap: () async {
                          final picked = await AppStatusPickerSheet.show(
                              context, _draft.status);
                          if (picked != null && picked != _draft.status) {
                            setState(() {
                              _draft.status = picked;
                              _markDirty();
                            });
                          }
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.pinCardGap),

                // ── Phones ──────────────────────────────────────────────────
                AppSectionCard(
                  header: 'Phones',
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: _PhonesField(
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
                ),
                const SizedBox(height: AppSpacing.pinCardGap),

                // ── Notes ───────────────────────────────────────────────────
                AppSectionCard(
                  header: 'Notes',
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: TextFormField(
                    controller: _notesCtrl,
                    decoration: const InputDecoration(
                      hintText: 'Customer preferences, quotes, follow-up notes…',
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      filled: false,
                    ),
                    maxLines: 3,
                    textCapitalization: TextCapitalization.sentences,
                  ),
                ),
                const SizedBox(height: AppSpacing.pinCardGap),

                // ── Photos ──────────────────────────────────────────────────
                AppSectionCard(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            'PHOTOS',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: cs.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 1.2,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            '${_draft.existingImagePaths.length + _newImages.length} / 3',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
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
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.pinCardGap),

                // ── Sections ────────────────────────────────────────────────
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

          // ── Sticky Save Bar ─────────────────────────────────────────────
          bottomNavigationBar: SafeArea(
            child: Container(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.md,
                AppSpacing.lg,
                AppSpacing.lg,
              ),
              decoration: BoxDecoration(
                color: cs.surface,
                border: Border(
                  top: BorderSide(
                    color: cs.outlineVariant.withValues(alpha: 0.4),
                    width: 0.5,
                  ),
                ),
              ),
              child: SizedBox(
                height: 52,
                child: FilledButton.icon(
                  onPressed: _loading ? null : _save,
                  icon: _loading
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.save_rounded, size: 18),
                  label: Text(widget.isEdit ? 'Save Changes' : 'Save Lead'),
                  style: FilledButton.styleFrom(
                    shape: const StadiumBorder(),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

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

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    for (var i = 0; i < _phoneCtrlList.length; i++) {
      if (i < _draft.phones.length) _draft.phones[i].raw = _phoneCtrlList[i].text;
    }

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
          SnackBar(content: Text(_friendlySaveError(e))),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _friendlySaveError(Object e) {
    final text = e.toString().toLowerCase();
    if (text.contains('unique') ||
        text.contains('constraint') ||
        text.contains('2067') ||
        text.contains('1555')) {
      return 'This phone number is already on another lead. '
          'Open that lead instead of creating a duplicate.';
    }
    if (e is PlatformException) {
      final msg = e.message?.trim();
      if (msg != null && msg.isNotEmpty) {
        return 'Could not save lead: $msg';
      }
      return 'Could not save lead. Please try again.';
    }
    return 'Could not save lead. Please try again.';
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

    for (var i = 0; i < _phoneCtrlList.length; i++) {
      if (i < _draft.phones.length) _draft.phones[i].raw = _phoneCtrlList[i].text;
    }
    final validPhones = _draft.phones
        .where((p) => p.raw.trim().isNotEmpty)
        .map((p) {
          final e164 = _normalizer.tryNormalize(p.raw) ?? p.raw;
          return (e164: e164, label: p.label, isPrimary: p.isPrimary);
        })
        .toList();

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
      final canSaveAsSeparate =
          e164s.toSet().intersection(allExistingE164s).isEmpty;

      if (!mounted) return;
      final result = await DuplicateDetectionDialog.show(
        context,
        draft: _draft,
        duplicates: duplicates,
        canSaveAsSeparate: canSaveAsSeparate,
        callOrigin: widget.isCallOrigin && !widget.isEdit,
      );

      switch (result.action) {
        case DuplicateAction.cancel:
          return;
        case DuplicateAction.keepExisting:
          if (mounted) context.pop();
          return;
        case DuplicateAction.openExisting:
          final targetId = result.chosenTargetLeadId;
          if (targetId == null || !mounted) return;
          // Archive any OEM recordings onto the existing lead, then open it.
          try {
            await _archiveRecordingsForLead(targetId, e164s);
          } catch (_) {}
          if (!mounted) return;
          _hasUnsavedChanges = false;
          context.pushReplacement('/leads/$targetId');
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

    final source = widget.initialDraft != null
        ? LeadSource.paste.dbValue
        : widget.isCallOrigin
            ? LeadSource.call.dbValue
            : LeadSource.manual.dbValue;
    String leadId;
    final wasCreate = !widget.isEdit;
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

    final lead = await repo.getLeadById(leadId);
    final phones = await repo.getPhonesForLead(leadId);
    if (lead != null) {
      try {
        await lookupService.upsertLead(lead: lead, phones: phones);
      } catch (e) {
        debugPrint('Lookup index upsert error: $e');
      }
    }

    // Copy OEM call recordings into locked app-private lead storage.
    if (wasCreate || widget.isCallOrigin) {
      try {
        await _archiveRecordingsForLead(
          leadId,
          phones.map((p) => p.e164).toList(),
        );
      } catch (e) {
        debugPrint('Lead recording archive error: $e');
      }
    }

    _hasUnsavedChanges = false;
    if (mounted) context.pop();
  }

  /// Prefer unregistered-screen manual/preview binds, then auto-match the rest.
  Future<void> _archiveRecordingsForLead(
    String leadId,
    List<String> e164s,
  ) async {
    final archive = ref.read(leadRecordingArchiveServiceProvider);
    final pending = ref.read(pendingRecordingAttachesProvider.notifier);
    final usedUris = <String>{};
    for (final e164 in e164s) {
      final attaches = pending.take(e164);
      if (attaches.isEmpty) continue;
      usedUris.addAll(
        await archive.archivePendingAttaches(
          leadId: leadId,
          e164: e164,
          attaches: attaches,
        ),
      );
    }
    await archive.archiveForLead(
      leadId: leadId,
      e164s: e164s,
      excludeUris: usedUris,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _CallOriginBanner — clarifies OEM → locked copy on save
// ─────────────────────────────────────────────────────────────────────────────

class _CallOriginBanner extends StatelessWidget {
  const _CallOriginBanner({required this.phone});

  final String phone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return AppSectionCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.lock_rounded, color: cs.primary, size: 22),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Call recordings stay on your phone until you save',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Saving $phone copies matched recordings into Kiko’s '
                  'private storage so they remain after OEM cleanup.',
                  style: theme.textTheme.bodySmall?.copyWith(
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
}

// ─────────────────────────────────────────────────────────────────────────────
// _StatusRow — pill-forward status selector, no InputDecorator chrome
// ─────────────────────────────────────────────────────────────────────────────

class _StatusRow extends StatelessWidget {
  const _StatusRow({required this.status, required this.onTap});

  final LeadStatus status;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return InkWell(
      onTap: onTap,
      borderRadius: AppRadii.borderMd,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
        child: Row(
          children: [
            Icon(Icons.swap_horiz_rounded,
                size: 20, color: cs.onSurfaceVariant),
            const SizedBox(width: AppSpacing.sm),
            Text(
              'Status',
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: cs.onSurfaceVariant),
            ),
            const Spacer(),
            AppStatusPill(status: status, compact: true),
            const SizedBox(width: AppSpacing.xs),
            Icon(Icons.keyboard_arrow_down_rounded,
                size: 18, color: cs.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _BusinessTypeField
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

// ─────────────────────────────────────────────────────────────────────────────
// _PhonesField — compact rows, primary forest-tinted, overflow menu kept
// ─────────────────────────────────────────────────────────────────────────────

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
        ...phones.asMap().entries.map((e) {
          final i = e.key;
          final ph = e.value;
          final isPrimary =
              ph.isPrimary || (i == 0 && !phones.any((p) => p.isPrimary));

          // Light: soft primaryContainer fill. Dark: high-contrast surface +
          // primary border (avoids muddy low-contrast tint on dark pins).
          final isDark = cs.brightness == Brightness.dark;
          final fill = isPrimary
              ? (isDark ? cs.surfaceContainerHigh : cs.primaryContainer)
              : cs.surfaceContainerLowest;
          final fg = isPrimary
              ? (isDark ? cs.primary : cs.onPrimaryContainer)
              : cs.onSurface;
          final iconFg = isPrimary
              ? (isDark ? cs.primary : cs.onPrimaryContainer)
              : cs.onSurfaceVariant;

          return Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: Container(
              decoration: BoxDecoration(
                color: fill,
                borderRadius: AppRadii.borderLg,
                border: Border.all(
                  color: isPrimary
                      ? cs.primary.withValues(alpha: isDark ? 0.7 : 0.35)
                      : cs.outlineVariant.withValues(alpha: 0.5),
                ),
              ),
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.sm,
                AppSpacing.xs,
                AppSpacing.sm,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        isPrimary
                            ? Icons.call_rounded
                            : Icons.phone_outlined,
                        size: 18,
                        color: iconFg,
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: TextField(
                          controller:
                              i < controllers.length ? controllers[i] : null,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: fg,
                            fontFeatures: const [
                              FontFeature.tabularFigures()
                            ],
                          ),
                          cursorColor: fg,
                          decoration: InputDecoration(
                            hintText: isPrimary
                                ? 'Primary phone *'
                                : 'Phone ${i + 1}',
                            hintStyle: TextStyle(
                              color: fg.withValues(alpha: 0.55),
                            ),
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            filled: false,
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                                vertical: AppSpacing.xs),
                            errorText: ph.errorText,
                            errorStyle: TextStyle(color: cs.error),
                          ),
                          keyboardType: TextInputType.phone,
                        ),
                      ),
                      PopupMenuButton<String>(
                        icon: Icon(Icons.more_vert_rounded,
                            size: 18, color: iconFg),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                            minWidth: 40, minHeight: 40),
                        tooltip: 'Phone options',
                        onSelected: (val) {
                          if (val == 'primary') onMakePrimary(i);
                          if (val == 'remove') onRemove(i);
                        },
                        itemBuilder: (ctx) => [
                          if (!isPrimary)
                            const PopupMenuItem(
                              value: 'primary',
                              child: Row(children: [
                                Icon(Icons.star_outline_rounded, size: 18),
                                SizedBox(width: 8),
                                Text('Make primary'),
                              ]),
                            ),
                          if (phones.length > 1)
                            PopupMenuItem(
                              value: 'remove',
                              child: Row(children: [
                                Icon(Icons.delete_outline_rounded,
                                    size: 18, color: cs.error),
                                const SizedBox(width: 8),
                                Text('Remove',
                                    style: TextStyle(color: cs.error)),
                              ]),
                            ),
                        ],
                      ),
                    ],
                  ),
                  if (isPrimary) ...[
                    const SizedBox(height: AppSpacing.xs),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.sm, vertical: 2),
                      decoration: BoxDecoration(
                        color: cs.surface,
                        borderRadius: AppRadii.borderPill,
                      ),
                      child: Text(
                        'PRIMARY',
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.6,
                          color: cs.onPrimaryContainer,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        }),
        TextButton.icon(
          icon: const Icon(Icons.add, size: 18),
          label: const Text('Add Phone'),
          onPressed: onAdd,
          style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.xs, vertical: 0)),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _ImagesField — horizontal pin thumbnails, 96dp, xl radius, dashed add tile
// ─────────────────────────────────────────────────────────────────────────────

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
    final cs = Theme.of(context).colorScheme;
    final total = existingPaths.length + newImages.length;

    return SizedBox(
      height: 100,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          ...existingPaths.asMap().entries.map((e) => _PinThumb(
                child: Image.file(
                  File(e.value),
                  width: 96,
                  height: 96,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, _) =>
                      const Icon(Icons.broken_image_rounded),
                ),
                onRemove: () => onRemoveExisting(e.key),
              )),
          ...newImages.asMap().entries.map((e) => _PinThumb(
                child: Image.file(
                  e.value,
                  width: 96,
                  height: 96,
                  fit: BoxFit.cover,
                ),
                onRemove: () => onRemoveNew(e.key),
              )),
          if (total < 3)
            Padding(
              padding: const EdgeInsets.only(right: AppSpacing.sm),
              child: GestureDetector(
                onTap: onPick,
                child: Container(
                  width: 96,
                  height: 96,
                  decoration: BoxDecoration(
                    borderRadius: AppRadii.borderXl,
                    border: Border.all(
                      color: cs.outlineVariant,
                      width: 1.5,
                      // dashed-ish via strokeAlign is not standard; use solid thin
                    ),
                    color: cs.surfaceContainerLowest,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.add_photo_alternate_outlined,
                          color: cs.onSurfaceVariant, size: 28),
                      const SizedBox(height: 4),
                      Text(
                        'Add',
                        style: TextStyle(
                          fontSize: 11,
                          color: cs.onSurfaceVariant,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _PinThumb extends StatelessWidget {
  const _PinThumb({required this.child, required this.onRemove});

  final Widget child;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: AppSpacing.sm),
      child: Stack(
        children: [
          ClipRRect(
            borderRadius: AppRadii.borderXl,
            child: SizedBox(width: 96, height: 96, child: child),
          ),
          Positioned(
            top: 4,
            right: 4,
            child: GestureDetector(
              onTap: onRemove,
              child: Container(
                decoration: const BoxDecoration(
                  color: Color(0xCC000000),
                  shape: BoxShape.circle,
                ),
                padding: const EdgeInsets.all(4),
                child: const Icon(Icons.close_rounded,
                    color: Colors.white, size: 14),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _InlineSectionsField — each section in a tonal AppSectionCard, no dialogs
// ─────────────────────────────────────────────────────────────────────────────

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
  final void Function(int, String) onTitleChanged;
  final void Function(int, String) onBodyChanged;
  final ValueChanged<int> onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return AppSectionCard(
      header: 'Sections',
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (sections.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
              child: Text(
                'No sections yet. Add tax numbers, shipping addresses, or contracts.',
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: cs.onSurfaceVariant),
              ),
            )
          else
            ...sections.asMap().entries.map((e) {
              final i = e.key;
              final s = e.value;
              return Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.md),
                child: Container(
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerLowest,
                    borderRadius: AppRadii.borderMd,
                    border: Border.all(
                      color: cs.outlineVariant.withValues(alpha: 0.5),
                      width: 1,
                    ),
                  ),
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.folder_open_rounded,
                              size: 16, color: cs.onSurfaceVariant),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: TextFormField(
                              initialValue: s.title,
                              decoration: const InputDecoration(
                                labelText: 'Section Title',
                                hintText: 'e.g. VAT / TIN',
                                isDense: true,
                              ),
                              onChanged: (text) => onTitleChanged(i, text),
                            ),
                          ),
                          IconButton(
                            icon: Icon(Icons.delete_outline_rounded,
                                color: cs.error, size: 18),
                            tooltip: 'Remove section',
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                                minWidth: 36, minHeight: 36),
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
          TextButton.icon(
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Add Section'),
            onPressed: onAdd,
            style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.xs, vertical: 0)),
          ),
        ],
      ),
    );
  }
}
