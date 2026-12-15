package com.bereket.kiko.alarms

import android.app.Activity
import android.app.AlarmManager
import android.app.KeyguardManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.graphics.Typeface
import android.media.MediaPlayer
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.util.Log
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.Space
import android.widget.TextView
import androidx.core.content.getSystemService

private const val TAG = "AlarmRingActivity"

const val EXTRA_PHONE_NUMBER = "phone_number"
const val EXTRA_SNOOZE_DURATION_MIN = "snooze_duration_min"

// ─────────────────────────────────────────────────────────────────────────────
// AlarmRingActivity
// ─────────────────────────────────────────────────────────────────────────────
//
// Full-screen Activity shown when an alarm fires. Built entirely in code.
//
// Lifecycle:
//  onCreate  → turn screen on, start looping sound + vibration, build UI
//  onDestroy → stop sound + vibration, cancel the shade notification
//
// Actions:
//  Dismiss → stop, finish
//  Snooze  → stop, re-arm AlarmManager N minutes out, finish
//  Call    → dial phoneNumber (tel:), then finish
// ─────────────────────────────────────────────────────────────────────────────

class AlarmRingActivity : Activity() {

    private var player: MediaPlayer? = null

    private var alarmId: String = ""
    private var routeUri: String = ""
    private var title: String = "Reminder"
    private var body: String = ""
    private var isCallPlan: Boolean = false
    private var phoneNumber: String? = null
    private var snoozeDurationMin: Int = 5
    private var notifId: Int = 0

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        turnScreenOn()

        alarmId = intent.getStringExtra(EXTRA_ALARM_ID) ?: ""
        routeUri = intent.getStringExtra(EXTRA_ROUTE_URI) ?: ""
        title = intent.getStringExtra(EXTRA_TITLE) ?: "Reminder"
        body = intent.getStringExtra(EXTRA_BODY) ?: ""
        isCallPlan = intent.getBooleanExtra(EXTRA_IS_CALL_PLAN, false)
        phoneNumber = intent.getStringExtra(EXTRA_PHONE_NUMBER)
        snoozeDurationMin = intent.getIntExtra(
            EXTRA_SNOOZE_DURATION_MIN,
            resolveDefaultSnoozeDuration(),
        ).takeIf { it > 0 } ?: resolveDefaultSnoozeDuration()
        notifId = if (alarmId.isNotEmpty()) alarmId.hashCode() and 0xFF_FFFF else 0

        Log.i(TAG, "AlarmRingActivity: id=$alarmId phone=$phoneNumber snooze=${snoozeDurationMin}m")

