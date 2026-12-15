package com.bereket.kiko.alarms

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log

private const val TAG = "AlarmReceiver"

const val EXTRA_ALARM_ID = "alarm_id"
const val EXTRA_ROUTE_URI = "route_uri"
const val EXTRA_TITLE = "alarm_title"
const val EXTRA_BODY = "alarm_body"
const val EXTRA_IS_CALL_PLAN = "is_call_plan"
// EXTRA_PHONE_NUMBER / EXTRA_SNOOZE_DURATION_MIN live in AlarmRingActivity.kt

// ─────────────────────────────────────────────────────────────────────────────
// AlarmReceiver
// ─────────────────────────────────────────────────────────────────────────────
//
// Receives the broadcast from AlarmManager when a scheduled alarm fires.
// Starts AlarmRingActivity (full-screen, over lockscreen) AND posts a shade
// notification so the user can still interact if the Activity is blocked.
// ─────────────────────────────────────────────────────────────────────────────

class AlarmReceiver : BroadcastReceiver() {

    override fun onReceive(context: Context, intent: Intent) {
        val alarmId = intent.getStringExtra(EXTRA_ALARM_ID) ?: return
        val routeUri = intent.getStringExtra(EXTRA_ROUTE_URI) ?: ""
        val title = intent.getStringExtra(EXTRA_TITLE) ?: "Kiko Reminder"
        val body = intent.getStringExtra(EXTRA_BODY) ?: ""
        val isCallPlan = intent.getBooleanExtra(EXTRA_IS_CALL_PLAN, false)
        val phoneNumber = intent.getStringExtra(EXTRA_PHONE_NUMBER)
        val snoozeDurationMin = intent.getIntExtra(EXTRA_SNOOZE_DURATION_MIN, -1)
            .takeIf { it > 0 }

        Log.i(TAG, "Alarm fired: id=$alarmId route=$routeUri phone=$phoneNumber")

        val ringIntent = Intent(context, AlarmRingActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_NO_USER_ACTION)
            putExtra(EXTRA_ALARM_ID, alarmId)
            putExtra(EXTRA_ROUTE_URI, routeUri)
            putExtra(EXTRA_TITLE, title)
            putExtra(EXTRA_BODY, body)
            putExtra(EXTRA_IS_CALL_PLAN, isCallPlan)
            if (phoneNumber != null) putExtra(EXTRA_PHONE_NUMBER, phoneNumber)
            if (snoozeDurationMin != null) putExtra(EXTRA_SNOOZE_DURATION_MIN, snoozeDurationMin)
        }
        context.startActivity(ringIntent)

        val channelId = if (isCallPlan) CHANNEL_CALL_PLAN else CHANNEL_REMINDERS
        val notifId = alarmId.hashCode() and 0xFF_FFFF

        NotificationHelper.showAlarmNotification(
            context = context,
            notifId = notifId,
            channelId = channelId,
            title = title,
            body = body,
            routeUri = routeUri,
            alarmId = alarmId,
            phoneNumber = phoneNumber,
            snoozeDurationMin = snoozeDurationMin,
            isCallPlan = isCallPlan,
        )
    }
}
