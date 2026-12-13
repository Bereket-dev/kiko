import 'package:flutter/material.dart';

import 'app_tokens.dart';

// ─────────────────────────────────────────────────────────────────────────────
// AppTheme — Kiko Signal Field (Stitch Option A)
//
// Cool-toned flat utility:
//   • Glacier slate board (#EDF2F7) / Midnight navy (#080C14)
//   • Electric Cobalt (#2563EB) primary CTAs & nav
//   • Signal Teal (#0D9488) call actions
//   • Hierarchy via tonal surfaces + 1px borders — no drop shadows
// ─────────────────────────────────────────────────────────────────────────────

abstract final class AppTheme {
  // ── Light Color Scheme ─────────────────────────────────────────────────────

  static const ColorScheme lightColorScheme = ColorScheme(
    brightness: Brightness.light,

    primary: AppPinboardColors.accentCobalt,
    onPrimary: Color(0xFFFFFFFF),
    primaryContainer: AppPinboardColors.accentCobaltContainerLight,
    onPrimaryContainer: AppPinboardColors.accentCobaltOnContainerLight,

    secondary: AppPinboardColors.accentTeal,
    onSecondary: AppPinboardColors.accentTealOn,
    secondaryContainer: AppPinboardColors.accentTealContainerLight,
    onSecondaryContainer: AppPinboardColors.accentTealOnContainerLight,

    tertiary: AppPinboardColors.infoOnContainerLight,
    onTertiary: Color(0xFFFFFFFF),
    tertiaryContainer: AppPinboardColors.infoContainerLight,
    onTertiaryContainer: AppPinboardColors.infoOnContainerLight,

    error: AppPinboardColors.error,
    onError: Color(0xFFFFFFFF),
    errorContainer: AppPinboardColors.errorContainerLight,
    onErrorContainer: AppPinboardColors.errorOnContainerLight,

    surface: AppPinboardColors.boardLight,
    onSurface: AppPinboardColors.charcoalLight,
    surfaceDim: Color(0xFFEBEEF3),
    surfaceBright: AppPinboardColors.boardLight,
    surfaceContainerLowest: AppPinboardColors.pinLight,
    surfaceContainerLow: Color(0xFFFAFBFC),
    surfaceContainer: AppPinboardColors.pinTonalLight,
    surfaceContainerHigh: Color(0xFFEBEEF3),
    surfaceContainerHighest: AppPinboardColors.borderLight,

    onSurfaceVariant: AppPinboardColors.metaLight,
    outline: AppPinboardColors.borderLight,
    outlineVariant: Color(0xFFF0F2F5),
    shadow: Color(0xFF000000),
    scrim: Color(0xFF000000),
    inverseSurface: Color(0xFF0D1117),
    onInverseSurface: Color(0xFFF0F4FA),
    inversePrimary: AppPinboardColors.accentCobaltOnContainerDark,
  );

  // ── Dark Color Scheme ──────────────────────────────────────────────────────