        startRinging()
        setContentView(buildUi())
    }

    override fun onDestroy() {
        stopRinging()
        NotificationHelper.cancelAlarmNotification(this, notifId)
        super.onDestroy()
    }

    private fun turnScreenOn() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
            getSystemService<KeyguardManager>()?.requestDismissKeyguard(this, null)
        } else {
            @Suppress("DEPRECATION")
            window.addFlags(
                WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                    WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON or
                    WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON or
                    WindowManager.LayoutParams.FLAG_DISMISS_KEYGUARD,
            )
        }
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
    }

    private fun startRinging() {
        player = AlarmSoundHelper.startPlayer(this)
        AlarmSoundHelper.startVibration(this)
    }

    private fun stopRinging() {
        AlarmSoundHelper.releasePlayer(player)
        player = null
        AlarmSoundHelper.stopVibration(this)
    }

    private fun resolveDefaultSnoozeDuration(): Int {
        val prefs = getSharedPreferences(PREFS_ALARM_SOUND, Context.MODE_PRIVATE)
        return prefs.getInt("alarm_snooze_duration_min", 5)
    }

    private fun onDismiss() {
        Log.d(TAG, "Dismiss: $alarmId")
        stopRinging()
        finish()
    }

    private fun onSnooze() {
        Log.d(TAG, "Snooze: $alarmId for ${snoozeDurationMin}m")
        stopRinging()
        rescheduleSnoozed()
        finish()
    }

    private fun onCall() {
        val number = phoneNumber ?: return
        Log.d(TAG, "Call: $number")
        stopRinging()
        try {
            startActivity(
                Intent(Intent.ACTION_DIAL, Uri.parse("tel:$number")).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                },
            )
        } catch (e: Exception) {
            Log.w(TAG, "Dial intent failed: $e")
        }
        finish()
    }

    private fun rescheduleSnoozed() {
        if (alarmId.isEmpty()) return
        val triggerAtMs = System.currentTimeMillis() + snoozeDurationMin * 60_000L

        val intent = Intent(this, AlarmReceiver::class.java).apply {
            action = "com.bereket.kiko.ALARM"
            putExtra(EXTRA_ALARM_ID, alarmId)
            putExtra(EXTRA_ROUTE_URI, routeUri)
            putExtra(EXTRA_TITLE, title)
            putExtra(EXTRA_BODY, body.ifEmpty { "Snoozed reminder" })
            putExtra(EXTRA_IS_CALL_PLAN, isCallPlan)
            if (phoneNumber != null) putExtra(EXTRA_PHONE_NUMBER, phoneNumber)
            putExtra(EXTRA_SNOOZE_DURATION_MIN, snoozeDurationMin)
        }
        val requestCode = (0x4B494B4F + (alarmId.hashCode() and 0xFF_FFFF)) and 0x7FFF_FFFF
        val pi = PendingIntent.getBroadcast(
            this,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val am = getSystemService<AlarmManager>() ?: return
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && !am.canScheduleExactAlarms()) {
                am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAtMs, pi)
            } else {
                val showPi = PendingIntent.getActivity(
                    this,
                    requestCode + 1,
                    Intent(this, AlarmRingActivity::class.java).apply {
                        putExtra(EXTRA_ALARM_ID, alarmId)
                        putExtra(EXTRA_TITLE, title)
                        putExtra(EXTRA_BODY, body)
                    },
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                )
                am.setAlarmClock(AlarmManager.AlarmClockInfo(triggerAtMs, showPi), pi)
            }
            Log.d(TAG, "Snoozed alarm re-armed at +${snoozeDurationMin}m")
        } catch (e: Exception) {
            Log.w(TAG, "Snooze reschedule failed: $e")
        }
    }

    private fun buildUi(): View {
        val root = FrameLayout(this).apply {
            setBackgroundColor(Color.parseColor("#0D1117"))
        }

        val card = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            setPadding(dp(32), dp(56), dp(32), dp(40))
        }

        card.addView(
            TextView(this).apply {
                text = "🔔"
                textSize = 56f
                gravity = Gravity.CENTER
            },
            linearParams(matchParent = false, wrapContent = true).also {
                it.gravity = Gravity.CENTER_HORIZONTAL
                it.bottomMargin = dp(24)
            },
        )

        card.addView(
            TextView(this).apply {
                text = this@AlarmRingActivity.title
                textSize = 26f
                setTypeface(typeface, Typeface.BOLD)
                setTextColor(Color.WHITE)
                gravity = Gravity.CENTER
            },
            linearParams(matchParent = true, wrapContent = true).also {
                it.bottomMargin = dp(12)
            },
        )

        if (body.isNotEmpty()) {
            card.addView(
                TextView(this).apply {
                    text = body
                    textSize = 16f
                    setTextColor(Color.parseColor("#BBBBBB"))
                    gravity = Gravity.CENTER
                },
                linearParams(matchParent = true, wrapContent = true).also {
                    it.bottomMargin = dp(48)
                },
            )
        } else {
            card.addView(Space(this), LinearLayout.LayoutParams(0, dp(48)))
        }

        val buttonRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
        }

        buttonRow.addView(
            actionButton(
                label = "Snooze\n${snoozeDurationMin}m",
                bg = Color.parseColor("#1E2634"),
                fg = Color.parseColor("#7CA4F4"),
                onClick = { onSnooze() },
            ),
            LinearLayout.LayoutParams(dp(110), dp(88)).also { it.marginEnd = dp(12) },
        )

        buttonRow.addView(
            actionButton(
                label = "Dismiss",
                bg = Color.parseColor("#3B1414"),
                fg = Color.parseColor("#F47C7C"),
                onClick = { onDismiss() },
            ),
            LinearLayout.LayoutParams(dp(110), dp(88)).also {
                if (phoneNumber != null) it.marginEnd = dp(12)
            },
        )

        if (phoneNumber != null) {
            buttonRow.addView(
                actionButton(
                    label = "Call",
                    bg = Color.parseColor("#14301E"),
                    fg = Color.parseColor("#5BD888"),
                    onClick = { onCall() },
                ),
                LinearLayout.LayoutParams(dp(110), dp(88)),
            )
        }

        card.addView(buttonRow)
        root.addView(
            card,
            FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.WRAP_CONTENT,
                Gravity.CENTER,
            ),
        )
        return root
    }

    private fun actionButton(
        label: String,
        bg: Int,
        fg: Int,
        onClick: () -> Unit,
    ) = TextView(this).apply {
        text = label
        textSize = 14f
        setTypeface(typeface, Typeface.BOLD)
        setTextColor(fg)
        setBackgroundColor(bg)
        gravity = Gravity.CENTER
        isClickable = true
        isFocusable = true
        setOnClickListener { onClick() }
    }

    private fun dp(value: Int): Int =
        (value * resources.displayMetrics.density + 0.5f).toInt()

    private fun linearParams(matchParent: Boolean, wrapContent: Boolean) =
        LinearLayout.LayoutParams(
            if (matchParent) LinearLayout.LayoutParams.MATCH_PARENT
            else LinearLayout.LayoutParams.WRAP_CONTENT,
            if (wrapContent) LinearLayout.LayoutParams.WRAP_CONTENT
            else LinearLayout.LayoutParams.MATCH_PARENT,
        )
}
