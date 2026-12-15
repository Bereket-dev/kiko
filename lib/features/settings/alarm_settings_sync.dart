import 'package:flutter/services.dart';

import '../../core/settings/app_settings.dart';

// ─────────────────────────────────────────────────────────────────────────────
// AlarmSettingsSync
// ─────────────────────────────────────────────────────────────────────────────
//
// Pushes alarm ring preferences from Dart AppSettings to the native-side
// "kiko_alarm_prefs" SharedPreferences so AlarmSoundHelper / AlarmRingActivity
// can read them without a running Flutter engine.
//
// Call [sync] after any alarm setting change.
// ─────────────────────────────────────────────────────────────────────────────

class AlarmSettingsSync {
  static const _channel =
      MethodChannel('com.bereket.kiko/alarm_settings_sync');

  /// Push all alarm-related settings to native.
  static Future<void> sync(AppSettings settings) async {
    try {
      await _channel.invokeMethod<void>('syncAlarmSettings', {
        'soundUri':          settings.alarmSoundUri,
        'soundMode':         settings.alarmSoundMode,
        'vibrationEnabled':  settings.alarmVibrationEnabled,
        'snoozeDurationMin': settings.alarmSnoozeDurationMin,
      });
    } on PlatformException catch (e) {
      // Non-fatal: native side may be unavailable during tests.
      // ignore: avoid_print
      print('AlarmSettingsSync: $e');
    }
  }
}
