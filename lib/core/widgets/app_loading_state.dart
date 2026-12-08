import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';
import 'app_card.dart';

/// Standard Material 3 Loading State Component
///
/// Designed to provide consistent, polished loading feedback across all screens.
/// Adheres strictly to no-overflow rules: adapts to small screens and text scale up to 2.0x.
class AppLoadingState extends StatelessWidget {
  const AppLoadingState({
    super.key,
    this.message,
    this.compact = false,
  });

  /// Optional descriptive message (e.g., 'Loading leads...', 'Please wait...')
  final String? message;

  /// When true, renders a compact indicator suitable for cards and list rows.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    if (compact) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: cs.primary,
                ),
              ),
              if (message != null) ...[
                const SizedBox(width: AppSpacing.sm),
                Flexible(
                  child: Text(
                    message!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: cs.onSurfaceVariant,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }

    return Semantics(
      label: message ?? 'Loading',
      liveRegion: true,
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHigh,
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: SizedBox(
                    width: 32,
                    height: 32,
                    child: CircularProgressIndicator(
                      strokeWidth: 3.0,
                      color: cs.primary,
                    ),
                  ),
                ),
              ),
              if (message != null) ...[
                const SizedBox(height: AppSpacing.lg),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 320),
                  child: Text(
                    message!,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Pin-card skeleton list matching Stitch `leads-loading-state`.
class AppPinSkeleton extends StatefulWidget {
  const AppPinSkeleton({
    super.key,
    this.count = 4,
    this.padding = AppSpacing.horizontalScreenPadding,
  });

  final int count;
  final EdgeInsetsGeometry padding;

  @override
  State<AppPinSkeleton> createState() => _AppPinSkeletonState();
}

class _AppPinSkeletonState extends State<AppPinSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final base = cs.surfaceContainerHighest;
    final highlight = cs.surfaceContainerLowest;

    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        return ListView.separated(
          padding: widget.padding.add(
            const EdgeInsets.only(top: AppSpacing.sm, bottom: AppSpacing.xxl),
          ),
          itemCount: widget.count,
          separatorBuilder: (_, _) =>
              const SizedBox(height: AppSpacing.pinCardGap),
          itemBuilder: (context, index) {
            return AppPinCard(
              enablePressScale: false,
              padding: AppSpacing.cardPadding,
              child: Row(
                children: [
                  _ShimmerBox(
                    width: AppSpacing.pinAvatarMd,
                    height: AppSpacing.pinAvatarMd,
                    radius: AppSpacing.pinAvatarMd / 2,
                    t: _ctrl.value,
                    base: base,
                    highlight: highlight,
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _ShimmerBox(
                          width: 140,
                          height: 14,
                          t: _ctrl.value,
                          base: base,
                          highlight: highlight,
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        _ShimmerBox(
                          width: 100,
                          height: 10,
                          t: _ctrl.value,
                          base: base,
                          highlight: highlight,
                        ),
                      ],
                    ),
                  ),
                  _ShimmerBox(
                    width: 40,
                    height: 40,
                    radius: AppRadii.md,
                    t: _ctrl.value,
                    base: base,
                    highlight: highlight,
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _ShimmerBox extends StatelessWidget {
  const _ShimmerBox({
    required this.width,
    required this.height,
    required this.t,
    required this.base,
    required this.highlight,
    this.radius = 6,
  });

  final double width;
  final double height;
  final double t;
  final Color base;
  final Color highlight;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final color = Color.lerp(base, highlight, (t < 0.5 ? t : 1 - t) * 2)!;
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}
