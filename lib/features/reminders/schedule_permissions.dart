import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../settings/permission_status_controller.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Schedule permission helpers
// ─────────────────────────────────────────────────────────────────────────────
//
// Call plans / reminders need notifications + (preferably) exact alarms for a
// reliable workday. Exact alarms are special-access on Android 12+ and denied
// by default on Android 14 fresh installs — we prompt once, then continue even
// if denied (native code falls back to inexact AlarmManager.set).
// ─────────────────────────────────────────────────────────────────────────────

class SchedulePermissionResult {
  const SchedulePermissionResult({
    required this.hasNotifications,
    required this.hasExactAlarms,
  });

  final bool hasNotifications;
  final bool hasExactAlarms;

  bool get isFullyReady => hasNotifications && hasExactAlarms;
}

/// Ensures notifications (and prompts for exact alarms when missing).
///
/// Returns the post-prompt grant state. Never throws — scheduling may still
/// proceed with degraded delivery if exact alarms stay denied.
Future<SchedulePermissionResult> ensureSchedulePermissions({
  required BuildContext context,
  required WidgetRef ref,
}) async {
  final controller = ref.read(permissionStatusProvider.notifier);
  var status = ref.read(permissionStatusProvider).valueOrNull
      ?? await controller.refresh(quiet: true);

  if (!status.hasNotifications) {
    await controller.requestNotifications();
    status = ref.read(permissionStatusProvider).valueOrNull ?? status;
  }

  if (!status.hasExactAlarms && context.mounted) {
    final shouldAsk = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Allow on-time alarms?'),
        content: const Text(
          'Android needs “Alarms & reminders” so call plans and lead reminders '
          'fire at the time you chose during the workday.\n\n'
          'Without it, alerts may arrive a few minutes late.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Not now'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Allow'),
          ),
        ],
      ),
    );

    if (shouldAsk == true) {
      await controller.requestExactAlarms();
      status = ref.read(permissionStatusProvider).valueOrNull ?? status;
    }
  }

  return SchedulePermissionResult(
    hasNotifications: status.hasNotifications,
    hasExactAlarms: status.hasExactAlarms,
  );
}

/// User-facing success copy after a schedule was saved.
String scheduleSuccessMessage({
  required bool isCallPlan,
  required bool hasExactAlarms,
  required bool hasNotifications,
}) {
  final noun = isCallPlan ? 'Call plan' : 'Reminder';
  if (!hasNotifications) {
    return '$noun saved. Enable notifications to see the alert.';
  }
  if (!hasExactAlarms) {
    return '$noun scheduled. It may be a few minutes late until Alarms & reminders is allowed.';
  }
  return '$noun scheduled.';
}

/// Short snackbar copy for schedule failures (hides noisy PlatformException).
String scheduleFailureMessage(Object error) {
  final raw = error.toString();
  if (raw.contains('channel-error') || raw.contains('Unable to establish')) {
    return 'Could not reach the alarm service. Fully restart the app and try again.';
  }
  if (raw.contains('SecurityException') || raw.contains('exact')) {
    return 'Android blocked the alarm. Allow Alarms & reminders in system settings.';
  }
  return 'Failed to schedule. Please try again.';
}
