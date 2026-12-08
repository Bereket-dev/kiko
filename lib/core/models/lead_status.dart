import 'package:flutter/material.dart';

// ─────────────────────────────────────────────────────────────────────────────
// LeadStatus  (fixed enum, spec section 3)
// ─────────────────────────────────────────────────────────────────────────────

enum LeadStatus {
  newLead('NEW'),
  contacted('CONTACTED'),
  interested('INTERESTED'),
  followUp('FOLLOW_UP'),
  won('WON'),
  lost('LOST');

  const LeadStatus(this.dbValue);

  /// The string stored in the database CHECK constraint.
  final String dbValue;

  static LeadStatus fromDb(String value) {
    return LeadStatus.values.firstWhere(
      (s) => s.dbValue == value,
      orElse: () => LeadStatus.newLead,
    );
  }

  String get label {
    switch (this) {
      case LeadStatus.newLead:
        return 'New';
      case LeadStatus.contacted:
        return 'Contacted';
      case LeadStatus.interested:
        return 'Interested';
      case LeadStatus.followUp:
        return 'Follow Up';
      case LeadStatus.won:
        return 'Won';
      case LeadStatus.lost:
        return 'Lost';
    }
  }

  /// Prefer [AppStatusColors.forStatus] for theme-aware fg/bg pairs.
  @Deprecated('Use AppStatusColors.forStatus for light/dark aware colors')
  Color get color {
    switch (this) {
      case LeadStatus.newLead:
        return const Color(0xFF0D47A1);
      case LeadStatus.contacted:
        return const Color(0xFF4A148C);
      case LeadStatus.interested:
        return const Color(0xFF00695C);
      case LeadStatus.followUp:
        return const Color(0xFF2D6A4F);
      case LeadStatus.won:
        return const Color(0xFF1B5E20);
      case LeadStatus.lost:
        return const Color(0xFF9E3D1C); // darkened to match AppStatusColors.lightLostFg (WCAG 4.5:1)
    }
  }

  /// Prefer [AppStatusColors.forStatus] for theme-aware fg/bg pairs.
  @Deprecated('Use AppStatusColors.forStatus for light/dark aware colors')
  Color get backgroundColor {
    switch (this) {
      case LeadStatus.newLead:
        return const Color(0xFFE3F2FD);
      case LeadStatus.contacted:
        return const Color(0xFFF3E5F5);
      case LeadStatus.interested:
        return const Color(0xFFE0F2F1);
      case LeadStatus.followUp:
        return const Color(0xFFD8EFDF);
      case LeadStatus.won:
        return const Color(0xFFE8F5E9);
      case LeadStatus.lost:
        return const Color(0xFFFAE0D6);
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// LeadSource  (fixed enum)
// ─────────────────────────────────────────────────────────────────────────────

enum LeadSource {
  paste('PASTE'),
  import_('IMPORT'),
  call('CALL'),
  manual('MANUAL');

  const LeadSource(this.dbValue);
  final String dbValue;

  static LeadSource fromDb(String value) {
    return LeadSource.values.firstWhere(
      (s) => s.dbValue == value,
      orElse: () => LeadSource.manual,
    );
  }

  String get label {
    switch (this) {
      case LeadSource.paste:
        return 'Paste';
      case LeadSource.import_:
        return 'Import';
      case LeadSource.call:
        return 'Call';
      case LeadSource.manual:
        return 'Manual';
    }
  }
}