  static const ColorScheme darkColorScheme = ColorScheme(
    brightness: Brightness.dark,

    primary: AppPinboardColors.accentCobalt,
    onPrimary: Color(0xFFFFFFFF),
    primaryContainer: AppPinboardColors.accentCobaltContainerDark,
    onPrimaryContainer: AppPinboardColors.accentCobaltOnContainerDark,

    secondary: AppPinboardColors.accentTeal,
    onSecondary: Color(0xFFFFFFFF),
    secondaryContainer: AppPinboardColors.accentTealContainerDark,
    onSecondaryContainer: AppPinboardColors.accentTealOnContainerDark,

    tertiary: AppPinboardColors.infoOnContainerDark,
    onTertiary: AppPinboardColors.infoContainerDark,
    tertiaryContainer: AppPinboardColors.infoContainerDark,
    onTertiaryContainer: AppPinboardColors.infoOnContainerDark,

    error: AppPinboardColors.error,
    onError: Color(0xFFFFFFFF),
    errorContainer: AppPinboardColors.errorContainerDark,
    onErrorContainer: AppPinboardColors.errorOnContainerDark,

    surface: AppPinboardColors.boardDark,
    onSurface: AppPinboardColors.charcoalDark,
    surfaceDim: Color(0xFF05070C),
    surfaceBright: Color(0xFF1E293B),
    surfaceContainerLowest: Color(0xFF05070C),
    surfaceContainerLow: AppPinboardColors.boardDark,
    surfaceContainer: AppPinboardColors.pinDark,
    surfaceContainerHigh: AppPinboardColors.pinTonalDark,
    surfaceContainerHighest: Color(0xFF1E293B),

    onSurfaceVariant: AppPinboardColors.metaDark,
    outline: AppPinboardColors.borderDark,
    outlineVariant: AppPinboardColors.borderDark,
    shadow: Color(0xFF000000),
    scrim: Color(0xFF000000),
    inverseSurface: AppPinboardColors.charcoalDark,
    onInverseSurface: AppPinboardColors.boardDark,
    inversePrimary: AppPinboardColors.accentCobalt,
  );

  // ── Typography ─────────────────────────────────────────────────────────────
  //
  // Name = heavy title anchor, meta recedes.
  // Line-heights expanded for Amharic / Ethiopic script.
  // Font family stays NotoSansEthiopic (Stitch Inter/Jakarta → Ethiopic fallback).

  static TextTheme _buildTextTheme(Brightness brightness) {
    final base = brightness == Brightness.dark
        ? ThemeData.dark().textTheme
        : ThemeData.light().textTheme;

    return base.copyWith(
      displayLarge:
          base.displayLarge?.copyWith(height: 1.25, fontWeight: FontWeight.w700),
      displayMedium: base.displayMedium
          ?.copyWith(height: 1.25, fontWeight: FontWeight.w700),
      displaySmall:
          base.displaySmall?.copyWith(height: 1.28, fontWeight: FontWeight.w700),
      headlineLarge: base.headlineLarge
          ?.copyWith(height: 1.30, fontWeight: FontWeight.w700),
      headlineMedium: base.headlineMedium
          ?.copyWith(height: 1.32, fontWeight: FontWeight.w600),
      headlineSmall: base.headlineSmall
          ?.copyWith(height: 1.35, fontWeight: FontWeight.w600),
      titleLarge:
          base.titleLarge?.copyWith(height: 1.35, fontWeight: FontWeight.w700),
      titleMedium:
          base.titleMedium?.copyWith(height: 1.38, fontWeight: FontWeight.w700),
      titleSmall:
          base.titleSmall?.copyWith(height: 1.40, fontWeight: FontWeight.w600),
      bodyLarge: base.bodyLarge?.copyWith(fontSize: 16.0, height: 1.50),
      bodyMedium: base.bodyMedium?.copyWith(fontSize: 14.0, height: 1.50),
      bodySmall: base.bodySmall?.copyWith(fontSize: 12.0, height: 1.50),
      labelLarge:
          base.labelLarge?.copyWith(height: 1.40, fontWeight: FontWeight.w600),
      labelMedium:
          base.labelMedium?.copyWith(height: 1.40, fontWeight: FontWeight.w500),
      labelSmall:
          base.labelSmall?.copyWith(height: 1.40, fontWeight: FontWeight.w500),
    );
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  /// Latin / default — system font (fast first paint).
  static ThemeData get light => _build(lightColorScheme);

  /// Latin / default — system font (fast first paint).
  static ThemeData get dark => _build(darkColorScheme);

  /// Amharic — bundled Ethiopic face (~1MB); only loaded when locale is `am`.
  static ThemeData get lightAmharic =>
      _build(lightColorScheme, fontFamily: 'NotoSansEthiopic');

  /// Amharic — bundled Ethiopic face; only loaded when locale is `am`.
  static ThemeData get darkAmharic =>
      _build(darkColorScheme, fontFamily: 'NotoSansEthiopic');

  static ThemeData _build(ColorScheme cs, {String? fontFamily}) {
    final tt = _buildTextTheme(cs.brightness);
    final textTheme =
        fontFamily != null ? tt.apply(fontFamily: fontFamily) : tt;

    return ThemeData(
      useMaterial3: true,
      fontFamily: fontFamily,
      fontFamilyFallback: fontFamily != null
          ? const ['NotoSansEthiopic', 'Roboto']
          : const ['Roboto'],
      colorScheme: cs,
      textTheme: textTheme,
      scaffoldBackgroundColor: cs.surface,

      // ── AppBar ──────────────────────────────────────────────────────────────
      appBarTheme: AppBarTheme(
        backgroundColor: cs.surface,
        foregroundColor: cs.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0.5,     // hairline shadow only on scroll
        shadowColor: cs.outline.withValues(alpha: 0.5),
        centerTitle: false,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: textTheme.titleLarge?.copyWith(
          color: cs.onSurface,
          fontWeight: FontWeight.w700,
          fontFamily: fontFamily,
          letterSpacing: -0.3,
        ),
      ),

      // ── Navigation Bar ──────────────────────────────────────────────────────
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: cs.surfaceContainerLowest,
        indicatorColor: cs.primaryContainer,
        elevation: 0,
        height: 68,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final sel = states.contains(WidgetState.selected);
          return tt.labelMedium?.copyWith(
            color: sel ? cs.primary : cs.onSurfaceVariant,
            fontWeight: sel ? FontWeight.w700 : FontWeight.w500,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final sel = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 24,
            color: sel ? cs.primary : cs.onSurfaceVariant,
          );
        }),
      ),

