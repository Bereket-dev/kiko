import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Card primitives — light surfaces
//
// Three variants:
//   AppPinCard      list rows — white + hairline + soft shadow
//   AppSectionCard  forms / settings — same surface language
//   AppHeroPin      lead detail header
//
// Prefer spacing between rows over heavy chrome. Press: 0.97 scale, 150ms.
// ─────────────────────────────────────────────────────────────────────────────

List<BoxShadow>? _cardShadow(bool isLight) =>
    isLight ? AppShadows.soft : null;

// ── AppPinCard ────────────────────────────────────────────────────────────────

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

  /// Subtle 0.97 press scale when tappable.
  final bool enablePressScale;

  @override
  State<AppPinCard> createState() => _AppPinCardState();
}

class _AppPinCardState extends State<AppPinCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isLight = Theme.of(context).brightness == Brightness.light;
    final cardColor = widget.color ?? cs.surfaceContainerLowest;
    final interactive = widget.onTap != null || widget.onLongPress != null;
    final scale = interactive &&
            widget.enablePressScale &&
            _pressed
        ? AppDurations.pressScale
        : 1.0;

    Widget content = Padding(
      padding: widget.padding,
      child: widget.child,
    );

    if (interactive) {
      content = InkWell(
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        onHighlightChanged: widget.enablePressScale
            ? (v) => setState(() => _pressed = v)
            : null,
        borderRadius: widget.borderRadius,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: AppSpacing.minTouchTarget,
          ),
          child: content,
        ),
      );
    }

    return AnimatedScale(
      scale: scale,
      duration: AppDurations.pinPress,
      curve: Curves.easeOut,
      child: Container(
        margin: widget.margin,
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: widget.borderRadius,
          border: Border.all(color: cs.outline, width: 1),
          boxShadow: _cardShadow(isLight),
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: widget.borderRadius,
          clipBehavior: Clip.antiAlias,
          child: content,
        ),
      ),
    );
  }
}

// ── AppSectionCard ────────────────────────────────────────────────────────────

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
    final isLight = Theme.of(context).brightness == Brightness.light;
    final cardColor = color ?? cs.surfaceContainerLowest;

    final headerStyle = tt.labelSmall?.copyWith(
      color: cs.onSurfaceVariant,
      fontWeight: FontWeight.w600,
      letterSpacing: 0.8,
    );

    Widget body;
    if (header == null) {
      body = Padding(padding: padding, child: child);
    } else if (padding == EdgeInsets.zero) {
      // Settings-style: flush rows, but section title still inset like About.
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.lg,
              AppSpacing.lg,
              AppSpacing.sm,
            ),
            child: Text(header!.toUpperCase(), style: headerStyle),
          ),
          child,
        ],
      );
    } else {
      body = Padding(
        padding: padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(header!.toUpperCase(), style: headerStyle),
            const SizedBox(height: AppSpacing.md),
            child,
          ],
        ),
      );
    }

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
        boxShadow: _cardShadow(isLight),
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
    final isLight = Theme.of(context).brightness == Brightness.light;
    final cardColor = color ?? cs.surfaceContainerLowest;

    return Container(
      margin: margin,
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: borderRadius,
        border: Border.all(color: cs.outline, width: 1),
        boxShadow: isLight ? AppShadows.softLift : null,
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

  /// Ignored — border is always the theme outline.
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
