// Pigeon IDL — AlarmManager scheduling
// Dart host API: Dart calls → Kotlin

import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(PigeonOptions(
  dartOut: 'lib/core/pigeon/alarms_api.g.dart',
  kotlinOut:
      'android/app/src/main/kotlin/com/bereket/kiko/pigeon/AlarmsApi.kt',
  kotlinOptions: KotlinOptions(package: 'com.bereket.kiko.pigeon'),
))

/// Descriptor for a single AlarmManager alarm.
class ScheduledAlarm {
  /// Unique identifier for this alarm (UUID string).
  late String alarmId;

  /// Unix epoch milliseconds at which the alarm should fire.
  late int triggerAtMs;

  /// Deep-link URI to navigate to when the user taps the notification.
  ///
  /// Example: "/leads/abc123" or "/call-plan/xyz456".
  late String routeUri;

  /// Short notification title shown to the user.
  late String title;

  /// Notification body text shown to the user.
  late String body;

  /// Optional phone number to dial when the user taps "Call" on the ring screen.
  String? phoneNumber;

  /// How many minutes to snooze. Null = use system default from settings.
  int? snoozeDurationMin;
}

@HostApi()
abstract class AlarmsApi {
  /// Schedule (or reschedule) the alarm described by [alarm].
  ///
  /// If an alarm with the same [alarmId] already exists it is replaced.
  /// Uses setAlarmClock() on API 21+ for exact delivery.
  void scheduleAlarm(ScheduledAlarm alarm);

  /// Cancel the alarm identified by [alarmId], if it exists.
  void cancelAlarm(String alarmId);

  /// Cancel all alarms registered by Kiko.
  void cancelAllAlarms();
}

/// Flutter → Kotlin: launch the system ringtone/music picker and return a
/// content:// URI string for the chosen sound (or null if cancelled).
@HostApi()
abstract class SoundPickerApi {
  /// Open the Android RingtoneManager picker.
  ///
  /// [currentUri] is highlighted as the current selection (may be null).
  /// Returns the chosen URI, "__silent__" if Silent was picked, or null if cancelled.
  @async
  String? pickSound(String? currentUri);

  /// Open the system audio document picker (device music / files).
  ///
  /// Returns a persistable content:// URI, or null if cancelled.
  @async
  String? pickMusic();

  /// Play a preview of the sound at [uri] using RingtoneManager.
  /// Stops any currently playing preview first.
  /// Pass null to stop without starting a new one.
  void previewSound(String? uri);

  /// Stop any preview started by [previewSound].
  void stopPreview();
}
