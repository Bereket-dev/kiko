import 'package:flutter/material.dart';

import 'app_tokens.dart';

/// Central Material 3 Theme Configuration for Kiko
abstract final class AppTheme {
  // ── Color Schemes ──────────────────────────────────────────────────────────

  static const ColorScheme lightColorScheme = ColorScheme(
    brightness: Brightness.light,
    primary: Color(0xFF1B5E20),
    onPrimary: Color(0xFFFFFFFF),
    primaryContainer: Color(0xFFC8E6C9),
    onPrimaryContainer: Color(0xFF002105),
    secondary: Color(0xFF0D47A1),
    onSecondary: Color(0xFFFFFFFF),
    secondaryContainer: Color(0xFFD1E4FF),
    onSecondaryContainer: Color(0xFF001D36),
    tertiary: Color(0xFF006874),
    onTertiary: Color(0xFFFFFFFF),
    tertiaryContainer: Color(0xFF9EEFFD),
    onTertiaryContainer: Color(0xFF001F24),
    error: Color(0xFFBA1A1A),
    onError: Color(0xFFFFFFFF),
    errorContainer: Color(0xFFFFDAD6),
    onErrorContainer: Color(0xFF410002),
    surface: Color(0xFFFBFDF8),
    onSurface: Color(0xFF191C19),
    surfaceDim: Color(0xFFF2F5F0),
    surfaceBright: Color(0xFFFBFDF8),
    surfaceContainerLowest: Color(0xFFFFFFFF),
    surfaceContainerLow: Color(0xFFF4F7F2),
    surfaceContainer: Color(0xFFEDF1EC),
    surfaceContainerHigh: Color(0xFFE7ECE6),
    surfaceContainerHighest: Color(0xFFE1E7E0),
    onSurfaceVariant: Color(0xFF414942),
    outline: Color(0xFF717971),
    outlineVariant: Color(0xFFC1C9BF),
    shadow: Color(0xFF000000),
    scrim: Color(0xFF000000),
    inverseSurface: Color(0xFF2E312E),
    onInverseSurface: Color(0xFFF0F1ED),
    inversePrimary: Color(0xFF81C784),
  );

  static const ColorScheme darkColorScheme = ColorScheme(
    brightness: Brightness.dark,
    primary: Color(0xFF81C784),
    onPrimary: Color(0xFF00390A),
    primaryContainer: Color(0xFF1B5E20),
    onPrimaryContainer: Color(0xFFA5D6A7),
    secondary: Color(0xFF9ECAFF),
    onSecondary: Color(0xFF003258),
    secondaryContainer: Color(0xFF00497D),
    onSecondaryContainer: Color(0xFFD1E4FF),
    tertiary: Color(0xFF82D3E0),
    onTertiary: Color(0xFF00363D),
    tertiaryContainer: Color(0xFF004F58),
    onTertiaryContainer: Color(0xFF9EEFFD),
    error: Color(0xFFFFB4AB),
    onError: Color(0xFF690005),
    errorContainer: Color(0xFF93000A),
    onErrorContainer: Color(0xFFFFDAD6),
    surface: Color(0xFF111411),
    onSurface: Color(0xFFE1E3DF),
    surfaceDim: Color(0xFF0C0F0C),
    surfaceBright: Color(0xFF373A37),
    surfaceContainerLowest: Color(0xFF0B0E0B),
    surfaceContainerLow: Color(0xFF191C19),
    surfaceContainer: Color(0xFF1D211D),
    surfaceContainerHigh: Color(0xFF282B27),
    surfaceContainerHighest: Color(0xFF333632),
    onSurfaceVariant: Color(0xFFC1C9BF),
    outline: Color(0xFF8B938A),
    outlineVariant: Color(0xFF414942),
    shadow: Color(0xFF000000),
    scrim: Color(0xFF000000),
    inverseSurface: Color(0xFFE1E3DF),
    onInverseSurface: Color(0xFF2E312E),
    inversePrimary: Color(0xFF1B5E20),
  );

  // ── Typography ─────────────────────────────────────────────────────────────

