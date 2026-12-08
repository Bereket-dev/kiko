import 'package:flutter/material.dart';

import '../models/lead_status.dart';

// ─────────────────────────────────────────────────────────────────────────────
// AppSpacing — 8dp spatial grid
// ─────────────────────────────────────────────────────────────────────────────

abstract final class AppSpacing {
  static const double xs = 4.0;
  static const double sm = 8.0;
  static const double md = 12.0;
  static const double lg = 16.0;
  static const double xl = 24.0;
  static const double xxl = 32.0;
  static const double xxxl = 40.0;
  static const double giant = 48.0;

  /// Minimum 48×48dp touch target.
  static const double minTouchTarget = 48.0;

  /// Max content width for tablet/wide layout (centered at 600dp).
  static const double maxContentWidth = 600.0;

  static const EdgeInsets screenPadding = EdgeInsets.all(lg);
  static const EdgeInsets cardPadding = EdgeInsets.all(lg);
  static const EdgeInsets compactCardPadding = EdgeInsets.all(md);
  static const EdgeInsets horizontalScreenPadding =
      EdgeInsets.symmetric(horizontal: lg);
  static const EdgeInsets bottomSheetPadding =
      EdgeInsets.fromLTRB(lg, sm, lg, xl);

  /// Vertical spacing between pin cards in a list.
  static const double pinCardGap = 10.0;

  /// Pin avatar / image dimensions.
  static const double pinAvatarSm = 40.0;
  static const double pinAvatarMd = 48.0;
  static const double pinAvatarLg = 56.0;
}

// ─────────────────────────────────────────────────────────────────────────────
// AppRadii — Pinterest-influenced: softer, larger-radius cards
// ─────────────────────────────────────────────────────────────────────────────

abstract final class AppRadii {
  static const double sm = 8.0;
  static const double md = 12.0;
  static const double lg = 16.0;
  static const double xl = 20.0;
  static const double xxl = 24.0;
  static const double pill = 999.0;

  static const Radius rSm = Radius.circular(sm);
  static const Radius rMd = Radius.circular(md);
  static const Radius rLg = Radius.circular(lg);
  static const Radius rXl = Radius.circular(xl);
  static const Radius rXxl = Radius.circular(xxl);
  static const Radius rPill = Radius.circular(pill);

  static const BorderRadius borderSm = BorderRadius.all(rSm);
  static const BorderRadius borderMd = BorderRadius.all(rMd);
  static const BorderRadius borderLg = BorderRadius.all(rLg);
  static const BorderRadius borderXl = BorderRadius.all(rXl);
  static const BorderRadius borderXxl = BorderRadius.all(rXxl);
  static const BorderRadius borderPill = BorderRadius.all(rPill);
  static const BorderRadius borderSheet = BorderRadius.vertical(top: rXxl);

  /// Pin card radius — the defining shape of the board language.
  static const BorderRadius pinCard = BorderRadius.all(rXl);
}

// ─────────────────────────────────────────────────────────────────────────────
// AppElevation
// ─────────────────────────────────────────────────────────────────────────────

abstract final class AppElevation {
  static const double level0 = 0.0;
  static const double level1 = 1.0;
  static const double level2 = 2.0;
  static const double level3 = 4.0;
  static const double level4 = 6.0;
}

// ─────────────────────────────────────────────────────────────────────────────
// AppDurations — 3 motion signatures only
// ─────────────────────────────────────────────────────────────────────────────

abstract final class AppDurations {
  /// Card press scale (0.98×).
  static const Duration pinPress = Duration(milliseconds: 150);

  /// Bottom sheet spring entry.
  static const Duration sheetSpring = Duration(milliseconds: 320);

  /// Status pill color morph.
  static const Duration pillMorph = Duration(milliseconds: 220);

  // Legacy aliases kept for existing call sites.
  static const Duration quick = pinPress;
  static const Duration normal = Duration(milliseconds: 250);
  static const Duration emphasize = sheetSpring;
}

// ─────────────────────────────────────────────────────────────────────────────
// AppPinboardColors — warm off-white board / deep charcoal surfaces
//
// Light:
//   Board surface  #FAF8F5  warm off-white (uncoated paper feel)
//   Pin card       #FFFFFF  white pins on the board
//   Forest accent  #2D6A4F  one restrained green — not purple, not M3 mint
//   Terracotta     #C45C3A  status-only warm accent
//
// Dark mirrors the board as deep warm charcoal canvas.
// ─────────────────────────────────────────────────────────────────────────────

