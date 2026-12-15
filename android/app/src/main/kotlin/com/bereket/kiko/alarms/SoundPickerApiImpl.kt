package com.bereket.kiko.alarms

import android.app.Activity
import android.content.Intent
import android.media.AudioAttributes
import android.media.Ringtone
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.util.Log
import androidx.activity.ComponentActivity
import androidx.activity.result.ActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import com.bereket.kiko.pigeon.SoundPickerApi

private const val TAG = "SoundPickerApiImpl"
const val SILENT_SOUND_SENTINEL = "__silent__"

// ─────────────────────────────────────────────────────────────────────────────
// SoundPickerApiImpl
// ─────────────────────────────────────────────────────────────────────────────
//
// Opens either the system RingtoneManager picker or an audio document picker
// and returns the chosen URI back to Dart via the Pigeon async callback.
//
// Must be constructed before onStart — ActivityResultLaunchers require that.
// ─────────────────────────────────────────────────────────────────────────────

class SoundPickerApiImpl(private val activity: ComponentActivity) : SoundPickerApi {

    private enum class PendingKind { Ringtone, Music }

    private var pendingCallback: ((Result<String?>) -> Unit)? = null
    private var pendingKind: PendingKind? = null

    /** Currently playing preview ringtone, if any. */
    private var previewRingtone: Ringtone? = null

    private val launcher = activity.registerForActivityResult(
        ActivityResultContracts.StartActivityForResult()
    ) { result: ActivityResult ->
        val cb = pendingCallback ?: return@registerForActivityResult
        val kind = pendingKind
        pendingCallback = null
        pendingKind = null

        if (result.resultCode != Activity.RESULT_OK) {
            Log.d(TAG, "Picker cancelled ($kind)")
            cb(Result.success(null))
            return@registerForActivityResult
        }

        when (kind) {
            PendingKind.Ringtone -> {
                val uri: Uri? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    result.data?.getParcelableExtra(
                        RingtoneManager.EXTRA_RINGTONE_PICKED_URI,
                        Uri::class.java,
                    )
                } else {
                    @Suppress("DEPRECATION")
                    result.data?.getParcelableExtra(RingtoneManager.EXTRA_RINGTONE_PICKED_URI)
                }
                // RESULT_OK + null URI = user chose Silent in RingtoneManager.
                val value = uri?.toString() ?: SILENT_SOUND_SENTINEL
                Log.d(TAG, "Ringtone picked: $value")
                cb(Result.success(value))
            }
            PendingKind.Music -> {
                val uri = result.data?.data
                if (uri == null) {
                    cb(Result.success(null))
                    return@registerForActivityResult
                }
                try {
                    val flags = result.data?.flags ?: 0
                    val takeFlags = flags and (
                        Intent.FLAG_GRANT_READ_URI_PERMISSION or
                            Intent.FLAG_GRANT_WRITE_URI_PERMISSION
                        )
                    if (takeFlags != 0) {
                        activity.contentResolver.takePersistableUriPermission(uri, takeFlags)
                    } else {
                        activity.contentResolver.takePersistableUriPermission(
                            uri,
                            Intent.FLAG_GRANT_READ_URI_PERMISSION,
                        )
                    }
                } catch (e: Exception) {
                    Log.w(TAG, "Could not take persistable URI permission: $e")
                }
                Log.d(TAG, "Music picked: $uri")
                cb(Result.success(uri.toString()))
            }
            null -> cb(Result.success(null))
        }
    }

    override fun pickSound(currentUri: String?, callback: (Result<String?>) -> Unit) {
        if (pendingCallback != null) {
            callback(Result.failure(IllegalStateException("Sound picker already open")))
            return
        }
        pendingCallback = callback
        pendingKind = PendingKind.Ringtone

        val pickerIntent = Intent(RingtoneManager.ACTION_RINGTONE_PICKER).apply {
            putExtra(
                RingtoneManager.EXTRA_RINGTONE_TYPE,
                RingtoneManager.TYPE_ALARM or
                    RingtoneManager.TYPE_RINGTONE or
                    RingtoneManager.TYPE_NOTIFICATION,
            )
            putExtra(RingtoneManager.EXTRA_RINGTONE_SHOW_DEFAULT, true)
            putExtra(RingtoneManager.EXTRA_RINGTONE_SHOW_SILENT, true)
            putExtra(
                RingtoneManager.EXTRA_RINGTONE_DEFAULT_URI,
                RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM),
            )
            if (!currentUri.isNullOrEmpty() && currentUri != SILENT_SOUND_SENTINEL) {
                putExtra(RingtoneManager.EXTRA_RINGTONE_EXISTING_URI, Uri.parse(currentUri))
            }
            putExtra(RingtoneManager.EXTRA_RINGTONE_TITLE, "Alarm sound")
        }

        try {
            launcher.launch(pickerIntent)
        } catch (e: Exception) {
            pendingCallback = null
            pendingKind = null
            Log.e(TAG, "Could not launch ringtone picker: $e")
            callback(Result.failure(e))
        }
    }

    override fun pickMusic(callback: (Result<String?>) -> Unit) {
        if (pendingCallback != null) {
            callback(Result.failure(IllegalStateException("Sound picker already open")))
            return
        }
        pendingCallback = callback
        pendingKind = PendingKind.Music

        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "audio/*"
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            addFlags(Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION)
        }

        try {
            launcher.launch(intent)
        } catch (e: Exception) {
            pendingCallback = null
            pendingKind = null
            Log.e(TAG, "Could not launch music picker: $e")
            callback(Result.failure(e))
        }
    }

    // ── Preview ───────────────────────────────────────────────────────────────

    override fun previewSound(uri: String?) {
        // Always stop any existing preview first.
        stopPreview()
        if (uri == null || uri == SILENT_SOUND_SENTINEL) return

        try {
            val resolvedUri = Uri.parse(uri)
            val ringtone = RingtoneManager.getRingtone(activity, resolvedUri)
                ?: run {
                    Log.w(TAG, "previewSound: getRingtone returned null for $uri")
                    return
                }

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                ringtone.audioAttributes = AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_ALARM)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build()
            }

            ringtone.play()
            previewRingtone = ringtone
            Log.d(TAG, "Preview started: $uri")
        } catch (e: Exception) {
            Log.w(TAG, "previewSound failed for $uri: $e")
        }
    }

    override fun stopPreview() {
        previewRingtone?.let { r ->
            try {
                if (r.isPlaying) r.stop()
            } catch (e: Exception) {
                Log.w(TAG, "stopPreview: $e")
            }
            previewRingtone = null
            Log.d(TAG, "Preview stopped")
        }
    }
}
