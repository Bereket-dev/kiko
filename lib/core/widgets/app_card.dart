import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Pin card primitives — the visual language of the board
//
// Three variants:
//   AppPinCard      list rows — tonal fill, no border in light, hairline dark
//   AppSectionCard  forms / settings groups — same fill, slightly more padding
//   AppHeroPin      lead detail header — full-bleed, larger radius
//
// All variants:
//   • Press: 0.98× scale over 150 ms (AppDurations.pinPress)
//   • InkWell ripple clipped to the card's border radius
//   • Minimum touch target 48dp when tappable
// ─────────────────────────────────────────────────────────────────────────────

// ── AppPinCard ────────────────────────────────────────────────────────────────
//
// Use for lead list rows and anywhere a single pin-like item appears.
// Default: tonal fill (#FFFFFF on warm board), 20dp radius, soft shadow.

class AppPinCard extends StatefulWidget {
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

  /// Set to false when embedding non-interactive cards (e.g. loading skeletons).
  final bool enablePressScale;

  @override
  State<AppPinCard> createState() => _AppPinCardState();
}

class _AppPinCardState extends State<AppPinCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _scale;

  static const _pressedScale = 0.98;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: AppDurations.pinPress,
    );
    _scale = Tween<double>(begin: 1.0, end: _pressedScale).animate(
      CurvedAnimation(parent: _ctrl, curve: Curves.easeOut),
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _onTapDown(TapDownDetails _) {
    if (widget.enablePressScale && widget.onTap != null) {
      _ctrl.forward();
    }
  }

  void _onTapUp(TapUpDetails _) => _ctrl.reverse();
  void _onTapCancel() => _ctrl.reverse();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = cs.brightness == Brightness.dark;
    final cardColor = widget.color ?? cs.surfaceContainerLowest;

    Widget content = Padding(
      padding: widget.padding,
      child: widget.child,
    );

    final interactive = widget.onTap != null || widget.onLongPress != null;

    if (interactive) {
      content = GestureDetector(
        onTapDown: _onTapDown,
        onTapUp: _onTapUp,
        onTapCancel: _onTapCancel,
        child: InkWell(
          onTap: widget.onTap,
          onLongPress: widget.onLongPress,
          borderRadius: widget.borderRadius,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
                minHeight: AppSpacing.minTouchTarget),
            child: content,
          ),
        ),
      );
    }

    final card = Container(
      margin: widget.margin,
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: widget.borderRadius,
        // No border in light; hairline in dark.
        border: isDark
            ? Border.all(
                color: cs.outlineVariant.withValues(alpha: 0.45),
                width: 0.5,
              )
            : null,
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: const Color(0xFF000000).withValues(alpha: 0.055),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: widget.borderRadius,
        clipBehavior: Clip.antiAlias,
        child: content,
      ),
    );

    if (!widget.enablePressScale || !interactive) return card;

    return ScaleTransition(scale: _scale, child: card);
  }
}

// ── AppSectionCard ────────────────────────────────────────────────────────────
//
// Use for form sections, settings groups, and content boards.
// Same shape as AppPinCard but slightly more internal padding and no shadow —
// it sits as a container rather than a floating pin.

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
    final isDark = cs.brightness == Brightness.dark;
    final cardColor = color ?? cs.surfaceContainer;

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
        border: isDark
            ? Border.all(
                color: cs.outlineVariant.withValues(alpha: 0.4),
                width: 0.5,
              )
            : null,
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
    final isDark = cs.brightness == Brightness.dark;
    final cardColor = color ?? cs.surfaceContainerLowest;

    return Container(
      margin: margin,
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: borderRadius,
        border: isDark
            ? Border.all(
                color: cs.outlineVariant.withValues(alpha: 0.45),
                width: 0.5,
              )
            : null,
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: const Color(0xFF000000).withValues(alpha: 0.07),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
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

  /// Ignored — border is now derived from theme (none in light, hairline dark).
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
