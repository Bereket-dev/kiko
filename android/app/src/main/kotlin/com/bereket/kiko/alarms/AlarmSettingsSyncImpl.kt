package com.bereket.kiko.alarms

import android.content.Context
import android.util.Log
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

private const val TAG     = "AlarmSettingsSyncImpl"
private const val CHANNEL = "com.bereket.kiko/alarm_settings_sync"

// ─────────────────────────────────────────────────────────────────────────────
// AlarmSettingsSyncImpl
// ─────────────────────────────────────────────────────────────────────────────
//
// Receives alarm ring preferences from Dart (AppSettings) and writes them to
// "kiko_alarm_prefs" SharedPreferences so AlarmSoundHelper / AlarmRingActivity
// can read them without a live Flutter engine.
//
// Dart calls:
//   syncAlarmSettings({
//     "soundUri":          String?,
//     "soundMode":         String,   // "default"|"custom"|"silent"
//     "vibrationEnabled":  bool,
//     "snoozeDurationMin": int,
//   })
// ─────────────────────────────────────────────────────────────────────────────

class AlarmSettingsSyncImpl(
    private val context: Context,
    binaryMessenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {

    private val channel = MethodChannel(binaryMessenger, CHANNEL)

    init {
        channel.setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "syncAlarmSettings" -> {
                val soundUri = call.argument<String?>("soundUri")
                val soundMode = call.argument<String>("soundMode") ?: "default"
                val vibrationEnabled = call.argument<Boolean>("vibrationEnabled") ?: true
                val snoozeDurationMin = (call.argument<Number>("snoozeDurationMin")?.toInt()) ?: 5

                AlarmSoundHelper.saveSoundMode(context, soundMode)
                AlarmSoundHelper.saveSoundUri(context, soundUri)
                AlarmSoundHelper.saveVibrationEnabled(context, vibrationEnabled)

                // Also persist snoozeDurationMin in the same prefs so
                // AlarmRingActivity can read it.
                context.getSharedPreferences(PREFS_ALARM_SOUND, Context.MODE_PRIVATE)
                    .edit()
                    .putInt("alarm_snooze_duration_min", snoozeDurationMin)
                    .apply()

                // Re-create notification channels so the new sound is applied.
                NotificationHelper.createChannels(context)

                Log.d(TAG, "Synced alarm settings: mode=$soundMode vibration=$vibrationEnabled snooze=${snoozeDurationMin}m")
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    fun detach() {
        channel.setMethodCallHandler(null)
    }
}
