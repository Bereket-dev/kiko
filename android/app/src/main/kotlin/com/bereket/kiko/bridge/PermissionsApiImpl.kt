package com.bereket.kiko.bridge

import android.Manifest
import android.app.AlarmManager
import android.app.role.RoleManager
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import android.util.Log
import androidx.activity.ComponentActivity
import androidx.activity.result.contract.ActivityResultContracts
import androidx.core.content.ContextCompat
import androidx.core.content.getSystemService
import com.bereket.kiko.pigeon.PermissionStatus
import com.bereket.kiko.pigeon.PermissionsApi

// ─────────────────────────────────────────────────────────────────────────────
// PermissionsApiImpl
// ─────────────────────────────────────────────────────────────────────────────
//
// Single source of truth for Android permission / role state.
//
// Every check reads live system state. Every request launches the real Android
// flow (RoleManager, Settings, or runtime permission dialog) and only returns
// true after Android confirms the grant when the user returns.
// ─────────────────────────────────────────────────────────────────────────────

private const val TAG = "PermissionsApiImpl"

class PermissionsApiImpl(
    private val activity: ComponentActivity,
) : PermissionsApi {

    private enum class PendingKind {
        CALL_SCREENING,
        OVERLAY,
        BATTERY,
        EXACT_ALARMS,
    }

    private var pendingKind: PendingKind? = null
    private var pendingCallback: ((Result<Boolean>) -> Unit)? = null

    // Use ActivityResultRegistry directly (no LifecycleOwner).
    // registerForActivityResult() throws if the Activity is already STARTED,
    // and configureFlutterEngine can run after STARTED on FlutterFragmentActivity
    // — that abort was preventing later Pigeon channels (CallLogApi) from setUp.
    private val settingsLauncher = activity.activityResultRegistry.register(
        "kiko_permissions_settings",
        ActivityResultContracts.StartActivityForResult(),
    ) {
        finishPendingWith { resolvePendingGrant() }
    }

    private val permissionLauncher = activity.activityResultRegistry.register(
        "kiko_permissions_runtime",
        ActivityResultContracts.RequestMultiplePermissions(),
    ) { grants ->
        finishPendingWith {
            grants.isNotEmpty() && grants.keys.all { isPermissionGranted(it) }
        }
    }

    // ── Checks ───────────────────────────────────────────────────────────────

    override fun checkPermissions(callback: (Result<PermissionStatus>) -> Unit) {
        callback(Result.success(currentStatus()))
    }

    private fun currentStatus(): PermissionStatus {
        return PermissionStatus(
            hasCallScreening = isCallScreeningHeld(),
            hasOverlay = Settings.canDrawOverlays(activity),
            hasCallLog = isPermissionGranted(Manifest.permission.READ_CALL_LOG),
            hasPhoneState = isPermissionGranted(Manifest.permission.READ_PHONE_STATE),
            hasNotifications = hasNotificationsPermission(),
            hasBatteryOptimizationExempt = isBatteryExempt(),
            hasAudioAccess = hasAudioPermission(),
            hasExactAlarms = canScheduleExactAlarms(),
        )
    }

    private fun canScheduleExactAlarms(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return true
        val am = activity.getSystemService<AlarmManager>() ?: return false
        return am.canScheduleExactAlarms()
    }

    private fun hasAudioPermission(): Boolean {
        val permission = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            Manifest.permission.READ_MEDIA_AUDIO
        } else {
            Manifest.permission.READ_EXTERNAL_STORAGE
        }
        return isPermissionGranted(permission)
    }

    private fun isCallScreeningHeld(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return false
        val roleManager = activity.getSystemService(RoleManager::class.java) ?: return false
        return roleManager.isRoleHeld(RoleManager.ROLE_CALL_SCREENING)
    }

    private fun isBatteryExempt(): Boolean {
        val pm = activity.getSystemService(PowerManager::class.java) ?: return false
        return pm.isIgnoringBatteryOptimizations(activity.packageName)
    }

    private fun hasNotificationsPermission(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return true
        return isPermissionGranted(Manifest.permission.POST_NOTIFICATIONS)
    }

    private fun isPermissionGranted(permission: String): Boolean {
        return ContextCompat.checkSelfPermission(activity, permission) ==
            PackageManager.PERMISSION_GRANTED
    }

    private fun resolvePendingGrant(): Boolean {
        return when (pendingKind) {
            PendingKind.CALL_SCREENING -> isCallScreeningHeld()
            PendingKind.OVERLAY -> Settings.canDrawOverlays(activity)
            PendingKind.BATTERY -> isBatteryExempt()
            PendingKind.EXACT_ALARMS -> canScheduleExactAlarms()
            null -> false
        }
    }

    private fun finishPendingWith(resolve: () -> Boolean) {
        val callback = pendingCallback
        pendingCallback = null
        val granted = resolve()
        pendingKind = null
        callback?.invoke(Result.success(granted))
    }

    // ── Requests ─────────────────────────────────────────────────────────────

    override fun requestCallScreeningRole(callback: (Result<Boolean>) -> Unit) {
        if (isCallScreeningHeld()) {
            callback(Result.success(true))
            return
        }
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
            callback(Result.success(false))
            return
        }
        val roleManager = activity.getSystemService(RoleManager::class.java)
        if (roleManager == null || !roleManager.isRoleAvailable(RoleManager.ROLE_CALL_SCREENING)) {
            Log.w(TAG, "ROLE_CALL_SCREENING unavailable on this device")
            callback(Result.success(false))
            return
        }
        launchSettings(
            PendingKind.CALL_SCREENING,
            roleManager.createRequestRoleIntent(RoleManager.ROLE_CALL_SCREENING),
            callback,
        )
    }

    override fun requestOverlayPermission(callback: (Result<Boolean>) -> Unit) {
        if (Settings.canDrawOverlays(activity)) {
            callback(Result.success(true))
            return
        }
        val intent = Intent(
            Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
            Uri.parse("package:${activity.packageName}"),
        )
        launchSettings(PendingKind.OVERLAY, intent, callback)
    }

    override fun requestCallLogPermission(callback: (Result<Boolean>) -> Unit) {
        requestRuntimePermission(Manifest.permission.READ_CALL_LOG, callback)
    }

    override fun requestPhoneStatePermission(callback: (Result<Boolean>) -> Unit) {
        requestRuntimePermission(Manifest.permission.READ_PHONE_STATE, callback)
    }

    override fun requestNotificationsPermission(callback: (Result<Boolean>) -> Unit) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            callback(Result.success(true))
            return
        }
        requestRuntimePermission(Manifest.permission.POST_NOTIFICATIONS, callback)
    }

    override fun requestBatteryOptimizationExemption(callback: (Result<Boolean>) -> Unit) {
        if (isBatteryExempt()) {
            callback(Result.success(true))
            return
        }
        val packageUri = Uri.parse("package:${activity.packageName}")
        val requestIntent = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS).apply {
            data = packageUri
        }
        val intent =
            if (requestIntent.resolveActivity(activity.packageManager) != null) {
                requestIntent
            } else {
                Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
            }
        launchSettings(PendingKind.BATTERY, intent, callback)
    }

    override fun requestAudioPermission(callback: (Result<Boolean>) -> Unit) {
        val permission = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            Manifest.permission.READ_MEDIA_AUDIO
        } else {
            Manifest.permission.READ_EXTERNAL_STORAGE
        }
        requestRuntimePermission(permission, callback)
    }

    override fun requestExactAlarmsPermission(callback: (Result<Boolean>) -> Unit) {
        if (canScheduleExactAlarms()) {
            callback(Result.success(true))
            return
        }
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
            callback(Result.success(true))
            return
        }
        val intent = Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM).apply {
            data = Uri.parse("package:${activity.packageName}")
        }
        launchSettings(PendingKind.EXACT_ALARMS, intent, callback)
    }

    override fun openAppSettings() {
        val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
            data = Uri.parse("package:${activity.packageName}")
        }
        try {
            activity.startActivity(intent)
        } catch (e: Exception) {
            Log.w(TAG, "Cannot open app settings: ${e.message}")
        }
    }

    // ── Helpers ──────────────────────────────────────────────────────────────

    private fun launchSettings(
        kind: PendingKind,
        intent: Intent,
        callback: (Result<Boolean>) -> Unit,
    ) {
        if (pendingCallback != null) {
            callback(Result.failure(IllegalStateException("Another permission request is in progress")))
            return
        }
        pendingKind = kind
        pendingCallback = callback
        try {
            settingsLauncher.launch(intent)
        } catch (e: Exception) {
            clearPending()
            Log.e(TAG, "Failed to launch settings intent for $kind", e)
            callback(Result.failure(e))
        }
    }

    private fun requestRuntimePermission(
        permission: String,
        callback: (Result<Boolean>) -> Unit,
    ) {
        if (isPermissionGranted(permission)) {
            callback(Result.success(true))
            return
        }

        // Always use the system permission dialog first. Permanently denied
        // cases are handled in Flutter via "Open app settings" after a failed
        // attempt — auto-routing here falsely triggers after a settings revoke.
        if (pendingCallback != null) {
            callback(Result.failure(IllegalStateException("Another permission request is in progress")))
            return
        }

        pendingKind = null
        pendingCallback = callback
        try {
            permissionLauncher.launch(arrayOf(permission))
        } catch (e: Exception) {
            clearPending()
            Log.e(TAG, "Failed to request runtime permission $permission", e)
            callback(Result.failure(e))
        }
    }

    private fun clearPending() {
        pendingCallback = null
        pendingKind = null
    }
}