  /// Builds adaptive text theme with comfortable line heights for Amharic / Ethiopic script.
  static TextTheme _buildTextTheme(Brightness brightness) {
    final base = brightness == Brightness.dark
        ? ThemeData.dark().textTheme
        : ThemeData.light().textTheme;

    return base.copyWith(
      displayLarge: base.displayLarge?.copyWith(height: 1.25),
      displayMedium: base.displayMedium?.copyWith(height: 1.25),
      displaySmall: base.displaySmall?.copyWith(height: 1.28),
      headlineLarge: base.headlineLarge?.copyWith(height: 1.3),
      headlineMedium: base.headlineMedium?.copyWith(height: 1.32),
      headlineSmall: base.headlineSmall?.copyWith(height: 1.35, fontWeight: FontWeight.w600),
      titleLarge: base.titleLarge?.copyWith(height: 1.35, fontWeight: FontWeight.w600),
      titleMedium: base.titleMedium?.copyWith(height: 1.38, fontWeight: FontWeight.w600),
      titleSmall: base.titleSmall?.copyWith(height: 1.4, fontWeight: FontWeight.w600),
      bodyLarge: base.bodyLarge?.copyWith(fontSize: 16.0, height: 1.45),
      bodyMedium: base.bodyMedium?.copyWith(fontSize: 14.0, height: 1.45),
      bodySmall: base.bodySmall?.copyWith(fontSize: 12.0, height: 1.45),
      labelLarge: base.labelLarge?.copyWith(height: 1.4, fontWeight: FontWeight.w600),
      labelMedium: base.labelMedium?.copyWith(height: 1.4, fontWeight: FontWeight.w500),
      labelSmall: base.labelSmall?.copyWith(height: 1.4, fontWeight: FontWeight.w500),
    );
  }

  // ── Shared Theme Construction ──────────────────────────────────────────────

  static ThemeData get light => _build(lightColorScheme);
  static ThemeData get dark => _build(darkColorScheme);

