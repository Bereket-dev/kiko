import 'package:flutter/material.dart';

import '../models/lead_status.dart';

// ─────────────────────────────────────────────────────────────────────────────
// AppSpacing — strict 4/8px scale (8, 12, 16, 24, 32)
// Generous whitespace is the main "light app" lever.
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
  static const EdgeInsets compactCardPadding =
      EdgeInsets.symmetric(horizontal: md, vertical: sm);
  static const EdgeInsets horizontalScreenPadding =
      EdgeInsets.symmetric(horizontal: lg);
  static const EdgeInsets bottomSheetPadding =
      EdgeInsets.fromLTRB(lg, sm, lg, xl);

  /// Vertical spacing between list rows — prefer gap over heavy boxes.
  static const double pinCardGap = 12.0;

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
// AppRadii — one scale: 12 for cards/inputs, 999 for pills & primary buttons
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

  /// Cards / surfaces — locked to 12dp.
  static const BorderRadius pinCard = BorderRadius.all(rMd);
}

// ─────────────────────────────────────────────────────────────────────────────
// AppElevation / AppShadows — hairline border + very soft shadow (no heavy lift)
// ─────────────────────────────────────────────────────────────────────────────

abstract final class AppElevation {
  static const double level0 = 0.0;
  static const double level1 = 1.0;
  static const double level2 = 2.0;
  static const double level3 = 4.0;
  static const double level4 = 6.0;
}

abstract final class AppShadows {
  /// Soft card lift: 0 1px 2px rgba(0,0,0,0.04)
  static const List<BoxShadow> soft = [
    BoxShadow(
      color: Color(0x0A000000),
      offset: Offset(0, 1),
      blurRadius: 2,
    ),
  ];

  /// Slightly stronger for hero / modal surfaces only.
  static const List<BoxShadow> softLift = [
    BoxShadow(
      color: Color(0x0A000000),
      offset: Offset(0, 1),
      blurRadius: 2,
    ),
    BoxShadow(
      color: Color(0x08000000),
      offset: Offset(0, 4),
      blurRadius: 12,
    ),
  ];
}

// ─────────────────────────────────────────────────────────────────────────────
// AppDurations — 150–250ms ease-out; press scale 0.97
// ─────────────────────────────────────────────────────────────────────────────

abstract final class AppDurations {
  /// Card / button press scale (0.97×).
  static const Duration pinPress = Duration(milliseconds: 150);

  /// Bottom sheet entry (smooth, not a full-page jump).
  static const Duration sheetSpring = Duration(milliseconds: 250);

  /// Status pill color morph.
  static const Duration pillMorph = Duration(milliseconds: 220);

  // Legacy aliases kept for existing call sites.
  static const Duration quick = pinPress;
  static const Duration normal = Duration(milliseconds: 200);
  static const Duration emphasize = sheetSpring;

  /// Subtle press feedback scale.
  static const double pressScale = 0.97;
}

// ─────────────────────────────────────────────────────────────────────────────
// AppTypeScale — 5 sizes only; hierarchy via weight (500–600), not many sizes
//
// Latin: system UI font (Roboto on Android). Amharic: NotoSansEthiopic.
// Inter / Geist / Plus Jakarta lack Ethiopic glyphs — keep one Latin face +
// Ethiopic fallback rather than a Latin-only display font.
// ─────────────────────────────────────────────────────────────────────────────

abstract final class AppTypeScale {
  static const double xs = 12.0;
  static const double sm = 14.0;
  static const double md = 16.0;
  static const double lg = 20.0;
  static const double xl = 28.0;
}

// ─────────────────────────────────────────────────────────────────────────────
// AppPinboardColors — light app neutrals + one brand accent
//
//   Background  #F7F7F8
//   Cards       #FFFFFF
//   Text         #111111
//   Secondary   #6B7280
//   Borders     #EBEBEB
//   Brand       #2563EB  (buttons, active states only)
// ─────────────────────────────────────────────────────────────────────────────

abstract final class AppPinboardColors {
  // Light surfaces
  static const Color boardLight = Color(0xFFF7F7F8);
  static const Color pinLight = Color(0xFFFFFFFF);
  static const Color pinTonalLight = Color(0xFFF0F0F2);
  static const Color charcoalLight = Color(0xFF111111);

  // Dark surfaces — same philosophy, inverted
  static const Color boardDark = Color(0xFF0C0C0E);
  static const Color pinDark = Color(0xFF161618);
  static const Color pinTonalDark = Color(0xFF1E1E22);
  static const Color charcoalDark = Color(0xFFF5F5F5);

