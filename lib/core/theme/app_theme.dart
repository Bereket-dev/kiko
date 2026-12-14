import 'package:flutter/material.dart';

import 'app_tokens.dart';

// ─────────────────────────────────────────────────────────────────────────────
// AppTheme — light, non-generic system
//
// One brand accent + neutrals. Hierarchy via weight & whitespace, not chrome.
// Ethiopic: NotoSansEthiopic when locale is `am` (Latin-only fonts can't).
// ─────────────────────────────────────────────────────────────────────────────

abstract final class AppTheme {
  // ── Light Color Scheme ─────────────────────────────────────────────────────

  static const ColorScheme lightColorScheme = ColorScheme(
    brightness: Brightness.light,

    primary: AppPinboardColors.accentCobalt,
    onPrimary: Color(0xFFFFFFFF),
    primaryContainer: AppPinboardColors.accentCobaltContainerLight,
    onPrimaryContainer: AppPinboardColors.accentCobaltOnContainerLight,

    secondary: AppPinboardColors.accentQuiet,
    onSecondary: AppPinboardColors.accentQuietOn,
    secondaryContainer: AppPinboardColors.accentQuietContainerLight,
    onSecondaryContainer: AppPinboardColors.accentQuietOnContainerLight,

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
    surfaceDim: Color(0xFFEEEEF0),
    surfaceBright: AppPinboardColors.boardLight,
    surfaceContainerLowest: AppPinboardColors.pinLight,
    surfaceContainerLow: Color(0xFFFAFAFA),
    surfaceContainer: AppPinboardColors.pinTonalLight,
    surfaceContainerHigh: Color(0xFFEEEEF0),
    surfaceContainerHighest: AppPinboardColors.borderLight,

    onSurfaceVariant: AppPinboardColors.metaLight,
    outline: AppPinboardColors.borderLight,
    outlineVariant: Color(0xFFF3F3F4),
    shadow: Color(0xFF000000),
    scrim: Color(0xFF000000),
    inverseSurface: Color(0xFF111111),
    onInverseSurface: Color(0xFFF5F5F5),
    inversePrimary: AppPinboardColors.accentCobaltOnContainerDark,
  );

  // ── Dark Color Scheme ──────────────────────────────────────────────────────

  static const ColorScheme darkColorScheme = ColorScheme(
    brightness: Brightness.dark,

    primary: AppPinboardColors.accentCobalt,
    onPrimary: Color(0xFFFFFFFF),
    primaryContainer: AppPinboardColors.accentCobaltContainerDark,
    onPrimaryContainer: AppPinboardColors.accentCobaltOnContainerDark,

    secondary: AppPinboardColors.accentQuietOnContainerDark,
    onSecondary: AppPinboardColors.boardDark,
    secondaryContainer: AppPinboardColors.accentQuietContainerDark,
    onSecondaryContainer: AppPinboardColors.accentQuietOnContainerDark,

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
    surfaceDim: Color(0xFF08080A),
    surfaceBright: Color(0xFF2A2A2E),
    surfaceContainerLowest: Color(0xFF08080A),
    surfaceContainerLow: AppPinboardColors.boardDark,
    surfaceContainer: AppPinboardColors.pinDark,
    surfaceContainerHigh: AppPinboardColors.pinTonalDark,
    surfaceContainerHighest: Color(0xFF2A2A2E),

    onSurfaceVariant: AppPinboardColors.metaDark,
    outline: AppPinboardColors.borderDark,
    outlineVariant: AppPinboardColors.borderDark,
    shadow: Color(0xFF000000),
    scrim: Color(0xFF000000),
    inverseSurface: AppPinboardColors.charcoalDark,
    onInverseSurface: AppPinboardColors.boardDark,
    inversePrimary: AppPinboardColors.accentCobalt,
  );

  // ── Typography — 12 / 14 / 16 / 20 / 28; weight creates hierarchy ───────────