      // ── Card — flat surface + 1px outline (Signal Field) ─────────────────────
      cardTheme: CardThemeData(
        color: cs.surfaceContainerLowest,
        elevation: 0,
        shadowColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadii.pinCard,
          side: BorderSide(color: cs.outline, width: 1),
        ),
        margin: EdgeInsets.zero,
      ),

      // ── FAB ─────────────────────────────────────────────────────────────────
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: cs.primary,
        foregroundColor: cs.onPrimary,
        elevation: 0,
        focusElevation: 0,
        hoverElevation: 0,
        highlightElevation: 0,
        shape: const RoundedRectangleBorder(borderRadius: AppRadii.borderLg),
      ),

      // ── Input ───────────────────────────────────────────────────────────────
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: cs.surfaceContainerLowest,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.md,
        ),
        border: OutlineInputBorder(
          borderRadius: AppRadii.borderMd,
          borderSide: BorderSide(color: cs.outline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: AppRadii.borderMd,
          borderSide: BorderSide(color: cs.outline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: AppRadii.borderMd,
          borderSide: BorderSide(color: cs.primary, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: AppRadii.borderMd,
          borderSide: BorderSide(color: cs.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: AppRadii.borderMd,
          borderSide: BorderSide(color: cs.error, width: 2),
        ),
        labelStyle: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
        hintStyle: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
      ),

      // ── Buttons ─────────────────────────────────────────────────────────────
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(
              AppSpacing.minTouchTarget, AppSpacing.minTouchTarget),
          padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg, vertical: AppSpacing.md),
          shape: const RoundedRectangleBorder(
              borderRadius: AppRadii.borderPill),
          textStyle: tt.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(
              AppSpacing.minTouchTarget, AppSpacing.minTouchTarget),
          padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg, vertical: AppSpacing.md),
          shape: const RoundedRectangleBorder(
              borderRadius: AppRadii.borderMd),
          side: BorderSide(color: cs.outline),
          textStyle: tt.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(
              AppSpacing.minTouchTarget, AppSpacing.minTouchTarget),
          padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md, vertical: AppSpacing.sm),
          shape: const RoundedRectangleBorder(
              borderRadius: AppRadii.borderMd),
          textStyle: tt.labelLarge,
        ),
      ),

      // ── Bottom Sheet ────────────────────────────────────────────────────────
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: cs.surfaceContainerLowest,
        modalBackgroundColor: cs.surfaceContainerLowest,
        elevation: 0,
        shape: const RoundedRectangleBorder(
            borderRadius: AppRadii.borderSheet),
        showDragHandle: true,
        dragHandleColor: cs.outline,
        dragHandleSize: const Size(36, 4),
      ),

      // ── Dialog ──────────────────────────────────────────────────────────────
      dialogTheme: DialogThemeData(
        backgroundColor: cs.surfaceContainerLowest,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadii.borderXxl,
          side: BorderSide(color: cs.outline),
        ),
        titleTextStyle: tt.titleLarge?.copyWith(
          color: cs.onSurface,
          fontWeight: FontWeight.w700,
        ),
      ),

      // ── Chip ────────────────────────────────────────────────────────────────
      chipTheme: ChipThemeData(
        backgroundColor: cs.surfaceContainerLowest,
        disabledColor: cs.surfaceContainer.withValues(alpha: 0.38),
        selectedColor: cs.primary,
        secondarySelectedColor: cs.primaryContainer,
        labelStyle: tt.labelMedium?.copyWith(color: cs.onSurface),
        secondaryLabelStyle:
            tt.labelMedium?.copyWith(color: cs.onPrimary),
        padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm, vertical: AppSpacing.xs),
        shape: const RoundedRectangleBorder(
            borderRadius: AppRadii.borderPill),
        side: BorderSide(color: cs.outline),
      ),

      // ── Divider ─────────────────────────────────────────────────────────────
      dividerTheme: DividerThemeData(
        color: cs.outline,
        thickness: 1,
        space: 1,
      ),

      // ── SnackBar ────────────────────────────────────────────────────────────
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: const RoundedRectangleBorder(
            borderRadius: AppRadii.borderMd),
        backgroundColor: cs.inverseSurface,
        contentTextStyle:
            tt.bodyMedium?.copyWith(color: cs.onInverseSurface),
        actionTextColor: cs.inversePrimary,
      ),

      // ── ListTile ────────────────────────────────────────────────────────────
      listTileTheme: ListTileThemeData(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.xs,
        ),
        minLeadingWidth: 24,
        shape: const RoundedRectangleBorder(
            borderRadius: AppRadii.borderMd),
        iconColor: cs.onSurfaceVariant,
        textColor: cs.onSurface,
        titleTextStyle:
            tt.bodyLarge?.copyWith(fontWeight: FontWeight.w500),
        subtitleTextStyle:
            tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
      ),

      // ── Progress Indicator ──────────────────────────────────────────────────
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: cs.primary,
        linearTrackColor: cs.surfaceContainerHighest,
        circularTrackColor: cs.surfaceContainerHighest,
      ),

      // ── TabBar ──────────────────────────────────────────────────────────────
      tabBarTheme: TabBarThemeData(
        labelColor: cs.primary,
        unselectedLabelColor: cs.onSurfaceVariant,
        indicatorColor: cs.primary,
        labelStyle:
            tt.labelLarge?.copyWith(fontWeight: FontWeight.w700),
        unselectedLabelStyle:
            tt.labelLarge?.copyWith(fontWeight: FontWeight.w500),
      ),

      // ── SearchBar ───────────────────────────────────────────────────────────
      searchBarTheme: SearchBarThemeData(
        elevation: const WidgetStatePropertyAll(0),
        backgroundColor:
            WidgetStatePropertyAll(cs.surfaceContainerLowest),
        shape: WidgetStatePropertyAll(RoundedRectangleBorder(
          borderRadius: AppRadii.borderPill,
          side: BorderSide(color: cs.outline),
        )),
        hintStyle: WidgetStatePropertyAll(
            tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
      ),

      // ── IconButton ──────────────────────────────────────────────────────────
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(
              AppSpacing.minTouchTarget, AppSpacing.minTouchTarget),
          foregroundColor: cs.onSurfaceVariant,
        ),
      ),
    );
  }
}
