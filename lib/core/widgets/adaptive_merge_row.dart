import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';

/// Responsive Row/Stack for Duplicate Merge Screen
///
/// On screens >= 360dp width, displays Existing and Draft side-by-side.
/// On narrow screens (< 360dp), gracefully stacks Existing and Draft vertically
/// so that Amharic script and long notes never overflow or clip.
class AdaptiveMergeRow extends StatelessWidget {
  const AdaptiveMergeRow({
    super.key,
    required this.label,
    required this.existingWidget,
    required this.draftWidget,
    required this.useDraft,
    required this.onToggle,
  });

  final String label;
  final Widget existingWidget;
  final Widget draftWidget;
  final bool useDraft;
  final ValueChanged<bool> onToggle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return LayoutBuilder(
      builder: (context, constraints) {
        final mediaQuery = MediaQuery.maybeOf(context);
        final scale = mediaQuery?.textScaler.scale(1.0) ?? 1.0;
        final isNarrow = constraints.maxWidth < 360 || scale > 1.3;

        if (isNarrow) {
          // Narrow screen or large text scale: Stacked layout
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  label,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: cs.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                GestureDetector(
                  onTap: () => onToggle(false),
                  child: _MergeCellContainer(
                    isSelected: !useDraft,
                    selectedColor: cs.primaryContainer,
                    borderColor: cs.primary,
                    title: 'Existing',
                    child: existingWidget,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                GestureDetector(
                  onTap: () => onToggle(true),
                  child: _MergeCellContainer(
                    isSelected: useDraft,
                    selectedColor: cs.secondaryContainer,
                    borderColor: cs.secondary,
                    title: 'Draft',
                    child: draftWidget,
                  ),
                ),
              ],
            ),
          );
        }

        // Standard screen: Side-by-side row
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs + 2),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 72,
                child: Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.sm),
                  child: Text(
                    label,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: cs.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              Expanded(
                child: GestureDetector(
                  onTap: () => onToggle(false),
                  child: _MergeCellContainer(
                    isSelected: !useDraft,
                    selectedColor: cs.primaryContainer,
                    borderColor: cs.primary,
                    child: existingWidget,
                  ),
                ),
              ),
              IconButton(
                icon: Icon(
                  useDraft
                      ? Icons.arrow_back_ios_new_rounded
                      : Icons.arrow_forward_ios_rounded,
                  size: 16,
                  color: cs.outline,
                ),
                tooltip: useDraft ? 'Keep existing' : 'Take draft',
                onPressed: () => onToggle(!useDraft),
              ),
              Expanded(
                child: GestureDetector(
                  onTap: () => onToggle(true),
                  child: _MergeCellContainer(
                    isSelected: useDraft,
                    selectedColor: cs.secondaryContainer,
                    borderColor: cs.secondary,
                    child: draftWidget,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _MergeCellContainer extends StatelessWidget {
  const _MergeCellContainer({
    required this.isSelected,
    required this.selectedColor,
    required this.borderColor,
    required this.child,
    this.title,
  });

  final bool isSelected;
  final Color selectedColor;
  final Color borderColor;
  final Widget child;
  final String? title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return AnimatedContainer(
      duration: AppDurations.quick,
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: isSelected
            ? selectedColor.withValues(alpha: 0.25)
            : cs.surfaceContainerLowest,
        borderRadius: AppRadii.borderMd,
        border: Border.all(
          color: isSelected ? borderColor : cs.outlineVariant.withValues(alpha: 0.5),
          width: isSelected ? 2 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (title != null) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    title!,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: isSelected ? borderColor : cs.outline,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (isSelected) ...[
                  const SizedBox(width: AppSpacing.xs),
                  Icon(Icons.check_circle_rounded, size: 14, color: borderColor),
                ],
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
          ],
          child,
        ],
      ),
    );
  }
}
