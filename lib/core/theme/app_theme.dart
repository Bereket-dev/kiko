import 'package:flutter/material.dart';

import 'app_tokens.dart';

// ─────────────────────────────────────────────────────────────────────────────
// AppTheme — Pinterest-inspired pinboard visual language
//
// Key decisions vs the old M3 mint-green template:
//   • Warm off-white board surface (#FAF8F5) replaces the cold white/mint
//   • Forest accent (#2D6A4F) — one restrained green, not purple
//   • Terracotta (#C45C3A) for status-only highlights, not a primary accent
//   • Pin cards: white on warm board, 20dp radius, soft box-shadow
//   • No heavy border on every card; hairline only in dark mode
//   • Type weight: heavy title anchor / receding meta
// ─────────────────────────────────────────────────────────────────────────────

abstract final class AppTheme {
  // ── Light Color Scheme ─────────────────────────────────────────────────────

  static const ColorScheme lightColorScheme = ColorScheme(
    brightness: Brightness.light,

    primary:            AppPinboardColors.accentForest,
    onPrimary:          Color(0xFFFFFFFF),
    primaryContainer:   AppPinboardColors.accentForestLight,
    onPrimaryContainer: AppPinboardColors.accentForestOnDark,

    secondary:            AppPinboardColors.terracotta,
    onSecondary:          Color(0xFFFFFFFF),
    secondaryContainer:   AppPinboardColors.terracottaLight,
    onSecondaryContainer: Color(0xFF4A1500),

    tertiary:            Color(0xFF006874),
    onTertiary:          Color(0xFFFFFFFF),
    tertiaryContainer:   Color(0xFF9EEFFD),
    onTertiaryContainer: Color(0xFF001F24),

    error:            Color(0xFFBA1A1A),
    onError:          Color(0xFFFFFFFF),
    errorContainer:   Color(0xFFFFDAD6),
    onErrorContainer: Color(0xFF410002),

    // Warm board surfaces
    surface:                 AppPinboardColors.boardLight,
    onSurface:               AppPinboardColors.charcoalLight,
    surfaceDim:              Color(0xFFEEEBE7),
    surfaceBright:           AppPinboardColors.boardLight,
    surfaceContainerLowest:  AppPinboardColors.pinLight,
    surfaceContainerLow:     Color(0xFFF7F4F0),
    surfaceContainer:        Color(0xFFF2EFE9),
    surfaceContainerHigh:    Color(0xFFECE8E2),
    surfaceContainerHighest: AppPinboardColors.borderLight,

    onSurfaceVariant: AppPinboardColors.metaLight,
    outline:          Color(0xFF9A938C),
    outlineVariant:   AppPinboardColors.borderLight,
    shadow:           Color(0xFF000000),
    scrim:            Color(0xFF000000),
    inverseSurface:   Color(0xFF302C29),
    onInverseSurface: Color(0xFFF5F0EA),
    inversePrimary:   AppPinboardColors.accentForestDark,
  );

  // ── Dark Color Scheme ──────────────────────────────────────────────────────

  static const ColorScheme darkColorScheme = ColorScheme(
    brightness: Brightness.dark,

    primary:            AppPinboardColors.accentForestDark,
    onPrimary:          AppPinboardColors.accentForestOnDark,
    primaryContainer:   Color(0xFF1B4332),
    onPrimaryContainer: AppPinboardColors.accentForestDark,

    secondary:            AppPinboardColors.terracottaDark,
    onSecondary:          Color(0xFF4A1500),
    secondaryContainer:   Color(0xFF6B2D14),
    onSecondaryContainer: AppPinboardColors.terracottaDark,

    tertiary:            Color(0xFF82D3E0),
    onTertiary:          Color(0xFF00363D),
    tertiaryContainer:   Color(0xFF004F58),
    onTertiaryContainer: Color(0xFF9EEFFD),

    error:            Color(0xFFFFB4AB),
    onError:          Color(0xFF690005),
    errorContainer:   Color(0xFF93000A),
    onErrorContainer: Color(0xFFFFDAD6),

    // Deep warm board surfaces
    surface:                 AppPinboardColors.boardDark,
    onSurface:               AppPinboardColors.charcoalDark,
    surfaceDim:              Color(0xFF0A0908),
    surfaceBright:           Color(0xFF302C29),
    surfaceContainerLowest:  Color(0xFF0D0B09),
    surfaceContainerLow:     AppPinboardColors.boardDark,
    surfaceContainer:        AppPinboardColors.pinDark,
    surfaceContainerHigh:    AppPinboardColors.pinTonalDark,
    surfaceContainerHighest: Color(0xFF302C28),

    onSurfaceVariant: AppPinboardColors.metaDark,
    outline:          Color(0xFF7A746E),
    outlineVariant:   AppPinboardColors.borderDark,
    shadow:           Color(0xFF000000),
    scrim:            Color(0xFF000000),
    inverseSurface:   AppPinboardColors.charcoalDark,
    onInverseSurface: AppPinboardColors.boardDark,
    inversePrimary:   AppPinboardColors.accentForest,
  );

