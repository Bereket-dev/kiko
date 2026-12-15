package com.bereket.kiko.alarms

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.os.Build
import android.util.Log
import androidx.core.content.getSystemService
import com.bereket.kiko.MainActivity

private const val TAG         = "AlarmsApiImpl"
private const val PREFS_NAME  = "kiko_alarms"
private const val KEY_IDS     = "alarm_ids"          // JSON array of alarmId strings
private const val REQUEST_BASE = 0x4B494B4F          // 'KIKO' in hex — offset for PendingIntent request codes

// ─────────────────────────────────────────────────────────────────────────────
// AlarmsApiImpl
// ─────────────────────────────────────────────────────────────────────────────
//
// Implements the Pigeon AlarmsApi contract using AlarmManager.
//
// • scheduleAlarm   → setAlarmClock() when exact alarms are allowed; otherwise
//                     degrades to inexact APIs that never throw SecurityException
// • cancelAlarm     → cancels the PendingIntent; removes from registry
// • cancelAllAlarms → iterates registered IDs and cancels each
//
// All alarmIds are persisted in SharedPreferences so they survive process
// death and can be iterated on boot to reschedule (see BootReceiver).
//
// Request code → lower 24 bits of alarmId.hashCode() to stay within int range.
// ─────────────────────────────────────────────────────────────────────────────

class AlarmsApiImpl(private val context: Context) {

    private val alarmManager: AlarmManager =
        context.getSystemService<AlarmManager>()!!

    private val prefs: SharedPreferences =
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    // ── Public API ────────────────────────────────────────────────────────────

    /**
     * Schedule (or replace) the alarm described by the given parameters.
     *
     * Prefers [AlarmManager.setAlarmClock] for exact, user-visible delivery.
     * On Android 12+ that API requires SCHEDULE_EXACT_ALARM / USE_EXACT_ALARM;
     * Android 14+ denies SCHEDULE_EXACT_ALARM by default for fresh installs.
     *
     * Fallback order when exact alarms are unavailable or throw:
     *  1. [AlarmManager.setAndAllowWhileIdle] (may still need exact on some OEMs)
     *  2. [AlarmManager.set] — always allowed; may be delayed in Doze
     */
    fun scheduleAlarm(
        alarmId: String,
        triggerAtMs: Long,
        routeUri: String,
        title: String,
        body: String,
        isCallPlan: Boolean = false,
        phoneNumber: String? = null,
        snoozeDurationMin: Int? = null,
    ) {
        val pi = buildPendingIntent(alarmId, routeUri, title, body, isCallPlan, phoneNumber, snoozeDurationMin)
        val scheduled = tryScheduleExact(alarmId, triggerAtMs, pi, routeUri)
            || tryScheduleWhileIdle(alarmId, triggerAtMs, pi)
            || tryScheduleInexact(alarmId, triggerAtMs, pi)

        if (!scheduled) {
            // Last resort should never fail; surface clearly if it somehow does.
            throw IllegalStateException(
                "Unable to schedule alarm id=$alarmId — all AlarmManager paths failed"
            )
        }

        registerAlarmId(alarmId)
        AlarmStore.put(context, AlarmRecord(
            alarmId          = alarmId,
            triggerAtMs      = triggerAtMs,
            routeUri         = routeUri,
            title            = title,
            body             = body,
            isCallPlan       = isCallPlan,
            phoneNumber      = phoneNumber,
            snoozeDurationMin = snoozeDurationMin,
        ))
    }

    /** Cancel the alarm with [alarmId], if it exists. */
    fun cancelAlarm(alarmId: String) {
        val pi = buildCancelIntent(alarmId)
        alarmManager.cancel(pi)
        pi.cancel()
        unregisterAlarmId(alarmId)
        AlarmStore.remove(context, alarmId)
        Log.d(TAG, "cancelAlarm: id=$alarmId")
    }

    /** Cancel all alarms registered by Kiko. */
    fun cancelAllAlarms() {
        val ids = getRegisteredIds()
        for (id in ids) {
            val pi = buildCancelIntent(id)
            alarmManager.cancel(pi)
            pi.cancel()
        }
        prefs.edit().remove(KEY_IDS).apply()
        AlarmStore.clear(context)
        Log.d(TAG, "cancelAllAlarms: cancelled ${ids.size} alarms")
    }

    /** Returns all currently registered alarmIds (for use by BootReceiver). */
    fun getRegisteredIds(): List<String> {
        val raw = prefs.getString(KEY_IDS, null) ?: return emptyList()
        return try {
            val arr = org.json.JSONArray(raw)
            List(arr.length()) { arr.getString(it) }
        } catch (e: Exception) {
            Log.w(TAG, "getRegisteredIds: parse error — $e")
            emptyList()
        }
    }

    // ── Schedule strategies ───────────────────────────────────────────────────

