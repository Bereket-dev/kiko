import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_tokens.dart';
import '../../l10n/app_localizations.dart';

/// Main shell with Stitch-style floating pill bottom navigation.
class MainShellScreen extends StatelessWidget {
  const MainShellScreen({
    super.key,
    required this.navigationShell,
  });

  final StatefulNavigationShell navigationShell;

  void _onDestinationSelected(int index) {
    navigationShell.goBranch(
      index,
      initialLocation: index == navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = cs.brightness == Brightness.dark;
    final index = navigationShell.currentIndex;

    final destinations = <({IconData icon, IconData selected, String label})>[
      (
        icon: Icons.people_outline_rounded,
        selected: Icons.people_rounded,
        label: l10n?.leads ?? 'Leads',
      ),
      (
        icon: Icons.call_outlined,
        selected: Icons.call_rounded,
        label: l10n?.recentCalls ?? 'Recent Calls',
      ),
      (
        icon: Icons.calendar_today_outlined,
        selected: Icons.calendar_month_rounded,
        label: 'Plans',
      ),
      (
        icon: Icons.settings_outlined,
        selected: Icons.settings_rounded,
        label: l10n?.settings ?? 'Settings',
      ),
    ];

    return Scaffold(
      body: navigationShell,
      extendBody: true,
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          0,
          AppSpacing.lg,
          AppSpacing.sm,
        ),
        child: Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.xs),
          child: Material(
            color: cs.surfaceContainerLowest,
            elevation: isDark ? 0 : AppElevation.level1,
            shadowColor: Colors.black.withValues(alpha: 0.08),
            shape: RoundedRectangleBorder(
              borderRadius: AppRadii.borderPill,
              side: BorderSide(
                color: isDark
                    ? cs.outlineVariant.withValues(alpha: 0.4)
                    : cs.outline,
                width: 1,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: SizedBox(
              height: 60,
              child: Row(
                children: List.generate(destinations.length, (i) {
                  final dest = destinations[i];
                  final selected = i == index;
                  final color = selected ? cs.primary : cs.onSurfaceVariant;
                  return Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 2,
                        vertical: AppSpacing.xs,
                      ),
                      child: Material(
                        color: selected
                            ? cs.primary.withValues(alpha: isDark ? 0.15 : 0.08)
                            : Colors.transparent,
                        borderRadius: AppRadii.borderPill,
                        child: InkWell(
                          onTap: () => _onDestinationSelected(i),
                          borderRadius: AppRadii.borderPill,
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            curve: Curves.easeOut,
                            padding: EdgeInsets.symmetric(
                              horizontal: selected ? AppSpacing.sm : 0,
                              vertical: AppSpacing.xs,
                            ),
                            child: selected
                                ? Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(dest.selected,
                                          size: 20, color: color),
                                      const SizedBox(width: 4),
                                      Flexible(
                                        child: Text(
                                          dest.label,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          softWrap: false,
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(
                                            color: color,
                                            fontWeight: FontWeight.w600,
                                            fontSize: 11,
                                            height: 1.1,
                                          ),
                                        ),
                                      ),
                                    ],
                                  )
                                : Center(
                                    child: Icon(dest.icon,
                                        size: 22, color: color),
                                  ),
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