  // ── Typography ─────────────────────────────────────────────────────────────
  //
  // Name = heavy title anchor, meta recedes.
  // Line-heights expanded for Amharic / Ethiopic script.

  static TextTheme _buildTextTheme(Brightness brightness) {
    final base = brightness == Brightness.dark
        ? ThemeData.dark().textTheme
        : ThemeData.light().textTheme;

    return base.copyWith(
      displayLarge:   base.displayLarge?.copyWith(height: 1.25, fontWeight: FontWeight.w700),
      displayMedium:  base.displayMedium?.copyWith(height: 1.25, fontWeight: FontWeight.w700),
      displaySmall:   base.displaySmall?.copyWith(height: 1.28, fontWeight: FontWeight.w700),
      headlineLarge:  base.headlineLarge?.copyWith(height: 1.30, fontWeight: FontWeight.w700),
      headlineMedium: base.headlineMedium?.copyWith(height: 1.32, fontWeight: FontWeight.w600),
      headlineSmall:  base.headlineSmall?.copyWith(height: 1.35, fontWeight: FontWeight.w600),
      titleLarge:     base.titleLarge?.copyWith(height: 1.35, fontWeight: FontWeight.w700),
      titleMedium:    base.titleMedium?.copyWith(height: 1.38, fontWeight: FontWeight.w700),
      titleSmall:     base.titleSmall?.copyWith(height: 1.40, fontWeight: FontWeight.w600),
      bodyLarge:      base.bodyLarge?.copyWith(fontSize: 16.0, height: 1.50),
      bodyMedium:     base.bodyMedium?.copyWith(fontSize: 14.0, height: 1.50),
      bodySmall:      base.bodySmall?.copyWith(fontSize: 12.0, height: 1.50),
      labelLarge:     base.labelLarge?.copyWith(height: 1.40, fontWeight: FontWeight.w600),
      labelMedium:    base.labelMedium?.copyWith(height: 1.40, fontWeight: FontWeight.w500),
      labelSmall:     base.labelSmall?.copyWith(height: 1.40, fontWeight: FontWeight.w500),
    );
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  static ThemeData get light => _build(lightColorScheme);
  static ThemeData get dark  => _build(darkColorScheme);

  static ThemeData _build(ColorScheme cs) {
    final isDark = cs.brightness == Brightness.dark;
    final tt = _buildTextTheme(cs.brightness);

    return ThemeData(
      useMaterial3: true,
      fontFamily: 'NotoSansEthiopic',
      fontFamilyFallback: const ['NotoSansEthiopic', 'Roboto'],
      colorScheme: cs,
      textTheme: tt.apply(fontFamily: 'NotoSansEthiopic'),
      scaffoldBackgroundColor: cs.surface,

      // ── AppBar ──────────────────────────────────────────────────────────────
      appBarTheme: AppBarTheme(
        backgroundColor: cs.surface,
        foregroundColor: cs.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        centerTitle: false,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: tt.titleLarge?.copyWith(
          color: cs.onSurface,
          fontWeight: FontWeight.w700,
          fontFamily: 'NotoSansEthiopic',
        ),
      ),

      // ── Navigation Bar ──────────────────────────────────────────────────────
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: cs.surfaceContainerLow,
        indicatorColor: cs.primaryContainer,
        elevation: 0,
        height: 68,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final sel = states.contains(WidgetState.selected);
          return tt.labelMedium?.copyWith(
            color: sel ? cs.onSurface : cs.onSurfaceVariant,
            fontWeight: sel ? FontWeight.w700 : FontWeight.w500,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final sel = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 24,
            color: sel ? cs.onPrimaryContainer : cs.onSurfaceVariant,
          );
        }),
      ),

