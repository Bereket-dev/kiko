package com.bereket.kiko.alarms

import android.app.Activity
import android.app.AlarmManager
import android.app.KeyguardManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.media.MediaPlayer
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.util.Log
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import androidx.core.content.getSystemService
import com.bereket.kiko.MainActivity

private const val TAG = "AlarmRingActivity"

const val EXTRA_PHONE_NUMBER = "phone_number"
const val EXTRA_SNOOZE_DURATION_MIN = "snooze_duration_min"

// Brand palette (matches Flutter AppPinboardColors — cobalt / charcoal).
private const val COLOR_BG_TOP = 0xFF0B1220.toInt()
private const val COLOR_BG_BOTTOM = 0xFF111827.toInt()
private const val COLOR_SURFACE = 0xFF1E293B.toInt()
private const val COLOR_SURFACE_ALT = 0xFF334155.toInt()
private const val COLOR_TEXT = 0xFFF8FAFC.toInt()
private const val COLOR_MUTED = 0xFF94A3B8.toInt()
private const val COLOR_COBALT = 0xFF2563EB.toInt()
private const val COLOR_TEAL = 0xFF0D9488.toInt()
private const val COLOR_LATER = 0xFF475569.toInt()

// ─────────────────────────────────────────────────────────────────────────────
// AlarmRingActivity
// ─────────────────────────────────────────────────────────────────────────────
//
// Full-screen Activity shown when an alarm fires. Built entirely in code.
//
// Actions:
//  Call   → dial phoneNumber (complete action), then finish
//  Open   → deep-link into the lead / call-plan route, then finish
//  Later  → dismiss without calling (postpone / handle another day)
//  Snooze → re-arm AlarmManager N minutes out, then finish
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
        phoneNumber = intent.getStringExtra(EXTRA_PHONE_NUMBER)?.takeIf { it.isNotBlank() }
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

    /** Postpone / dismiss — does not dial. */
    private fun onLater() {
        Log.d(TAG, "Later: $alarmId")
        stopRinging()
        finish()
    }

    private fun onSnooze() {
        Log.d(TAG, "Snooze: $alarmId for ${snoozeDurationMin}m")
        stopRinging()
        rescheduleSnoozed()
        finish()
    }

    /** Complete action — open the device dialer for this lead. */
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

    /** Open lead detail or call-plan session in the Flutter app. */
    private fun onOpenDetails() {
        if (routeUri.isEmpty()) return
        Log.d(TAG, "Open: $routeUri")
        stopRinging()
        try {
            val deepLink = Uri.parse("kiko:/$routeUri")
            startActivity(
                Intent(Intent.ACTION_VIEW, deepLink).apply {
                    setClass(this@AlarmRingActivity, MainActivity::class.java)
                    addFlags(
                        Intent.FLAG_ACTIVITY_NEW_TASK or
                            Intent.FLAG_ACTIVITY_CLEAR_TOP or
                            Intent.FLAG_ACTIVITY_SINGLE_TOP,
                    )
                },
            )
        } catch (e: Exception) {
            Log.w(TAG, "Open details failed: $e")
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
                        putExtra(EXTRA_ROUTE_URI, routeUri)
                        putExtra(EXTRA_TITLE, title)
                        putExtra(EXTRA_BODY, body)
                        putExtra(EXTRA_IS_CALL_PLAN, isCallPlan)
                        if (phoneNumber != null) putExtra(EXTRA_PHONE_NUMBER, phoneNumber)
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
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            background = GradientDrawable(
                GradientDrawable.Orientation.TL_BR,
                intArrayOf(COLOR_BG_TOP, COLOR_BG_BOTTOM),
            )
            setPadding(dp(24), dp(48), dp(24), dp(32))
        }

        // Eyebrow
        root.addView(
            TextView(this).apply {
                text = if (isCallPlan) "CALL PLAN" else "REMINDER"
                setTextColor(COLOR_COBALT)
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f)
                setTypeface(typeface, Typeface.BOLD)
                letterSpacing = 0.12f
                gravity = Gravity.CENTER
            },
            linear(matchWidth = true).also { it.bottomMargin = dp(28) },
        )

        val scroll = ScrollView(this).apply {
            isFillViewport = true
        }
        val content = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
        }

        // Avatar / glyph
        content.addView(
            TextView(this).apply {
                text = avatarGlyph()
                setTextColor(COLOR_TEXT)
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 28f)
                setTypeface(typeface, Typeface.BOLD)
                gravity = Gravity.CENTER
                background = oval(COLOR_SURFACE)
                setPadding(dp(8), dp(8), dp(8), dp(8))
            },
            LinearLayout.LayoutParams(dp(88), dp(88)).also {
                it.gravity = Gravity.CENTER_HORIZONTAL
                it.bottomMargin = dp(28)
            },
        )

        content.addView(
            TextView(this).apply {
                text = this@AlarmRingActivity.title
                setTextColor(COLOR_TEXT)
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 28f)
                setTypeface(typeface, Typeface.BOLD)
                gravity = Gravity.CENTER
                setLineSpacing(0f, 1.1f)
            },
            linear(matchWidth = true).also { it.bottomMargin = dp(12) },
        )

        if (body.isNotEmpty()) {
            content.addView(
                TextView(this).apply {
                    text = body
                    setTextColor(COLOR_MUTED)
                    setTextSize(TypedValue.COMPLEX_UNIT_SP, 16f)
                    gravity = Gravity.CENTER
                    setLineSpacing(dp(2).toFloat(), 1f)
                },
                linear(matchWidth = true).also { it.bottomMargin = dp(20) },
            )
        }

        if (phoneNumber != null) {
            content.addView(
                TextView(this).apply {
                    text = phoneNumber
                    setTextColor(COLOR_TEXT)
                    setTextSize(TypedValue.COMPLEX_UNIT_SP, 15f)
                    gravity = Gravity.CENTER
                    background = rounded(COLOR_SURFACE, 999f)
                    setPadding(dp(18), dp(10), dp(18), dp(10))
                },
                linear(matchWidth = false).also {
                    it.gravity = Gravity.CENTER_HORIZONTAL
                    it.bottomMargin = dp(8)
                },
            )
            content.addView(
                TextView(this).apply {
                    text = "Complete by calling this number"
                    setTextColor(COLOR_MUTED)
                    setTextSize(TypedValue.COMPLEX_UNIT_SP, 13f)
                    gravity = Gravity.CENTER
                },
                linear(matchWidth = true).also { it.bottomMargin = dp(24) },
            )
        } else {
            content.addView(
                TextView(this).apply {
                    text = if (isCallPlan) {
                        "Open the plan to work through your leads"
                    } else {
                        "Open the lead for details"
                    }
                    setTextColor(COLOR_MUTED)
                    setTextSize(TypedValue.COMPLEX_UNIT_SP, 13f)
                    gravity = Gravity.CENTER
                },
                linear(matchWidth = true).also { it.bottomMargin = dp(24) },
            )
        }

        scroll.addView(
            content,
            LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT,
            ),
        )
        root.addView(
            scroll,
            LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                0,
                1f,
            ),
        )

        // Actions
        val actions = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
        }

        if (phoneNumber != null) {
            actions.addView(
                pillButton(
                    label = "Call to complete",
                    bg = COLOR_TEAL,
                    fg = COLOR_TEXT,
                    onClick = { onCall() },
                ),
                linear(matchWidth = true).also { it.bottomMargin = dp(12) },
            )
        }

        if (routeUri.isNotEmpty()) {
            actions.addView(
                pillButton(
                    label = if (isCallPlan) "Open plan" else "Open lead",
                    bg = COLOR_COBALT,
                    fg = COLOR_TEXT,
                    onClick = { onOpenDetails() },
                ),
                linear(matchWidth = true).also { it.bottomMargin = dp(12) },
            )
        }

        val secondary = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
            weightSum = 2f
        }
        secondary.addView(
            pillButton(
                label = "Later",
                bg = COLOR_LATER,
                fg = COLOR_TEXT,
                onClick = { onLater() },
            ),
            LinearLayout.LayoutParams(0, dp(52), 1f).also { it.marginEnd = dp(8) },
        )
        secondary.addView(
            pillButton(
                label = "Snooze ${snoozeDurationMin}m",
                bg = COLOR_SURFACE_ALT,
                fg = COLOR_TEXT,
                onClick = { onSnooze() },
            ),
            LinearLayout.LayoutParams(0, dp(52), 1f).also { it.marginStart = dp(8) },
        )
        actions.addView(secondary, linear(matchWidth = true))

        actions.addView(
            TextView(this).apply {
                text = "Later dismisses without calling — use it to postpone."
                setTextColor(COLOR_MUTED)
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f)
                gravity = Gravity.CENTER
            },
            linear(matchWidth = true).also { it.topMargin = dp(14) },
        )

        root.addView(actions, linear(matchWidth = true))
        return root
    }

    private fun avatarGlyph(): String {
        val source = title
            .removePrefix("Reminder:")
            .removePrefix("Reminder：")
            .trim()
        val parts = source.split(Regex("\\s+")).filter { it.isNotEmpty() }
        return when {
            parts.isEmpty() -> if (isCallPlan) "CP" else "•"
            parts.size == 1 -> parts[0].take(2).uppercase()
            else -> "${parts[0].first()}${parts[1].first()}".uppercase()
        }
    }

    private fun pillButton(
        label: String,
        bg: Int,
        fg: Int,
        onClick: () -> Unit,
    ) = TextView(this).apply {
        text = label
        setTextSize(TypedValue.COMPLEX_UNIT_SP, 16f)
        setTypeface(typeface, Typeface.BOLD)
        setTextColor(fg)
        background = rounded(bg, 999f)
        gravity = Gravity.CENTER
        isClickable = true
        isFocusable = true
        minHeight = dp(56)
        setPadding(dp(16), dp(14), dp(16), dp(14))
        setOnClickListener { onClick() }
    }

    private fun rounded(color: Int, radiusDp: Float) = GradientDrawable().apply {
        setColor(color)
        cornerRadius = if (radiusDp >= 999f) 9999f
            else dp(radiusDp.toInt().coerceAtLeast(1)).toFloat()
    }

    private fun oval(color: Int) = GradientDrawable().apply {
        shape = GradientDrawable.OVAL
        setColor(color)
    }

    private fun dp(value: Int): Int =
        (value * resources.displayMetrics.density + 0.5f).toInt()

    private fun linear(matchWidth: Boolean) =
        LinearLayout.LayoutParams(
            if (matchWidth) LinearLayout.LayoutParams.MATCH_PARENT
            else LinearLayout.LayoutParams.WRAP_CONTENT,
            LinearLayout.LayoutParams.WRAP_CONTENT,
        )
}