abstract final class AppPinboardColors {
  // Light surfaces
  static const Color boardLight     = Color(0xFFFAF8F5);
  static const Color pinLight       = Color(0xFFFFFFFF);
  static const Color pinTonalLight  = Color(0xFFF5F3F0);
  static const Color charcoalLight  = Color(0xFF1A1A1A);

  // Dark surfaces
  static const Color boardDark      = Color(0xFF141210);
  static const Color pinDark        = Color(0xFF201E1B);
  static const Color pinTonalDark   = Color(0xFF2A2724);
  static const Color charcoalDark   = Color(0xFFECE8E3);

  // Forest accent
  static const Color accentForest      = Color(0xFF2D6A4F);
  static const Color accentForestLight = Color(0xFFD8EFDF);
  static const Color accentForestOnDark = Color(0xFF0A3622);
  static const Color accentForestDark  = Color(0xFF52B788);

  // Terracotta — status only
  static const Color terracotta      = Color(0xFFC45C3A);
  static const Color terracottaLight = Color(0xFFFAE0D6);
  static const Color terracottaDark  = Color(0xFFE8956C);

  // Neutrals
  static const Color borderLight = Color(0xFFE8E4DF);
  static const Color borderDark  = Color(0xFF3A3530);
  static const Color metaLight   = Color(0xFF7A746E);
  static const Color metaDark    = Color(0xFF9C958E);
}

// ─────────────────────────────────────────────────────────────────────────────
// AppStatusColors — WCAG 4.5:1 compliant semantic status tokens
// ─────────────────────────────────────────────────────────────────────────────

abstract final class AppStatusColors {
  // Light
  static const Color lightNewFg        = Color(0xFF0D47A1);
  static const Color lightNewBg        = Color(0xFFE3F2FD);
  static const Color lightContactedFg  = Color(0xFF4A148C);
  static const Color lightContactedBg  = Color(0xFFF3E5F5);
  static const Color lightInterestedFg = Color(0xFF00695C);
  static const Color lightInterestedBg = Color(0xFFE0F2F1);
  static const Color lightFollowUpFg   = Color(0xFF2D6A4F);
  static const Color lightFollowUpBg   = Color(0xFFD8EFDF);
  static const Color lightWonFg        = Color(0xFF1B5E20);
  static const Color lightWonBg        = Color(0xFFE8F5E9);
  static const Color lightLostFg       = Color(0xFF9E3D1C); // darkened for WCAG 4.5:1 on lightLostBg (#5.32:1 vs prior 3.38:1)
  static const Color lightLostBg       = Color(0xFFFAE0D6);

  // Dark
  static const Color darkNewFg         = Color(0xFF90CAF9);
  static const Color darkNewBg         = Color(0xFF0A2B60);
  static const Color darkContactedFg   = Color(0xFFCE93D8);
  static const Color darkContactedBg   = Color(0xFF380E54);
  static const Color darkInterestedFg  = Color(0xFF80CBC4);
  static const Color darkInterestedBg  = Color(0xFF00332E);
  static const Color darkFollowUpFg    = Color(0xFF52B788);
  static const Color darkFollowUpBg    = Color(0xFF0A3622);
  static const Color darkWonFg         = Color(0xFFA5D6A7);
  static const Color darkWonBg         = Color(0xFF0C3810);
  static const Color darkLostFg        = Color(0xFFE8956C);
  static const Color darkLostBg        = Color(0xFF4A1E0D);

  static ({Color foreground, Color background}) forStatus(
    LeadStatus status, {
    required bool isDark,
  }) {
    if (isDark) {
      return switch (status) {
        LeadStatus.newLead    => (foreground: darkNewFg,        background: darkNewBg),
        LeadStatus.contacted  => (foreground: darkContactedFg,  background: darkContactedBg),
        LeadStatus.interested => (foreground: darkInterestedFg, background: darkInterestedBg),
        LeadStatus.followUp   => (foreground: darkFollowUpFg,   background: darkFollowUpBg),
        LeadStatus.won        => (foreground: darkWonFg,        background: darkWonBg),
        LeadStatus.lost       => (foreground: darkLostFg,       background: darkLostBg),
      };
    } else {
      return switch (status) {
        LeadStatus.newLead    => (foreground: lightNewFg,        background: lightNewBg),
        LeadStatus.contacted  => (foreground: lightContactedFg,  background: lightContactedBg),
        LeadStatus.interested => (foreground: lightInterestedFg, background: lightInterestedBg),
        LeadStatus.followUp   => (foreground: lightFollowUpFg,   background: lightFollowUpBg),
        LeadStatus.won        => (foreground: lightWonFg,        background: lightWonBg),
        LeadStatus.lost       => (foreground: lightLostFg,       background: lightLostBg),
      };
    }
  }
}
