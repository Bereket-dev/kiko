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
  static const EdgeInsets cardPadding = EdgeInsets.symmetric(horizontal: lg, vertical: md);
  static const EdgeInsets compactCardPadding = EdgeInsets.symmetric(horizontal: md, vertical: sm);
  static const EdgeInsets horizontalScreenPadding =
      EdgeInsets.symmetric(horizontal: lg);
  static const EdgeInsets bottomSheetPadding =
      EdgeInsets.fromLTRB(lg, sm, lg, xl);

  /// Vertical spacing between pin cards in a list.
  static const double pinCardGap = 8.0;

  /// Pin avatar / image dimensions.
  static const double pinAvatarSm = 40.0;
  static const double pinAvatarMd = 48.0;
  static const double pinAvatarLg = 56.0;

  /// Height of the floating pill nav row inside [MainShellScreen].
  static const double shellNavPillHeight = 60.0;

  /// Extra gap under the pill (SafeArea minimum + inner padding).
  static const double shellNavExtra = sm + xs;

  /// Lift FABs above the floating pill bottom nav (`MainShellScreen`).
  /// Prefer [shellFabBottomPadding] so safe-area insets are included.
  static const double shellFabClearance = shellNavPillHeight + shellNavExtra;

  /// List / scroll bottom padding so content clears the pill nav.
  static const double shellListBottomPadding = 112.0;

  /// FAB bottom padding that clears the floating pill nav.
  ///
  /// Scaffold already clears [MediaQuery.padding.bottom]. Parent shells with
  /// `extendBody: true` may strip that padding, so we restore only the missing
  /// system inset via [MediaQuery.viewPadding] — avoiding double-counting that
  /// previously floated FABs near mid-screen.
  static EdgeInsets shellFabBottomPadding(BuildContext context) {
    final systemBottom = MediaQuery.viewPaddingOf(context).bottom;
    final paddingBottom = MediaQuery.paddingOf(context).bottom;
    final missingSafe =
        (systemBottom - paddingBottom).clamp(0.0, double.infinity);
    return EdgeInsets.only(bottom: shellFabClearance + missingSafe);
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// AppRadii — Signal Field: generous rounding on flat bordered surfaces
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

  /// Card radius — Signal Field xl (24dp).
  static const BorderRadius pinCard = BorderRadius.all(rXxl);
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
// AppPinboardColors — Kiko Signal Field
//
// Warm-white ground with Electric Cobalt primary — intentionally lighter
// than typical CRM apps.  Borders are almost invisible on light surfaces;
// tonal fills carry hierarchy instead.
//
//   Warm white ground  #F8F9FB  / Deep ink  #0D1117
//   Electric Cobalt    #2563EB  primary CTAs & nav
//   Signal Teal        #0D9488  call actions & follow-ups
// ─────────────────────────────────────────────────────────────────────────────

abstract final class AppPinboardColors {
  // Light surfaces — Warm White
  static const Color boardLight = Color(0xFFF8F9FB);   // warmer, less grey
  static const Color pinLight = Color(0xFFFFFFFF);
  static const Color pinTonalLight = Color(0xFFF0F2F5); // softer tonal
  static const Color charcoalLight = Color(0xFF0D1117); // deeper ink

  // Dark surfaces — Deep Ink
  static const Color boardDark = Color(0xFF0A0D14);
  static const Color pinDark = Color(0xFF111520);
  static const Color pinTonalDark = Color(0xFF181D2C);
  static const Color charcoalDark = Color(0xFFF0F4FA);

  // Primary — Electric Cobalt
  static const Color accentCobalt = Color(0xFF2563EB);
  static const Color accentCobaltContainerLight = Color(0xFFEFF6FF);
  static const Color accentCobaltOnContainerLight = Color(0xFF1D4ED8);
  static const Color accentCobaltContainerDark = Color(0xFF172554);
  static const Color accentCobaltOnContainerDark = Color(0xFF93C5FD);

  // Secondary — Signal Teal (call actions)
  static const Color accentTeal = Color(0xFF0D9488);
  static const Color accentTealOn = Color(0xFFFFFFFF);
  static const Color accentTealContainerLight = Color(0xFFE6FAF8);  // softer
  static const Color accentTealOnContainerLight = Color(0xFF0F766E);
  static const Color accentTealContainerDark = Color(0xFF0F2F2E);
  static const Color accentTealOnContainerDark = Color(0xFF5EEAD4);

  // Error
  static const Color error = Color(0xFFDC2626);
  static const Color errorContainerLight = Color(0xFFFEE2E2);
  static const Color errorOnContainerLight = Color(0xFFB91C1C);
  static const Color errorContainerDark = Color(0xFF450A0A);
  static const Color errorOnContainerDark = Color(0xFFFCA5A5);

  // Info
  static const Color infoContainerLight = Color(0xFFE0F2FE);
  static const Color infoOnContainerLight = Color(0xFF0369A1);
  static const Color infoContainerDark = Color(0xFF0C4A6E);
  static const Color infoOnContainerDark = Color(0xFF7DD3FC);

  // Neutrals — lighter borders, more readable meta text
  static const Color borderLight = Color(0xFFE8ECF2);  // was DCE4EE, softer
  static const Color borderDark = Color(0xFF1A2235);
  static const Color metaLight = Color(0xFF64748B);    // was 475569, slightly lighter
  static const Color metaDark = Color(0xFF8899B0);

  // ── Legacy aliases (Option B Forest/Terracotta names) ──────────────────────
  // Kept so existing call sites compile; prefer accentCobalt / accentTeal.
  static const Color accentForest = accentCobalt;
  static const Color accentForestLight = accentCobaltContainerLight;
  static const Color accentForestOnDark = accentCobaltContainerDark;
  static const Color accentForestDark = accentCobaltOnContainerDark;
  static const Color terracotta = accentTeal;
  static const Color terracottaLight = accentTealContainerLight;
  static const Color terracottaDark = accentTealOnContainerDark;
}

// ─────────────────────────────────────────────────────────────────────────────
// AppStatusColors — Signal Field status tokens (light + dark)
// Backgrounds are intentionally low-saturation so they don't fight the
// lead name on a white card; foreground carries the status identity.
// ─────────────────────────────────────────────────────────────────────────────

abstract final class AppStatusColors {
  // Light — softer fills, legible foregrounds
  static const Color lightNewFg = Color(0xFF2563EB);       // cobalt
  static const Color lightNewBg = Color(0xFFEFF6FF);
  static const Color lightContactedFg = Color(0xFF7C3AED); // violet
  static const Color lightContactedBg = Color(0xFFF5F3FF);
  static const Color lightInterestedFg = Color(0xFF4338CA); // indigo
  static const Color lightInterestedBg = Color(0xFFEEF2FF);
  static const Color lightFollowUpFg = Color(0xFF0D9488);   // teal
  static const Color lightFollowUpBg = Color(0xFFE6FAF8);
  static const Color lightWonFg = Color(0xFF16A34A);        // green
  static const Color lightWonBg = Color(0xFFF0FDF4);
  static const Color lightLostFg = Color(0xFFDC2626);       // red
  static const Color lightLostBg = Color(0xFFFFF1F2);

  // Dark
  static const Color darkNewFg = Color(0xFF93C5FD);
  static const Color darkNewBg = Color(0xFF172554);
  static const Color darkContactedFg = Color(0xFFDDD6FE);
  static const Color darkContactedBg = Color(0xFF2E1065);
  static const Color darkInterestedFg = Color(0xFFC7D2FE);
  static const Color darkInterestedBg = Color(0xFF1E1B4B);
  static const Color darkFollowUpFg = Color(0xFF5EEAD4);
  static const Color darkFollowUpBg = Color(0xFF0F2F2E);
  static const Color darkWonFg = Color(0xFF86EFAC);
  static const Color darkWonBg = Color(0xFF052E16);
  static const Color darkLostFg = Color(0xFFFCA5A5);
  static const Color darkLostBg = Color(0xFF450A0A);

  static ({Color foreground, Color background}) forStatus(
    LeadStatus status, {
    required bool isDark,
  }) {
    if (isDark) {
      return switch (status) {
        LeadStatus.newLead => (foreground: darkNewFg, background: darkNewBg),
        LeadStatus.contacted =>
          (foreground: darkContactedFg, background: darkContactedBg),
        LeadStatus.interested =>
          (foreground: darkInterestedFg, background: darkInterestedBg),
        LeadStatus.followUp =>
          (foreground: darkFollowUpFg, background: darkFollowUpBg),
        LeadStatus.won => (foreground: darkWonFg, background: darkWonBg),
        LeadStatus.lost => (foreground: darkLostFg, background: darkLostBg),
      };
    } else {
      return switch (status) {
        LeadStatus.newLead => (foreground: lightNewFg, background: lightNewBg),
        LeadStatus.contacted =>
          (foreground: lightContactedFg, background: lightContactedBg),
        LeadStatus.interested =>
          (foreground: lightInterestedFg, background: lightInterestedBg),
        LeadStatus.followUp =>
          (foreground: lightFollowUpFg, background: lightFollowUpBg),
        LeadStatus.won => (foreground: lightWonFg, background: lightWonBg),
        LeadStatus.lost => (foreground: lightLostFg, background: lightLostBg),
      };
    }
  }
}
