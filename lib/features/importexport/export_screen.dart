import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/providers.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_content_container.dart';
import '../search/lead_filter.dart';
import 'import_export_models.dart';

// ─────────────────────────────────────────────────────────────────────────────
// ExportScreen
// ─────────────────────────────────────────────────────────────────────────────
//
// Layout mirrors export-leads.html:
//   FORMAT section  — CSV / Excel (.xlsx) selector rows
//   SCOPE section   — All Leads / Current Filter selector rows
//   Info banner     — lead count + format summary
//   Export & Share CTA

class ExportScreen extends ConsumerStatefulWidget {
  /// Pass an active [LeadFilter] when the user enters from "Export filtered".
  const ExportScreen({super.key, this.activeFilter});

  final LeadFilter? activeFilter;

  @override
  ConsumerState<ExportScreen> createState() => _ExportScreenState();
}

class _ExportScreenState extends ConsumerState<ExportScreen> {
  ExportFormat _format = ExportFormat.csv;
  late ExportScope _scope;
  bool _exporting = false;

  @override
  void initState() {
    super.initState();
    _scope = (widget.activeFilter != null &&
            widget.activeFilter!.hasActiveFilters)
        ? ExportScope.filtered
        : ExportScope.all;
  }

  Future<void> _export() async {
    setState(() => _exporting = true);
    try {
      final repo = ref.read(importExportRepositoryProvider);
      final bundle = await repo.export(
        format: _format,
        scope: _scope,
        filter: widget.activeFilter ?? LeadFilter.empty,
      );

      final paths = await repo.saveToTempFiles(bundle);
      final xFiles = paths.map((p) => XFile(p)).toList();

      if (!mounted) return;

      await SharePlus.instance.share(
        ShareParams(
          files: xFiles,
          subject: 'Kiko export',
          text: _scope == ExportScope.all
              ? 'All leads export'
              : 'Filtered leads export',
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Export failed: $e'),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final hasActiveFilter = widget.activeFilter != null &&
        widget.activeFilter!.hasActiveFilters;

    // Total count from the already-watched stream. Filtered count is unknown
    // without a DB query — the banner falls back to a generic label.
    final totalCount =
        ref.watch(watchLeadsProvider).valueOrNull?.length ?? 0;

    final exportCount = _scope == ExportScope.all ? totalCount : null;
    final formatLabel = _format == ExportFormat.csv ? 'CSV' : 'Excel';

    return Scaffold(
      appBar: AppBar(title: const Text('Export Leads')),
      body: AppContentContainer(
        child: ListView(
          padding: AppSpacing.screenPadding,
          children: [
            // ── FORMAT ───────────────────────────────────────────────────────
            AppSectionCard(
              header: 'FORMAT',
              child: Column(
                children: [
                  _SelectorRow(
                    icon: Icons.description_outlined,
                    title: 'CSV',
                    subtitle: '.csv file, opens in Excel or Sheets',
                    selected: _format == ExportFormat.csv,
                    onTap: () => setState(() => _format = ExportFormat.csv),
                  ),
                  Divider(
                    height: 1,
                    indent: AppSpacing.lg + 46,
                    color: cs.outlineVariant.withValues(alpha: 0.5),
                  ),
                  _SelectorRow(
                    icon: Icons.table_chart_outlined,
                    title: 'Excel (.xlsx)',
                    subtitle: 'Native spreadsheet format',
                    selected: _format == ExportFormat.xlsx,
                    onTap: () =>
                        setState(() => _format = ExportFormat.xlsx),
                  ),
                ],
              ),
            ),

            const SizedBox(height: AppSpacing.md),

            // ── SCOPE ────────────────────────────────────────────────────────
            AppSectionCard(
              header: 'SCOPE',
              child: Column(
                children: [
                  _SelectorRow(
                    icon: Icons.people_outline_rounded,
                    title: 'All Leads',
                    subtitle: totalCount > 0
                        ? '$totalCount total leads'
                        : 'All leads in the database',
                    selected: _scope == ExportScope.all,
                    onTap: () => setState(() => _scope = ExportScope.all),
                  ),
                  Divider(
                    height: 1,
                    indent: AppSpacing.lg + 46,
                    color: cs.outlineVariant.withValues(alpha: 0.5),
                  ),
                  _SelectorRow(
                    icon: Icons.filter_list_rounded,
                    title: 'Current Filter',
                    subtitle: hasActiveFilter
                        ? 'Leads matching active filter'
                        : 'No active filter — same as All Leads',
                    selected: _scope == ExportScope.filtered,
                    onTap: hasActiveFilter
                        ? () =>
                            setState(() => _scope = ExportScope.filtered)
                        : null,
                    dimmed: !hasActiveFilter,
                  ),
                ],
              ),
            ),

            const SizedBox(height: AppSpacing.md),

            // ── Info banner ──────────────────────────────────────────────────
            Container(
              padding: AppSpacing.cardPadding,
              decoration: BoxDecoration(
                color: cs.secondaryContainer.withValues(alpha: 0.35),
                borderRadius: AppRadii.borderMd,
                border: Border.all(
                    color: cs.secondary.withValues(alpha: 0.2)),
              ),
              child: Row(
                children: [
                  Icon(Icons.info_outline_rounded,
                      size: 18, color: cs.secondary),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Text(
                      exportCount != null && exportCount > 0
                          ? '$exportCount leads will be exported to $formatLabel'
                          : 'Leads will be exported to $formatLabel',
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: cs.onSurfaceVariant),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: AppSpacing.xxl),

            // ── CTA ──────────────────────────────────────────────────────────
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                icon: _exporting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.share_rounded),
                label:
                    Text(_exporting ? 'Exporting…' : 'Export & Share'),
                onPressed: _exporting ? null : _export,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _SelectorRow
// ─────────────────────────────────────────────────────────────────────────────

class _SelectorRow extends StatelessWidget {
  const _SelectorRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
    this.dimmed = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback? onTap;
  final bool dimmed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final opacity = dimmed ? 0.45 : 1.0;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: AppSpacing.cardPadding,
        child: Row(
          children: [
            Icon(
              icon,
              size: 22,
              color: (selected ? cs.primary : cs.onSurfaceVariant)
                  .withValues(alpha: opacity),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: selected
                          ? FontWeight.w700
                          : FontWeight.w500,
                      color: cs.onSurface.withValues(alpha: opacity),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: cs.onSurfaceVariant.withValues(alpha: opacity),
                    ),
                  ),
                ],
              ),
            ),
            if (selected)
              Icon(Icons.check_circle_rounded,
                  size: 20, color: cs.primary),
          ],
        ),
      ),
    );
  }
}
