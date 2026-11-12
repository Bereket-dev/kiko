import 'package:flutter/material.dart';

import '../models/lead_status.dart';
import '../theme/app_tokens.dart';

/// Pill-shaped Status Chip with Material 3 styling and light/dark theme adaptation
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

    final horizontalPadding = compact ? AppSpacing.sm : AppSpacing.md;
    final verticalPadding = compact ? AppSpacing.xs : AppSpacing.xs + 2;

    Widget pill = Container(
      padding: EdgeInsets.symmetric(
        horizontal: horizontalPadding,
        vertical: verticalPadding,
      ),
      decoration: BoxDecoration(
        color: colors.background,
        borderRadius: AppRadii.borderPill,
        border: Border.all(
          color: colors.foreground.withValues(alpha: 0.3),
          width: 1,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              color: colors.foreground,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: AppSpacing.xs + 2),
          Flexible(
            child: Text(
              status.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: colors.foreground,
                fontWeight: FontWeight.w600,
                fontSize: compact ? 11 : 12,
                letterSpacing: 0.2,
              ),
            ),
          ),
          if (onTap != null) ...[
            const SizedBox(width: AppSpacing.xs),
            Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 14,
              color: colors.foreground,
            ),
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
      child: pill,
    );
  }
}

/// Standard Status Picker Bottom Sheet
class AppStatusPickerSheet extends StatelessWidget {
  const AppStatusPickerSheet({super.key, required this.currentStatus});

  final LeadStatus currentStatus;

  static Future<LeadStatus?> show(BuildContext context, LeadStatus current) {
    return showModalBottomSheet<LeadStatus>(
      context: context,
      isScrollControlled: true,
      builder: (_) => AppStatusPickerSheet(currentStatus: current),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: AppSpacing.sm,
              ),
              child: Text(
                'Change Status',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const Divider(),
            ...LeadStatus.values.map((status) {
              final isSelected = status == currentStatus;
              final colors = AppStatusColors.forStatus(status, isDark: isDark);

              return ListTile(
                leading: Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: colors.background,
                    shape: BoxShape.circle,
                    border: Border.all(color: colors.foreground, width: 2),
                  ),
                ),
                title: Text(
                  status.label,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
                trailing: isSelected
                    ? Icon(Icons.check_circle_rounded, color: cs.primary)
                    : null,
                onTap: () => Navigator.of(context).pop(status),
              );
            }),
          ],
        ),
      ),
    );
  }
}
