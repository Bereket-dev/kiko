package com.bereket.kiko.alarms

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.os.Build
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat

private const val TAG = "NotificationHelper"

const val CHANNEL_REMINDERS = "kiko_reminders"
const val CHANNEL_CALL_PLAN = "kiko_call_plan"

// ─────────────────────────────────────────────────────────────────────────────
// NotificationHelper
// ─────────────────────────────────────────────────────────────────────────────
//
// Creates notification channels and posts the shade / fullscreen-intent
// companion notification when an alarm fires.
//
// Continuous ringing is owned by AlarmRingActivity (MediaPlayer). Channel
// sound is kept for the case where the Activity cannot start; vibration /
// sound preferences still apply via AlarmSoundHelper at ring time.
// ─────────────────────────────────────────────────────────────────────────────

object NotificationHelper {

    /**
     * (Re)create alarm notification channels with the current sound preference.
     * Deletes then recreates so a newly picked sound takes effect immediately.
     */
    fun createChannels(context: Context) {
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val soundUri = AlarmSoundHelper.resolveUri(context)

        for (channelId in listOf(CHANNEL_REMINDERS, CHANNEL_CALL_PLAN)) {
            nm.deleteNotificationChannel(channelId)

            val channel = NotificationChannel(
                channelId,
                if (channelId == CHANNEL_CALL_PLAN) "Call Plans" else "Lead Reminders",
                NotificationManager.IMPORTANCE_HIGH,
            ).apply {
                description = if (channelId == CHANNEL_CALL_PLAN)
                    "Scheduled call-plan sessions"
                else
                    "Reminders for individual leads"

                enableLights(true)

                if (soundUri != null) {
                    setSound(
                        soundUri,
                        AudioAttributes.Builder()
                            .setUsage(AudioAttributes.USAGE_ALARM)
                            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                            .build(),
                    )
                } else {
                    setSound(null, null)
                }

                val prefs = context.getSharedPreferences(PREFS_ALARM_SOUND, Context.MODE_PRIVATE)
                enableVibration(prefs.getBoolean(KEY_VIBRATION, true))
                vibrationPattern = longArrayOf(0, 600, 400)
            }
            nm.createNotificationChannel(channel)
        }

        Log.d(TAG, "Notification channels (re)created. sound=$soundUri")
    }

    /**
     * Show a high-priority notification for a fired alarm.
     *
     * fullScreenIntent → AlarmRingActivity (over lockscreen when allowed).
     * Tap intent → opens MainActivity with deep-link URI.
     */
    fun showAlarmNotification(
        context: Context,
        notifId: Int,
        channelId: String,
        title: String,
        body: String,
        routeUri: String,
        alarmId: String = "",
        phoneNumber: String? = null,
        snoozeDurationMin: Int? = null,
        isCallPlan: Boolean = false,
    ) {
        val tapIntent = context.packageManager
            .getLaunchIntentForPackage(context.packageName)
            ?.apply {
                action = Intent.ACTION_VIEW
                data = android.net.Uri.parse("kiko:/$routeUri")
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_CLEAR_TOP or
                    Intent.FLAG_ACTIVITY_SINGLE_TOP
            } ?: return

        val tapPi = PendingIntent.getActivity(
            context, notifId, tapIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val ringIntent = Intent(context, AlarmRingActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_NO_USER_ACTION)
            putExtra(EXTRA_ALARM_ID, alarmId.ifEmpty { notifId.toString() })
            putExtra(EXTRA_ROUTE_URI, routeUri)
            putExtra(EXTRA_TITLE, title)
            putExtra(EXTRA_BODY, body)
            putExtra(EXTRA_IS_CALL_PLAN, isCallPlan)
            if (phoneNumber != null) putExtra(EXTRA_PHONE_NUMBER, phoneNumber)
            if (snoozeDurationMin != null) putExtra(EXTRA_SNOOZE_DURATION_MIN, snoozeDurationMin)
        }
        val ringPi = PendingIntent.getActivity(
            context, notifId + 0x1000, ringIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        // Silence the notification itself — AlarmRingActivity owns looping audio.
        // Channel sound still helps if the Activity is blocked by OEM policy.
        val builder = NotificationCompat.Builder(context, channelId)
            .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
            .setContentTitle(title)
            .setContentText(body)
            .setContentIntent(tapPi)
            .setAutoCancel(true)
            .setPriority(NotificationCompat.PRIORITY_MAX)
            .setCategory(NotificationCompat.CATEGORY_ALARM)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setOngoing(true)
            .setSilent(true)

        val canFsi = Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE ||
            context.packageManager.checkPermission(
                android.Manifest.permission.USE_FULL_SCREEN_INTENT,
                context.packageName,
            ) == android.content.pm.PackageManager.PERMISSION_GRANTED

        if (canFsi) {
            builder.setFullScreenIntent(ringPi, true)
        }

        try {
            NotificationManagerCompat.from(context).notify(notifId, builder.build())
            Log.d(TAG, "Notification shown: id=$notifId title=$title")
        } catch (e: SecurityException) {
            Log.w(TAG, "POST_NOTIFICATIONS not granted; notification suppressed.")
        }
    }

    fun cancelAlarmNotification(context: Context, notifId: Int) {
        if (notifId == 0) return
        NotificationManagerCompat.from(context).cancel(notifId)
    }
}