    private fun canScheduleExact(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            alarmManager.canScheduleExactAlarms()
        } else {
            true
        }
    }

    private fun tryScheduleExact(
        alarmId: String,
        triggerAtMs: Long,
        operation: PendingIntent,
        routeUri: String,
    ): Boolean {
        if (!canScheduleExact()) {
            Log.w(TAG, "scheduleAlarm: exact denied — id=$alarmId")
            return false
        }
        return try {
            // showIntent must open an Activity (status-bar clock affordance).
            // Reusing the broadcast PendingIntent can fail or misbehave on OEMs.
            val showPi = buildShowIntent(alarmId, routeUri)
            val clockInfo = AlarmManager.AlarmClockInfo(triggerAtMs, showPi)
            alarmManager.setAlarmClock(clockInfo, operation)
            Log.d(TAG, "scheduleAlarm (setAlarmClock): id=$alarmId at=$triggerAtMs")
            true
        } catch (e: SecurityException) {
            Log.w(TAG, "scheduleAlarm setAlarmClock SecurityException id=$alarmId: $e")
            false
        }
    }

    private fun tryScheduleWhileIdle(
        alarmId: String,
        triggerAtMs: Long,
        operation: PendingIntent,
    ): Boolean {
        return try {
            alarmManager.setAndAllowWhileIdle(
                AlarmManager.RTC_WAKEUP,
                triggerAtMs,
                operation,
            )
            Log.w(TAG, "scheduleAlarm (setAndAllowWhileIdle): id=$alarmId at=$triggerAtMs")
            true
        } catch (e: SecurityException) {
            // Documented as requiring SCHEDULE_EXACT_ALARM on some API 31+ builds.
            Log.w(TAG, "scheduleAlarm setAndAllowWhileIdle SecurityException id=$alarmId: $e")
            false
        }
    }

    private fun tryScheduleInexact(
        alarmId: String,
        triggerAtMs: Long,
        operation: PendingIntent,
    ): Boolean {
        return try {
            alarmManager.set(AlarmManager.RTC_WAKEUP, triggerAtMs, operation)
            Log.w(TAG, "scheduleAlarm (set/inexact): id=$alarmId at=$triggerAtMs")
            true
        } catch (e: SecurityException) {
            Log.e(TAG, "scheduleAlarm set SecurityException id=$alarmId: $e")
            false
        }
    }

    // ── Internal helpers ──────────────────────────────────────────────────────

    /**
     * Build the PendingIntent that AlarmReceiver will receive.
     * Extras carry all display data so AlarmReceiver never needs DB access.
     */
    private fun buildPendingIntent(
        alarmId: String,
        routeUri: String,
        title: String,
        body: String,
        isCallPlan: Boolean,
        phoneNumber: String? = null,
        snoozeDurationMin: Int? = null,
    ): PendingIntent {
        val intent = Intent(context, AlarmReceiver::class.java).apply {
            action = "com.bereket.kiko.ALARM"
            putExtra(EXTRA_ALARM_ID,    alarmId)
            putExtra(EXTRA_ROUTE_URI,   routeUri)
            putExtra(EXTRA_TITLE,       title)
            putExtra(EXTRA_BODY,        body)
            putExtra(EXTRA_IS_CALL_PLAN, isCallPlan)
            if (phoneNumber != null) putExtra(EXTRA_PHONE_NUMBER, phoneNumber)
            if (snoozeDurationMin != null) putExtra(EXTRA_SNOOZE_DURATION_MIN, snoozeDurationMin)
        }
        return PendingIntent.getBroadcast(
            context,
            requestCode(alarmId),
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    /** Activity PendingIntent shown when the user taps the system alarm clock icon. */
    private fun buildShowIntent(alarmId: String, routeUri: String): PendingIntent {
        val intent = Intent(context, MainActivity::class.java).apply {
            action = Intent.ACTION_VIEW
            data = android.net.Uri.parse("kiko:/$routeUri")
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_CLEAR_TOP or
                    Intent.FLAG_ACTIVITY_SINGLE_TOP
        }
        // Distinct request code from the broadcast PI so they don't collide.
        return PendingIntent.getActivity(
            context,
            requestCode("show:$alarmId"),
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    /**
     * Build a matching PendingIntent for cancellation.
     * The extras don't matter for matching — only action + request code do.
     */
    private fun buildCancelIntent(alarmId: String): PendingIntent {
        val intent = Intent(context, AlarmReceiver::class.java).apply {
            action = "com.bereket.kiko.ALARM"
        }
        return PendingIntent.getBroadcast(
            context,
            requestCode(alarmId),
            intent,
            PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE,
        ) ?: PendingIntent.getBroadcast(
            context,
            requestCode(alarmId),
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun requestCode(alarmId: String): Int =
        (REQUEST_BASE + (alarmId.hashCode() and 0xFF_FFFF)) and 0x7FFF_FFFF

    private fun registerAlarmId(alarmId: String) {
        val ids = getRegisteredIds().toMutableSet()
        ids.add(alarmId)
        prefs.edit()
            .putString(KEY_IDS, org.json.JSONArray(ids.toList()).toString())
            .apply()
    }

    private fun unregisterAlarmId(alarmId: String) {
        val ids = getRegisteredIds().toMutableSet()
        if (ids.remove(alarmId)) {
            prefs.edit()
                .putString(KEY_IDS, org.json.JSONArray(ids.toList()).toString())
                .apply()
        }
    }
}