      // ── Card ────────────────────────────────────────────────────────────────
      // White pin on warm board, 20dp radius, soft shadow.
      // No border in light; hairline in dark.
      cardTheme: CardThemeData(
        color: cs.surfaceContainerLowest,
        elevation: isDark ? 0 : 1,
        shadowColor: const Color(0xFF000000).withValues(alpha: isDark ? 0.0 : 0.06),
        shape: RoundedRectangleBorder(
          borderRadius: AppRadii.pinCard,
          side: isDark
              ? BorderSide(
                  color: cs.outlineVariant.withValues(alpha: 0.5),
                  width: 0.5,
                )
              : BorderSide.none,
        ),
        margin: EdgeInsets.zero,
      ),

      // ── FAB ─────────────────────────────────────────────────────────────────
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: cs.primary,
        foregroundColor: cs.onPrimary,
        elevation: AppElevation.level3,
        shape: const RoundedRectangleBorder(
            borderRadius: AppRadii.borderLg),
      ),

      // ── Input ───────────────────────────────────────────────────────────────
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: cs.surfaceContainerLow,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.md,
        ),
        border: OutlineInputBorder(
          borderRadius: AppRadii.borderMd,
          borderSide: BorderSide(color: cs.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: AppRadii.borderMd,
          borderSide: BorderSide(color: cs.outlineVariant),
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
        hintStyle: tt.bodyMedium?.copyWith(color: cs.outline),
      ),

      // ── Buttons ─────────────────────────────────────────────────────────────
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(
              AppSpacing.minTouchTarget, AppSpacing.minTouchTarget),
          padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg, vertical: AppSpacing.md),
          shape: const RoundedRectangleBorder(
              borderRadius: AppRadii.borderMd),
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
          side: BorderSide(color: cs.outlineVariant),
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
        elevation: AppElevation.level2,
        shape: const RoundedRectangleBorder(
            borderRadius: AppRadii.borderSheet),
        showDragHandle: true,
        dragHandleColor: cs.outlineVariant,
        dragHandleSize: const Size(36, 4),
      ),

      // ── Dialog ──────────────────────────────────────────────────────────────
      dialogTheme: DialogThemeData(
        backgroundColor: cs.surfaceContainerLowest,
        elevation: AppElevation.level3,
        shape: const RoundedRectangleBorder(
            borderRadius: AppRadii.borderXxl),
        titleTextStyle: tt.titleLarge?.copyWith(
          color: cs.onSurface,
          fontWeight: FontWeight.w700,
        ),
      ),

      // ── Chip ────────────────────────────────────────────────────────────────
      chipTheme: ChipThemeData(
        backgroundColor: cs.surfaceContainerLow,
        disabledColor:
            cs.surfaceContainerLowest.withValues(alpha: 0.38),
        selectedColor: cs.primaryContainer,
        secondarySelectedColor: cs.primaryContainer,
        labelStyle: tt.labelMedium?.copyWith(color: cs.onSurface),
        secondaryLabelStyle: tt.labelMedium
            ?.copyWith(color: cs.onPrimaryContainer),
        padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm, vertical: AppSpacing.xs),
        shape: const RoundedRectangleBorder(
            borderRadius: AppRadii.borderPill),
        side: BorderSide(
            color: cs.outlineVariant.withValues(alpha: 0.5)),
      ),

      // ── Divider ─────────────────────────────────────────────────────────────
      dividerTheme: DividerThemeData(
        color: cs.outlineVariant.withValues(alpha: 0.5),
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
            WidgetStatePropertyAll(cs.surfaceContainerHigh),
        shape: const WidgetStatePropertyAll(RoundedRectangleBorder(
            borderRadius: AppRadii.borderPill)),
        hintStyle: WidgetStatePropertyAll(
            tt.bodyMedium?.copyWith(color: cs.outline)),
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
