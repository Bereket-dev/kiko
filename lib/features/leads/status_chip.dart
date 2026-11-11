import 'package:flutter/material.dart';
import '../../core/models/lead_status.dart';
import '../../core/widgets/app_status_pill.dart';

// ─────────────────────────────────────────────────────────────────────────────
// StatusChip  (read-only display)
// ─────────────────────────────────────────────────────────────────────────────

class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.status, this.onTap});

  final LeadStatus status;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return AppStatusPill(status: status, onTap: onTap, compact: true);
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// StatusPickerBottomSheet  (for Add/Edit form)
// ─────────────────────────────────────────────────────────────────────────────

class StatusPickerBottomSheet extends StatelessWidget {
  const StatusPickerBottomSheet({super.key, required this.current});

  final LeadStatus current;

  static Future<LeadStatus?> show(BuildContext context, LeadStatus current) {
    return AppStatusPickerSheet.show(context, current);
  }

  @override
  Widget build(BuildContext context) {
    return AppStatusPickerSheet(currentStatus: current);
  }
}
