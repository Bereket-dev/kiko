import 'package:flutter/material.dart';

import '../../core/models/lead_status.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Shared in-memory draft types used by AddEditLeadScreen and PastePreviewScreen
// ─────────────────────────────────────────────────────────────────────────────

// ─────────────────────────────────────────────────────────────────────────────
// SectionEntry  (in-memory model used while editing)
// ─────────────────────────────────────────────────────────────────────────────

class SectionEntry {
  SectionEntry({required this.title, required this.body, String? id})
      : id = id ?? UniqueKey().toString();

  final String id; // stable key for ReorderableListView
  String title;
  String body;

  SectionEntry copyWith({String? title, String? body}) => SectionEntry(
        title: title ?? this.title,
        body: body ?? this.body,
        id: id,
      );
}

class PhoneEntry {
  PhoneEntry({required this.raw, this.label, this.isPrimary = false});

  String raw;
  String? label;
  bool isPrimary;
  String? errorText;
}

class LeadDraft {
  LeadDraft({
    this.name = '',
    this.businessType,
    this.status = LeadStatus.newLead,
    this.notes,
    List<PhoneEntry>? phones,
    List<SectionEntry>? sections,
    List<String>? existingImagePaths,
  })  : phones = phones ?? [],
        sections = sections ?? [],
        existingImagePaths = existingImagePaths ?? [];

  String name;
  String? businessType;
  LeadStatus status;
  String? notes;
  List<PhoneEntry> phones;
  List<SectionEntry> sections;
  List<String> existingImagePaths;
}
