import 'package:flutter/material.dart';

import '../models/lead_status.dart';
import '../theme/app_tokens.dart';
import 'app_bottom_sheet.dart';

// ─────────────────────────────────────────────────────────────────────────────
// AppStatusPill — pill with pillMorph (220 ms) color animation on status change
// ─────────────────────────────────────────────────────────────────────────────

class AppStatusPill extends StatelessWidget {
  const AppStatusPill({
    super.key,
    required this.status,
    this.onTap,
    this.compact = false,
  });

  final LeadStatus status;
  final VoidCallback? onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = AppStatusColors.forStatus(status, isDark: isDark);

    final hPad = compact ? 7.0 : AppSpacing.md;
    final vPad = compact ? 3.0 : (AppSpacing.xs + 2.0);

    Widget pill = AnimatedContainer(
      duration: AppDurations.pillMorph,
      curve: Curves.easeInOut,
      padding: EdgeInsets.symmetric(horizontal: hPad, vertical: vPad),
      decoration: BoxDecoration(
        color: colors.background,
        borderRadius: AppRadii.borderPill,
        // No border on compact — the fill color is distinct enough
        border: compact
            ? null
            : Border.all(
                color: colors.foreground.withValues(alpha: 0.25),
                width: 1,
              ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: AppDurations.pillMorph,
            curve: Curves.easeInOut,
            width: compact ? 6 : 7,
            height: compact ? 6 : 7,
            decoration: BoxDecoration(
              color: colors.foreground,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: AppSpacing.xs + 1),
          Flexible(
            child: AnimatedDefaultTextStyle(
              duration: AppDurations.pillMorph,
              curve: Curves.easeInOut,
              style: TextStyle(
                color: colors.foreground,
                fontWeight: FontWeight.w600,
                fontSize: compact ? 10.5 : 12,
                letterSpacing: 0.1,
              ),
              child: Text(
                status.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
          if (onTap != null) ...[
            const SizedBox(width: AppSpacing.xs),
            Icon(Icons.keyboard_arrow_down_rounded,
                size: 13, color: colors.foreground),
          ],
        ],
      ),
    );

    if (onTap != null) {
      pill = InkWell(
        onTap: onTap,
        borderRadius: AppRadii.borderPill,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: AppSpacing.minTouchTarget,
            minWidth: AppSpacing.minTouchTarget,
          ),
          child: Center(child: pill),
        ),
      );
    }

    return Semantics(
      label: 'Lead status: ${status.label}',
      button: onTap != null,
      child: pill,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// AppStatusPickerSheet
// ─────────────────────────────────────────────────────────────────────────────

class AppStatusPickerSheet extends StatelessWidget {
  const AppStatusPickerSheet({super.key, required this.currentStatus});

  final LeadStatus currentStatus;

  static Future<LeadStatus?> show(BuildContext context, LeadStatus current) {
    return AppBottomSheet.show<LeadStatus>(
      context: context,
      builder: (_) => AppStatusPickerSheet(currentStatus: current),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return AppBottomSheet(
      title: 'Change Status',
      scrollable: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: LeadStatus.values.map((s) {
          final isSelected = s == currentStatus;
          final c = AppStatusColors.forStatus(s, isDark: isDark);
          return InkWell(
            onTap: () => Navigator.of(context).pop(s),
            borderRadius: AppRadii.borderMd,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: AppSpacing.minTouchTarget,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                child: Row(
                  children: [
                    Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: c.background,
                        shape: BoxShape.circle,
                        border: Border.all(color: c.foreground, width: 2),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Text(
                        s.label,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          fontWeight: isSelected
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                      ),
                    ),
                    if (isSelected)
                      Icon(Icons.check_circle_rounded, color: cs.primary),
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}
