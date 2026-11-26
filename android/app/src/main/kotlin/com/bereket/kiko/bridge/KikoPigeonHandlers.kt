package com.bereket.kiko.bridge

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import android.telecom.TelecomManager
import android.Manifest
import android.content.pm.PackageManager
import android.util.Log
import androidx.core.app.ActivityCompat
import com.bereket.kiko.call.CallLogApiImpl
import com.bereket.kiko.pigeon.CallLogApi
import com.bereket.kiko.pigeon.CallLogEntry
import com.bereket.kiko.pigeon.LookupEntry
import com.bereket.kiko.pigeon.LookupIndexApi
import com.bereket.kiko.pigeon.OverlaySettings
import com.bereket.kiko.pigeon.PendingCallEvent
import com.bereket.kiko.pigeon.PendingEventsApi
import com.bereket.kiko.pigeon.PermissionStatus
import com.bereket.kiko.pigeon.PermissionsApi
import com.bereket.kiko.pigeon.SettingsSyncApi

// ─────────────────────────────────────────────────────────────────────────────
// KikoPigeonHandlers
// ─────────────────────────────────────────────────────────────────────────────
//
// Implements the Pigeon HostApi contracts:
//  • LookupIndexApiImpl     — delegates to EncryptedLookupStore
//  • PendingEventsApiImpl   — delegates to PendingEventQueue
//  • SettingsSyncApiImpl    — delegates to PendingEventQueue (overlay mirror)
//  • PermissionsApiImpl     — Android permission / role checks
//
// All four classes implement the generated Pigeon interfaces so they can be
// passed directly to the corresponding setUp() calls in KikoApplication.
// ─────────────────────────────────────────────────────────────────────────────

private const val TAG = "KikoPigeonHandlers"

// ── LookupIndex ──────────────────────────────────────────────────────────────

class LookupIndexApiImpl(
    private val store: EncryptedLookupStore,
) : LookupIndexApi {

    override fun upsertEntry(entry: LookupEntry) {
        store.upsertEntry(
            com.bereket.kiko.bridge.LookupEntry(
                e164       = entry.e164,
                name       = entry.name,
                statusCode = entry.statusCode,
                lastNote   = entry.lastNote,
                lastCallAt = entry.lastCallAt,
            )
        )
    }

    override fun removeEntry(e164: String) {
        store.removeEntry(e164)
    }

    override fun rebuildIndex(entries: List<LookupEntry?>) {
        val bridgeEntries = entries.filterNotNull().map { e ->
            com.bereket.kiko.bridge.LookupEntry(
                e164       = e.e164,
                name       = e.name,
                statusCode = e.statusCode,
                lastNote   = e.lastNote,
                lastCallAt = e.lastCallAt,
            )
        }
        store.rebuildIndex(bridgeEntries)
    }

    override fun lookupByE164(e164: String, callback: (Result<LookupEntry?>) -> Unit) {
        val stored = store.lookup(e164)
        if (stored == null) {
            callback(Result.success(null))
            return
        }
        callback(
            Result.success(
                LookupEntry(
                    e164       = stored.e164,
                    name       = stored.name,
                    statusCode = stored.statusCode,
                    lastNote   = stored.lastNote,
                    lastCallAt = stored.lastCallAt,
                )
            )
        )
    }
}

// ── PendingEvents ─────────────────────────────────────────────────────────────

class PendingEventsApiImpl(
    private val queue: PendingEventQueue,
) : PendingEventsApi {

    override fun drainPendingEvents(callback: (Result<List<PendingCallEvent?>>) -> Unit) {
        val events = queue.peek().map { e ->
            PendingCallEvent(
                e164        = e.e164,
                callType    = e.callType,
                startedAtMs = e.startedAtMs,
                durationSec = e.durationSec.toLong(),
                statusCode  = e.statusCode,
                isUnknown   = e.isUnknown,
            )
        }
        callback(Result.success(events))
    }

    override fun clearPendingEvents() {
        queue.clear()
    }
}

// ── SettingsSync ─────────────────────────────────────────────────────────────

