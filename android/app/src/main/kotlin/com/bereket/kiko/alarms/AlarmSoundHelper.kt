package com.bereket.kiko.alarms

import android.content.Context
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.util.Log
import androidx.core.content.getSystemService

private const val TAG          = "AlarmSoundHelper"
const val PREFS_ALARM_SOUND    = "kiko_alarm_prefs"
const val KEY_SOUND_URI        = "alarm_sound_uri"
const val KEY_SOUND_MODE       = "alarm_sound_mode"   // "default"|"custom"|"silent"
const val KEY_VIBRATION        = "alarm_vibration"

// 0 ms pre-delay, 600 ms on, 400 ms off — repeat from index 0
private val VIBRATION_PATTERN = longArrayOf(0, 600, 400)

object AlarmSoundHelper {

    // ── URI resolution ────────────────────────────────────────────────────────

    /**
     * Returns the URI to play based on the user's saved preference, or null
     * when mode is "silent". Falls back to the system default alarm URI if
     * the custom URI is missing or mode is unrecognised.
     */
    fun resolveUri(context: Context): Uri? {
        val prefs = context.getSharedPreferences(PREFS_ALARM_SOUND, Context.MODE_PRIVATE)
        return when (prefs.getString(KEY_SOUND_MODE, "default")) {
            "silent" -> null
            "custom" -> {
                val raw = prefs.getString(KEY_SOUND_URI, null)
                if (raw.isNullOrEmpty()) defaultAlarmUri() else Uri.parse(raw)
            }
            else -> defaultAlarmUri()
        }
    }

    private fun defaultAlarmUri(): Uri =
        RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
            ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)

    // ── MediaPlayer ───────────────────────────────────────────────────────────

    /**
     * Start a looping [MediaPlayer] for the resolved URI.
     * Returns null in silent mode or on unrecoverable error.
     * The caller owns the returned player and must call [releasePlayer] later.
     */
    fun startPlayer(context: Context): MediaPlayer? {
        val uri = resolveUri(context) ?: return null  // silent
        return buildPlayer(context, uri)
            ?: if (uri != defaultAlarmUri()) buildPlayer(context, defaultAlarmUri()) else null
    }

    private fun buildPlayer(context: Context, uri: Uri): MediaPlayer? = try {
        MediaPlayer().apply {
            setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_ALARM)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build()
            )
            setDataSource(context, uri)
            isLooping = true
            prepare()
            start()
            Log.d(TAG, "MediaPlayer started: $uri")
        }
    } catch (e: Exception) {
        Log.w(TAG, "MediaPlayer failed ($uri): $e")
        null
    }

    /** Safely stop and release a MediaPlayer. Null-safe. */
    fun releasePlayer(player: MediaPlayer?) {
        player ?: return
        try {
            if (player.isPlaying) player.stop()
            player.release()
        } catch (e: Exception) {
            Log.w(TAG, "releasePlayer: $e")
        }
    }

    // ── Vibration ─────────────────────────────────────────────────────────────

    fun startVibration(context: Context) {
        val prefs = context.getSharedPreferences(PREFS_ALARM_SOUND, Context.MODE_PRIVATE)
        if (!prefs.getBoolean(KEY_VIBRATION, true)) return
        getVibrator(context)?.let { v ->
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                v.vibrate(VibrationEffect.createWaveform(VIBRATION_PATTERN, 0))
            } else {
                @Suppress("DEPRECATION")
                v.vibrate(VIBRATION_PATTERN, 0)
            }
            Log.d(TAG, "Vibration started")
        }
    }

    fun stopVibration(context: Context) {
        getVibrator(context)?.cancel()
        Log.d(TAG, "Vibration stopped")
    }

    private fun getVibrator(context: Context): Vibrator? =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            context.getSystemService<VibratorManager>()?.defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            context.getSystemService<Vibrator>()
        }

    // ── Persistence helpers (used by SoundPickerApiImpl) ──────────────────────

    fun saveSoundUri(context: Context, uri: String?) {
        context.getSharedPreferences(PREFS_ALARM_SOUND, Context.MODE_PRIVATE).edit()
            .putString(KEY_SOUND_URI, uri).apply()
    }

    fun saveSoundMode(context: Context, mode: String) {
        context.getSharedPreferences(PREFS_ALARM_SOUND, Context.MODE_PRIVATE).edit()
            .putString(KEY_SOUND_MODE, mode).apply()
    }

    fun saveVibrationEnabled(context: Context, enabled: Boolean) {
        context.getSharedPreferences(PREFS_ALARM_SOUND, Context.MODE_PRIVATE).edit()
            .putBoolean(KEY_VIBRATION, enabled).apply()
    }
}