  static TextTheme _buildTextTheme(Brightness brightness) {
    final onSurface = brightness == Brightness.dark
        ? AppPinboardColors.charcoalDark
        : AppPinboardColors.charcoalLight;
    final meta = brightness == Brightness.dark
        ? AppPinboardColors.metaDark
        : AppPinboardColors.metaLight;

    TextStyle base(double size, FontWeight weight, {double height = 1.4}) {
      return TextStyle(
        fontSize: size,
        fontWeight: weight,
        height: height,
        color: onSurface,
        letterSpacing: size >= AppTypeScale.lg ? -0.3 : 0,
      );
    }

    return TextTheme(
      displayLarge: base(AppTypeScale.xl, FontWeight.w600, height: 1.25),
      displayMedium: base(AppTypeScale.xl, FontWeight.w600, height: 1.25),
      displaySmall: base(AppTypeScale.xl, FontWeight.w600, height: 1.28),
      headlineLarge: base(AppTypeScale.xl, FontWeight.w600, height: 1.28),
      headlineMedium: base(AppTypeScale.lg, FontWeight.w600, height: 1.30),
      headlineSmall: base(AppTypeScale.lg, FontWeight.w600, height: 1.32),
      titleLarge: base(AppTypeScale.lg, FontWeight.w600, height: 1.32),
      titleMedium: base(AppTypeScale.md, FontWeight.w600, height: 1.38),
      titleSmall: base(AppTypeScale.sm, FontWeight.w600, height: 1.40),
      bodyLarge: base(AppTypeScale.md, FontWeight.w500, height: 1.50),
      bodyMedium: base(AppTypeScale.sm, FontWeight.w500, height: 1.50)
          .copyWith(color: onSurface),
      bodySmall: base(AppTypeScale.xs, FontWeight.w500, height: 1.50)
          .copyWith(color: meta),
      labelLarge: base(AppTypeScale.sm, FontWeight.w600, height: 1.40),
      labelMedium: base(AppTypeScale.xs, FontWeight.w500, height: 1.40)
          .copyWith(color: meta),
      labelSmall: base(AppTypeScale.xs, FontWeight.w500, height: 1.40)
          .copyWith(color: meta),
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
    final isLight = cs.brightness == Brightness.light;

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
        scrolledUnderElevation: 0,
        centerTitle: false,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: textTheme.titleLarge?.copyWith(
          color: cs.onSurface,
          fontWeight: FontWeight.w600,
          fontFamily: fontFamily,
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
            fontWeight: sel ? FontWeight.w600 : FontWeight.w500,
            fontSize: AppTypeScale.xs,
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

      // ── Card — white + hairline + soft shadow ────────────────────────────────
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

      // ── FAB — primary brand only ────────────────────────────────────────────
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: cs.primary,
        foregroundColor: cs.onPrimary,
        elevation: 0,
        focusElevation: 0,
        hoverElevation: 0,
        highlightElevation: 0,
        shape: const RoundedRectangleBorder(borderRadius: AppRadii.borderPill),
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
          borderSide: BorderSide(color: cs.primary, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: AppRadii.borderMd,
          borderSide: BorderSide(color: cs.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: AppRadii.borderMd,
          borderSide: BorderSide(color: cs.error, width: 1.5),
        ),
        labelStyle: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
        hintStyle: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
      ),

      // ── Buttons — pill primary; quiet text for secondary actions ────────────
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(
              AppSpacing.minTouchTarget, AppSpacing.minTouchTarget),
          padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg, vertical: AppSpacing.md),
          shape: const RoundedRectangleBorder(
              borderRadius: AppRadii.borderPill),
          textStyle: tt.labelLarge,
          elevation: 0,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(
              AppSpacing.minTouchTarget, AppSpacing.minTouchTarget),
          padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg, vertical: AppSpacing.md),
          shape: const RoundedRectangleBorder(
              borderRadius: AppRadii.borderPill),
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
              borderRadius: AppRadii.borderPill),
          textStyle: tt.labelLarge?.copyWith(fontWeight: FontWeight.w500),
          foregroundColor: cs.onSurfaceVariant,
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
          borderRadius: AppRadii.borderMd,
          side: BorderSide(color: cs.outline),
        ),
        titleTextStyle: tt.titleLarge?.copyWith(
          color: cs.onSurface,
          fontWeight: FontWeight.w600,
        ),
      ),

      // ── Chip — soft fills, pill shape ────────────────────────────────────────
      chipTheme: ChipThemeData(
        backgroundColor: cs.surfaceContainer,
        disabledColor: cs.surfaceContainer.withValues(alpha: 0.38),
        selectedColor: cs.primaryContainer,
        secondarySelectedColor: cs.primaryContainer,
        labelStyle: tt.labelMedium?.copyWith(color: cs.onSurface),
        secondaryLabelStyle:
            tt.labelMedium?.copyWith(color: cs.onPrimaryContainer),
        padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm, vertical: AppSpacing.xs),
        shape: const RoundedRectangleBorder(
            borderRadius: AppRadii.borderPill),
        side: BorderSide(color: cs.outline.withValues(alpha: isLight ? 0.0 : 1)),
      ),

      // ── Divider — prefer spacing; keep hairline when needed ─────────────────
      dividerTheme: DividerThemeData(
        color: cs.outline,
        thickness: 1,
        space: AppSpacing.lg,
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
          vertical: AppSpacing.sm,
        ),
        minLeadingWidth: 24,
        minVerticalPadding: AppSpacing.sm,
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
            tt.labelLarge?.copyWith(fontWeight: FontWeight.w600),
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
