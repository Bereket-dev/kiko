import 'package:flutter/material.dart';

import '../models/lead_status.dart';

/// Central Design Tokens for Kiko
///
/// Follows Material 3 and 8dp spatial grid system.
abstract final class AppSpacing {
  static const double xs = 4.0;
  static const double sm = 8.0;
  static const double md = 12.0;
  static const double lg = 16.0;
  static const double xl = 24.0;
  static const double xxl = 32.0;
  static const double xxxl = 40.0;
  static const double giant = 48.0;

  /// Strict minimum touch target dimension for accessibility (48x48dp)
  static const double minTouchTarget = 48.0;

  /// Maximum content width for tablet/wide screens (600dp, centered)
  static const double maxContentWidth = 600.0;

  static const EdgeInsets screenPadding = EdgeInsets.all(lg);
  static const EdgeInsets cardPadding = EdgeInsets.all(lg);
  static const EdgeInsets compactCardPadding = EdgeInsets.all(md);
  static const EdgeInsets horizontalScreenPadding = EdgeInsets.symmetric(horizontal: lg);
  static const EdgeInsets bottomSheetPadding = EdgeInsets.fromLTRB(lg, sm, lg, xl);
}

abstract final class AppRadii {
  static const double sm = 8.0;
  static const double md = 12.0;
  static const double lg = 16.0;
  static const double xl = 24.0;
  static const double pill = 999.0;

  static const Radius rSm = Radius.circular(sm);
  static const Radius rMd = Radius.circular(md);
  static const Radius rLg = Radius.circular(lg);
  static const Radius rXl = Radius.circular(xl);
  static const Radius rPill = Radius.circular(pill);

  static const BorderRadius borderSm = BorderRadius.all(rSm);
  static const BorderRadius borderMd = BorderRadius.all(rMd);
  static const BorderRadius borderLg = BorderRadius.all(rLg);
  static const BorderRadius borderXl = BorderRadius.all(rXl);
  static const BorderRadius borderPill = BorderRadius.all(rPill);
  static const BorderRadius borderSheet = BorderRadius.vertical(top: rXl);
}

abstract final class AppElevation {
  static const double level0 = 0.0;
  static const double level1 = 1.0;
  static const double level2 = 2.0;
  static const double level3 = 3.0;
  static const double level4 = 4.0;
}

abstract final class AppDurations {
  static const Duration quick = Duration(milliseconds: 150);
  static const Duration normal = Duration(milliseconds: 250);
  static const Duration emphasize = Duration(milliseconds: 350);
}

/// Custom Semantic Status Color Tokens for Light and Dark Modes
///
/// Ensures minimum 4.5:1 WCAG contrast ratio for both themes.
abstract final class AppStatusColors {
  // Light Mode Colors
  static const Color lightNewFg = Color(0xFF0D47A1);
  static const Color lightNewBg = Color(0xFFE3F2FD);

  static const Color lightContactedFg = Color(0xFF6A1B9A);
  static const Color lightContactedBg = Color(0xFFF3E5F5);

  static const Color lightInterestedFg = Color(0xFF006064);
  static const Color lightInterestedBg = Color(0xFFE0F7FA);

  static const Color lightWonFg = Color(0xFF1B5E20);
  static const Color lightWonBg = Color(0xFFE8F5E9);

  static const Color lightLostFg = Color(0xFFB71C1C);
  static const Color lightLostBg = Color(0xFFFFEBEE);

  static const Color lightFollowUpFg = Color(0xFF33691E);
  static const Color lightFollowUpBg = Color(0xFFF1F8E9);

  // Dark Mode Colors
  static const Color darkNewFg = Color(0xFF90CAF9);
  static const Color darkNewBg = Color(0xFF0A2B60);

  static const Color darkContactedFg = Color(0xFFCE93D8);
  static const Color darkContactedBg = Color(0xFF380E54);

  static const Color darkInterestedFg = Color(0xFF80CBC4);
  static const Color darkInterestedBg = Color(0xFF00332E);

  static const Color darkWonFg = Color(0xFFA5D6A7);
  static const Color darkWonBg = Color(0xFF0C3810);

  static const Color darkLostFg = Color(0xFFEF9A9A);
  static const Color darkLostBg = Color(0xFF4C0808);

  static const Color darkFollowUpFg = Color(0xFFC5E1A5);
  static const Color darkFollowUpBg = Color(0xFF1B3D0A);

  static ({Color foreground, Color background}) forStatus(LeadStatus status, {required bool isDark}) {
    if (isDark) {
      switch (status) {
        case LeadStatus.newLead:
          return (foreground: darkNewFg, background: darkNewBg);
        case LeadStatus.contacted:
          return (foreground: darkContactedFg, background: darkContactedBg);
        case LeadStatus.interested:
          return (foreground: darkInterestedFg, background: darkInterestedBg);
        case LeadStatus.followUp:
          return (foreground: darkFollowUpFg, background: darkFollowUpBg);
        case LeadStatus.won:
          return (foreground: darkWonFg, background: darkWonBg);
        case LeadStatus.lost:
          return (foreground: darkLostFg, background: darkLostBg);
      }
    } else {
      switch (status) {
        case LeadStatus.newLead:
          return (foreground: lightNewFg, background: lightNewBg);
        case LeadStatus.contacted:
          return (foreground: lightContactedFg, background: lightContactedBg);
        case LeadStatus.interested:
          return (foreground: lightInterestedFg, background: lightInterestedBg);
        case LeadStatus.followUp:
          return (foreground: lightFollowUpFg, background: lightFollowUpBg);
        case LeadStatus.won:
          return (foreground: lightWonFg, background: lightWonBg);
        case LeadStatus.lost:
          return (foreground: lightLostFg, background: lightLostBg);
      }
    }
  }
}
