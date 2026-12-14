// Pigeon IDL — Permissions and Android roles
// Dart host API: Dart calls → Kotlin

import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(PigeonOptions(
  dartOut: 'lib/core/pigeon/permissions_api.g.dart',
  kotlinOut:
      'android/app/src/main/kotlin/com/bereket/kiko/pigeon/PermissionsApi.kt',
  kotlinOptions: KotlinOptions(package: 'com.bereket.kiko.pigeon'),
))

/// Snapshot of every permission/role Kiko needs at runtime.
///
/// Values always reflect the current Android grant state — never simulated.
class PermissionStatus {
  /// Whether Kiko holds [RoleManager.ROLE_CALL_SCREENING].
  late bool hasCallScreening;

  /// Whether [Settings.canDrawOverlays] is true (SYSTEM_ALERT_WINDOW).
  late bool hasOverlay;

  /// Whether READ_CALL_LOG is granted.
  late bool hasCallLog;

  /// Whether READ_PHONE_STATE is granted.
  late bool hasPhoneState;

  /// Whether POST_NOTIFICATIONS is granted (always true below Android 13).
  late bool hasNotifications;

  /// Whether the app is exempt from battery optimisation.
  late bool hasBatteryOptimizationExempt;

  /// Whether READ_MEDIA_AUDIO (API 33+) or READ_EXTERNAL_STORAGE is granted.
  ///
  /// Used to discover OEM call recordings via MediaStore on any device.
  late bool hasAudioAccess;

  /// Whether [AlarmManager.canScheduleExactAlarms] is true (always true
  /// below Android 12). Required for on-time reminder / call-plan alarms.
  late bool hasExactAlarms;
}

@HostApi()
abstract class PermissionsApi {
  /// Return the current state of all required permissions/roles from Android.
  @async
  PermissionStatus checkPermissions();

  /// Request ROLE_CALL_SCREENING via RoleManager.
  ///
  /// Returns true only if the role is held after the system UI returns.
  @async
  bool requestCallScreeningRole();

  /// Open the system overlay-permission screen.
  ///
  /// Returns true only if [Settings.canDrawOverlays] is true afterwards.
  @async
  bool requestOverlayPermission();

  /// Request the READ_CALL_LOG runtime permission.
  ///
  /// Returns true only if Android reports the permission as granted.
  @async
  bool requestCallLogPermission();

  /// Request the READ_PHONE_STATE runtime permission.
  ///
  /// Returns true only if Android reports the permission as granted.
  @async
  bool requestPhoneStatePermission();

  /// Request POST_NOTIFICATIONS on Android 13+ (no-op / true on older APIs).
  ///
  /// Returns true only if notifications are allowed afterwards.
  @async
  bool requestNotificationsPermission();

  /// Request battery-optimisation exemption via PowerManager / Settings.
  ///
  /// Returns true only if the app is ignoring battery optimisations afterwards.
  @async
  bool requestBatteryOptimizationExemption();

  /// Request READ_MEDIA_AUDIO (API 33+) or READ_EXTERNAL_STORAGE (API 29–32).
  ///
  /// Returns true only if Android reports the permission as granted.
  @async
  bool requestAudioPermission();

  /// Open the system "Alarms & reminders" special-access screen (API 31+).
  ///
  /// Returns true only if [AlarmManager.canScheduleExactAlarms] is true after
  /// the user returns. No-op / true on older APIs.
  @async
  bool requestExactAlarmsPermission();

  /// Open the app's system settings page (for permanently denied permissions).
  void openAppSettings();
}