  // Primary — single brand (Electric Cobalt), used sparingly
  static const Color accentCobalt = Color(0xFF2563EB);
  static const Color accentCobaltContainerLight = Color(0xFFEFF4FF);
  static const Color accentCobaltOnContainerLight = Color(0xFF1D4ED8);
  static const Color accentCobaltContainerDark = Color(0xFF172554);
  static const Color accentCobaltOnContainerDark = Color(0xFF93C5FD);

  // Quiet secondary for Material slots (not a second brand)
  static const Color accentQuiet = Color(0xFF374151);
  static const Color accentQuietOn = Color(0xFFFFFFFF);
  static const Color accentQuietContainerLight = Color(0xFFF3F4F6);
  static const Color accentQuietOnContainerLight = Color(0xFF1F2937);
  static const Color accentQuietContainerDark = Color(0xFF1F2937);
  static const Color accentQuietOnContainerDark = Color(0xFFE5E7EB);

  // Semantic call accent — use only on dial / call CTAs, not chrome
  static const Color accentTeal = Color(0xFF0D9488);
  static const Color accentTealOn = Color(0xFFFFFFFF);
  static const Color accentTealContainerLight = Color(0xFFE8F8F6);
  static const Color accentTealOnContainerLight = Color(0xFF0F766E);
  static const Color accentTealContainerDark = Color(0xFF0F2F2E);
  static const Color accentTealOnContainerDark = Color(0xFF5EEAD4);

  // Error
  static const Color error = Color(0xFFDC2626);
  static const Color errorContainerLight = Color(0xFFFEF2F2);
  static const Color errorOnContainerLight = Color(0xFFB91C1C);
  static const Color errorContainerDark = Color(0xFF450A0A);
  static const Color errorOnContainerDark = Color(0xFFFCA5A5);

  // Info
  static const Color infoContainerLight = Color(0xFFEFF6FF);
  static const Color infoOnContainerLight = Color(0xFF1D4ED8);
  static const Color infoContainerDark = Color(0xFF0C4A6E);
  static const Color infoOnContainerDark = Color(0xFF7DD3FC);

  // Neutrals
  static const Color borderLight = Color(0xFFEBEBEB);
  static const Color borderDark = Color(0xFF2A2A2E);
  static const Color metaLight = Color(0xFF6B7280);
  static const Color metaDark = Color(0xFF9CA3AF);

  // ── Legacy aliases ─────────────────────────────────────────────────────────
  static const Color accentForest = accentCobalt;
  static const Color accentForestLight = accentCobaltContainerLight;
  static const Color accentForestOnDark = accentCobaltContainerDark;
  static const Color accentForestDark = accentCobaltOnContainerDark;
  static const Color terracotta = accentTeal;
  static const Color terracottaLight = accentTealContainerLight;
  static const Color terracottaDark = accentTealOnContainerDark;
}

// ─────────────────────────────────────────────────────────────────────────────
// AppStatusColors — low-saturation fills so badges stay quiet
// ─────────────────────────────────────────────────────────────────────────────

abstract final class AppStatusColors {
  // Light — soft fills; foregrounds stay WCAG ≥4.5:1 on their fills
  static const Color lightNewFg = Color(0xFF1D4ED8);
  static const Color lightNewBg = Color(0xFFEFF6FF);
  static const Color lightContactedFg = Color(0xFF7C3AED);
  static const Color lightContactedBg = Color(0xFFF5F3FF);
  static const Color lightInterestedFg = Color(0xFF4F46E5);
  static const Color lightInterestedBg = Color(0xFFEEF2FF);
  static const Color lightFollowUpFg = Color(0xFF0F766E);
  static const Color lightFollowUpBg = Color(0xFFF0FDFA);
  static const Color lightWonFg = Color(0xFF15803D);
  static const Color lightWonBg = Color(0xFFF0FDF4);
  static const Color lightLostFg = Color(0xFFB91C1C);
  static const Color lightLostBg = Color(0xFFFEF2F2);

  // Dark
  static const Color darkNewFg = Color(0xFF93C5FD);
  static const Color darkNewBg = Color(0xFF1E293B);
  static const Color darkContactedFg = Color(0xFFDDD6FE);
  static const Color darkContactedBg = Color(0xFF1E1B2E);
  static const Color darkInterestedFg = Color(0xFFC7D2FE);
  static const Color darkInterestedBg = Color(0xFF1E1B2E);
  static const Color darkFollowUpFg = Color(0xFF5EEAD4);
  static const Color darkFollowUpBg = Color(0xFF134E4A);
  static const Color darkWonFg = Color(0xFF86EFAC);
  static const Color darkWonBg = Color(0xFF14532D);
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
