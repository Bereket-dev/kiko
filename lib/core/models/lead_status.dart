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
        return const Color(0xFF1E40AF);
      case LeadStatus.contacted:
        return const Color(0xFF5B21B6);
      case LeadStatus.interested:
        return const Color(0xFF3730A3);
      case LeadStatus.followUp:
        return const Color(0xFF0F766E);
      case LeadStatus.won:
        return const Color(0xFF15803D);
      case LeadStatus.lost:
        return const Color(0xFFB91C1C);
    }
  }

  /// Prefer [AppStatusColors.forStatus] for theme-aware fg/bg pairs.
  @Deprecated('Use AppStatusColors.forStatus for light/dark aware colors')
  Color get backgroundColor {
    switch (this) {
      case LeadStatus.newLead:
        return const Color(0xFFDBEAFE);
      case LeadStatus.contacted:
        return const Color(0xFFEDE9FE);
      case LeadStatus.interested:
        return const Color(0xFFE0E7FF);
      case LeadStatus.followUp:
        return const Color(0xFFCCFBF1);
      case LeadStatus.won:
        return const Color(0xFFDCFCE7);
      case LeadStatus.lost:
        return const Color(0xFFFEE2E2);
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