  static ThemeData _build(ColorScheme colorScheme) {
    final isDark = colorScheme.brightness == Brightness.dark;
    final textTheme = _buildTextTheme(colorScheme.brightness);

    return ThemeData(
      useMaterial3: true,
      fontFamily: 'NotoSansEthiopic',
      fontFamilyFallback: const ['NotoSansEthiopic', 'Roboto'],
      colorScheme: colorScheme,
      textTheme: textTheme.apply(
        fontFamily: 'NotoSansEthiopic',
      ),
      scaffoldBackgroundColor: colorScheme.surface,

      // ── AppBar Theme ───────────────────────────────────────────────────────
      appBarTheme: AppBarTheme(
        backgroundColor: colorScheme.surface,
        foregroundColor: colorScheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 1,
        centerTitle: false,
        titleTextStyle: textTheme.titleLarge?.copyWith(
          color: colorScheme.onSurface,
          fontWeight: FontWeight.w600,
        ),
      ),

      // ── Navigation Bar Theme ───────────────────────────────────────────────
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: colorScheme.surfaceContainer,
        indicatorColor: colorScheme.primaryContainer,
        elevation: 2,
        height: 72,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final isSelected = states.contains(WidgetState.selected);
          return textTheme.labelMedium?.copyWith(
            color: isSelected ? colorScheme.onSurface : colorScheme.onSurfaceVariant,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final isSelected = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 24,
            color: isSelected ? colorScheme.onPrimaryContainer : colorScheme.onSurfaceVariant,
          );
        }),
      ),

      // ── Card Theme ─────────────────────────────────────────────────────────
      cardTheme: CardThemeData(
        color: colorScheme.surfaceContainerLowest,
        elevation: isDark ? 0 : 0.5,
        shadowColor: colorScheme.shadow.withValues(alpha: 0.1),
        shape: RoundedRectangleBorder(
          borderRadius: AppRadii.borderLg,
          side: BorderSide(
            color: colorScheme.outlineVariant.withValues(alpha: 0.6),
            width: 1,
          ),
        ),
        margin: EdgeInsets.zero,
      ),

      // ── Floating Action Button Theme ───────────────────────────────────────
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: colorScheme.primary,
        foregroundColor: colorScheme.onPrimary,
        elevation: AppElevation.level3,
        focusElevation: AppElevation.level4,
        hoverElevation: AppElevation.level4,
        shape: const RoundedRectangleBorder(
          borderRadius: AppRadii.borderLg,
        ),
      ),

      // ── Input Decoration Theme ─────────────────────────────────────────────
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colorScheme.surfaceContainerLow,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.md,
        ),
        border: OutlineInputBorder(
          borderRadius: AppRadii.borderMd,
          borderSide: BorderSide(color: colorScheme.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: AppRadii.borderMd,
          borderSide: BorderSide(color: colorScheme.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: AppRadii.borderMd,
          borderSide: BorderSide(color: colorScheme.primary, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: AppRadii.borderMd,
          borderSide: BorderSide(color: colorScheme.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: AppRadii.borderMd,
          borderSide: BorderSide(color: colorScheme.error, width: 2),
        ),
        labelStyle: textTheme.bodyMedium?.copyWith(
          color: colorScheme.onSurfaceVariant,
        ),
        hintStyle: textTheme.bodyMedium?.copyWith(
          color: colorScheme.outline,
        ),
      ),

      // ── Buttons ────────────────────────────────────────────────────────────
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(AppSpacing.minTouchTarget, AppSpacing.minTouchTarget),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.md),
          shape: const RoundedRectangleBorder(borderRadius: AppRadii.borderMd),
          textStyle: textTheme.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(AppSpacing.minTouchTarget, AppSpacing.minTouchTarget),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.md),
          shape: const RoundedRectangleBorder(borderRadius: AppRadii.borderMd),
          side: BorderSide(color: colorScheme.outlineVariant),
          textStyle: textTheme.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(AppSpacing.minTouchTarget, AppSpacing.minTouchTarget),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
          shape: const RoundedRectangleBorder(borderRadius: AppRadii.borderMd),
          textStyle: textTheme.labelLarge,
        ),
      ),

      // ── Bottom Sheet Theme ─────────────────────────────────────────────────
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colorScheme.surfaceContainerLowest,
        modalBackgroundColor: colorScheme.surfaceContainerLowest,
        elevation: AppElevation.level2,
        shape: const RoundedRectangleBorder(borderRadius: AppRadii.borderSheet),
        showDragHandle: true,
        dragHandleColor: colorScheme.outlineVariant,
        dragHandleSize: const Size(36, 4),
      ),

      // ── Dialog Theme ───────────────────────────────────────────────────────
      dialogTheme: DialogThemeData(
        backgroundColor: colorScheme.surfaceContainerLowest,
        elevation: AppElevation.level3,
        shape: const RoundedRectangleBorder(borderRadius: AppRadii.borderXl),
        titleTextStyle: textTheme.titleLarge?.copyWith(
          color: colorScheme.onSurface,
          fontWeight: FontWeight.w600,
        ),
      ),

      // ── Chip Theme ─────────────────────────────────────────────────────────
      chipTheme: ChipThemeData(
        backgroundColor: colorScheme.surfaceContainerLow,
        disabledColor: colorScheme.surfaceContainerLowest.withValues(alpha: 0.38),
        selectedColor: colorScheme.secondaryContainer,
        secondarySelectedColor: colorScheme.primaryContainer,
        labelStyle: textTheme.labelMedium?.copyWith(color: colorScheme.onSurface),
        secondaryLabelStyle: textTheme.labelMedium?.copyWith(color: colorScheme.onPrimaryContainer),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.xs),
        shape: const RoundedRectangleBorder(borderRadius: AppRadii.borderPill),
        side: BorderSide(color: colorScheme.outlineVariant.withValues(alpha: 0.5)),
      ),

      // ── Divider Theme ──────────────────────────────────────────────────────
      dividerTheme: DividerThemeData(
        color: colorScheme.outlineVariant.withValues(alpha: 0.5),
        thickness: 1,
        space: 1,
      ),

      // ── SnackBar Theme ─────────────────────────────────────────────────────
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: const RoundedRectangleBorder(borderRadius: AppRadii.borderMd),
        backgroundColor: colorScheme.inverseSurface,
        contentTextStyle: textTheme.bodyMedium?.copyWith(
          color: colorScheme.onInverseSurface,
        ),
        actionTextColor: colorScheme.inversePrimary,
      ),

      // ── ListTile Theme ─────────────────────────────────────────────────────
      listTileTheme: ListTileThemeData(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.xs,
        ),
        minLeadingWidth: 24,
        shape: const RoundedRectangleBorder(borderRadius: AppRadii.borderMd),
        iconColor: colorScheme.onSurfaceVariant,
        textColor: colorScheme.onSurface,
        titleTextStyle: textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w500),
        subtitleTextStyle: textTheme.bodyMedium?.copyWith(color: colorScheme.onSurfaceVariant),
      ),

      // ── Progress Indicator Theme ───────────────────────────────────────────
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: colorScheme.primary,
        linearTrackColor: colorScheme.surfaceContainerHighest,
        circularTrackColor: colorScheme.surfaceContainerHighest,
      ),

      // ── TabBar Theme ───────────────────────────────────────────────────────
      tabBarTheme: TabBarThemeData(
        labelColor: colorScheme.primary,
        unselectedLabelColor: colorScheme.onSurfaceVariant,
        indicatorColor: colorScheme.primary,
        labelStyle: textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600),
        unselectedLabelStyle: textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w500),
      ),

      // ── SearchBar Theme ────────────────────────────────────────────────────
      searchBarTheme: SearchBarThemeData(
        elevation: const WidgetStatePropertyAll(0),
        backgroundColor: WidgetStatePropertyAll(colorScheme.surfaceContainerHigh),
        shape: const WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: AppRadii.borderPill)),
        hintStyle: WidgetStatePropertyAll(textTheme.bodyMedium?.copyWith(color: colorScheme.outline)),
      ),

      // ── IconButton Theme ───────────────────────────────────────────────────
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(AppSpacing.minTouchTarget, AppSpacing.minTouchTarget),
          foregroundColor: colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