class SettingsSyncApiImpl(
    private val queue: PendingEventQueue,
) : SettingsSyncApi {

    override fun syncOverlaySettings(settings: OverlaySettings) {
        queue.updateOverlaySettings(
            OverlaySettingsMirror(
                masterEnabled = settings.masterEnabled,
                showHistory   = settings.showHistory,
                askUnknown    = settings.askUnknown,
            )
        )
    }

    override fun getOverlaySettings(callback: (Result<OverlaySettings>) -> Unit) {
        val mirror = queue.getOverlaySettings()
        callback(
            Result.success(
                OverlaySettings(
                    masterEnabled = mirror.masterEnabled,
                    showHistory   = mirror.showHistory,
                    askUnknown    = mirror.askUnknown,
                )
            )
        )
    }
}

// ── PermissionsApi ────────────────────────────────────────────────────────────

class PermissionsApiImpl(
    private val context: Context,
    private val activity: Activity,
) : PermissionsApi {

    override fun checkPermissions(callback: (Result<PermissionStatus>) -> Unit) {
        val pm = context.packageName

        val hasCallScreening = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val telecom = context.getSystemService(Context.TELECOM_SERVICE) as TelecomManager
            telecom.defaultDialerPackage == pm
        } else false

        val hasOverlay = Settings.canDrawOverlays(context)

        val hasCallLog = ActivityCompat.checkSelfPermission(
            context, Manifest.permission.READ_CALL_LOG
        ) == PackageManager.PERMISSION_GRANTED

        val hasPhoneState = ActivityCompat.checkSelfPermission(
            context, Manifest.permission.READ_PHONE_STATE
        ) == PackageManager.PERMISSION_GRANTED

        val hasNotifications = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            ActivityCompat.checkSelfPermission(
                context, Manifest.permission.POST_NOTIFICATIONS
            ) == PackageManager.PERMISSION_GRANTED
        } else true

        val hasBatteryExempt = (context.getSystemService(Context.POWER_SERVICE) as PowerManager)
            .isIgnoringBatteryOptimizations(pm)

        callback(
            Result.success(
                PermissionStatus(
                    hasCallScreening            = hasCallScreening,
                    hasOverlay                  = hasOverlay,
                    hasCallLog                  = hasCallLog,
                    hasPhoneState               = hasPhoneState,
                    hasNotifications            = hasNotifications,
                    hasBatteryOptimizationExempt = hasBatteryExempt,
                )
            )
        )
    }

    override fun requestCallScreeningRole(callback: (Result<Boolean>) -> Unit) {
        // Role requests require the Activity and are async; return current state only.
        // The user is directed to the system dialog; the app re-checks on resume.
        val telecom = context.getSystemService(Context.TELECOM_SERVICE) as TelecomManager
        val alreadyDefault = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            telecom.defaultDialerPackage == context.packageName
        } else false
        if (!alreadyDefault && Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val intent = Intent(TelecomManager.ACTION_CHANGE_DEFAULT_DIALER)
                .putExtra(TelecomManager.EXTRA_CHANGE_DEFAULT_DIALER_PACKAGE_NAME, context.packageName)
            activity.startActivity(intent)
        }
        callback(Result.success(alreadyDefault))
    }

    override fun requestOverlayPermission(callback: (Result<Boolean>) -> Unit) {
        val intent = Intent(
            Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
            Uri.parse("package:${context.packageName}")
        ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        context.startActivity(intent)
        callback(Result.success(Settings.canDrawOverlays(context)))
    }

    override fun requestCallLogPermission(callback: (Result<Boolean>) -> Unit) {
        val already = ActivityCompat.checkSelfPermission(
            context, Manifest.permission.READ_CALL_LOG
        ) == PackageManager.PERMISSION_GRANTED
        if (!already) {
            ActivityCompat.requestPermissions(
                activity,
                arrayOf(Manifest.permission.READ_CALL_LOG),
                0x4B01,
            )
        }
        callback(Result.success(already))
    }

    override fun requestBatteryOptimizationExemption() {
        val intent = Intent(
            Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
            Uri.parse("package:${context.packageName}")
        ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        try {
            context.startActivity(intent)
        } catch (e: Exception) {
            Log.w(TAG, "Cannot open battery optimization settings: ${e.message}")
            context.startActivity(
                Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            )
        }
    }
}
