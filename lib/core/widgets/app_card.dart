import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Card primitives — Signal Field flat surfaces
//
// Three variants:
//   AppPinCard      list rows — white/slate fill + 1px outline
//   AppSectionCard  forms / settings groups — tonal fill + 1px outline
//   AppHeroPin      lead detail header — full-bleed, larger radius
//
// All variants:
//   • Press: InkWell ripple only (no per-row AnimationController — keeps
//     long lists light)
//   • Minimum touch target 48dp when tappable
//   • Zero drop shadows — hierarchy via border + surface tone only
// ─────────────────────────────────────────────────────────────────────────────

// ── AppPinCard ────────────────────────────────────────────────────────────────
//
// Use for lead list rows and anywhere a single card-like item appears.
// Default: surface fill, 24dp radius, 1px outline.

class AppPinCard extends StatelessWidget {
  const AppPinCard({
    super.key,
    required this.child,
    this.padding = AppSpacing.cardPadding,
    this.margin,
    this.onTap,
    this.onLongPress,
    this.color,
    this.borderRadius = AppRadii.pinCard,
    this.enablePressScale = true,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Color? color;
  final BorderRadius borderRadius;

  /// Kept for API compatibility; scale animation removed for list performance.
  final bool enablePressScale;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final cardColor = color ?? cs.surfaceContainerLowest;

    Widget content = Padding(
      padding: padding,
      child: child,
    );

    final interactive = onTap != null || onLongPress != null;

    if (interactive) {
      content = InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: borderRadius,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: AppSpacing.minTouchTarget,
          ),
          child: content,
        ),
      );
    }

    return Container(
      margin: margin,
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: borderRadius,
        border: Border.all(
          color: cs.outline.withValues(alpha: 0.7),
          width: 0.5,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: borderRadius,
        clipBehavior: Clip.antiAlias,
        child: content,
      ),
    );
  }
}

// ── AppSectionCard ────────────────────────────────────────────────────────────
//
// Use for form sections, settings groups, and content boards.
// Same shape as AppPinCard but slightly more internal padding —
// it sits as a container rather than a floating card.

class AppSectionCard extends StatelessWidget {
  const AppSectionCard({
    super.key,
    required this.child,
    this.padding = AppSpacing.cardPadding,
    this.margin,
    this.onTap,
    this.color,
    this.borderRadius = AppRadii.pinCard,
    this.header,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final VoidCallback? onTap;
  final Color? color;
  final BorderRadius borderRadius;

  /// Optional section label drawn inside the card (e.g. "PHONES").
  final String? header;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final cardColor = color ?? cs.surfaceContainerLowest;

    final content = header == null
        ? child
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                header!.toUpperCase(),
                style: tt.labelSmall?.copyWith(
                  color: cs.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 1.2,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              child,
            ],
          );

    Widget body = Padding(padding: padding, child: content);

    if (onTap != null) {
      body = InkWell(
        onTap: onTap,
        borderRadius: borderRadius,
        child: ConstrainedBox(
          constraints:
              const BoxConstraints(minHeight: AppSpacing.minTouchTarget),
          child: body,
        ),
      );
    }

    return Container(
      margin: margin,
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: borderRadius,
        border: Border.all(color: cs.outline, width: 1),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: borderRadius,
        clipBehavior: Clip.antiAlias,
        child: body,
      ),
    );
  }
}

// ── AppHeroPin ────────────────────────────────────────────────────────────────
//
// Use for lead detail header — wider card, more radius on top corners,
// optional full-bleed image area above the content.

class AppHeroPin extends StatelessWidget {
  const AppHeroPin({
    super.key,
    required this.child,
    this.padding = AppSpacing.cardPadding,
    this.margin,
    this.heroImage,
    this.heroImageHeight = 180.0,
    this.borderRadius = AppRadii.pinCard,
    this.color,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;

  /// Optional image widget shown above [child] inside the card.
  final Widget? heroImage;

  /// Height of the hero image area.
  final double heroImageHeight;

  final BorderRadius borderRadius;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final cardColor = color ?? cs.surfaceContainerLowest;

    return Container(
      margin: margin,
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: borderRadius,
        border: Border.all(color: cs.outline, width: 1),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: borderRadius,
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (heroImage != null)
              SizedBox(
                height: heroImageHeight,
                child: heroImage,
              ),
            Padding(padding: padding, child: child),
          ],
        ),
      ),
    );
  }
}

// ── AppCard (deprecated) ─────────────────────────────────────────────────────
//
// Prefer AppPinCard / AppSectionCard / AppHeroPin. Kept temporarily so older
// tests that still construct AppCard compile; remove once callers are gone.

@Deprecated('Use AppPinCard, AppSectionCard, or AppHeroPin instead')
class AppCard extends StatelessWidget {
  @Deprecated('Use AppPinCard, AppSectionCard, or AppHeroPin instead')
  const AppCard({
    super.key,
    required this.child,
    this.padding = AppSpacing.cardPadding,
    this.margin,
    this.onTap,
    this.onLongPress,
    this.color,
    this.borderColor,
    this.borderRadius = AppRadii.pinCard,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Color? color;

  /// Ignored — border is always the theme outline (Signal Field 1px).
  final Color? borderColor;
  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) {
    return AppPinCard(
      padding: padding,
      margin: margin,
      onTap: onTap,
      onLongPress: onLongPress,
      color: color,
      borderRadius: borderRadius,
      child: child,
    );
  }
}
