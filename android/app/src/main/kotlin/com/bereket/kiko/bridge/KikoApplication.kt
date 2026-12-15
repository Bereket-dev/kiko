package com.bereket.kiko.bridge

import android.app.Application
import android.util.Log
import androidx.activity.ComponentActivity
import com.bereket.kiko.alarms.AlarmsApiImpl
import com.bereket.kiko.alarms.AlarmsApiPigeonImpl
import com.bereket.kiko.alarms.AlarmSettingsSyncImpl
import com.bereket.kiko.alarms.SoundPickerApiImpl
import com.bereket.kiko.pigeon.SoundPickerApi
import com.bereket.kiko.alarms.NotificationHelper
import com.bereket.kiko.call.CallLogApiImpl
import com.bereket.kiko.pigeon.AlarmsApi
import com.bereket.kiko.pigeon.CallLogApi
import com.bereket.kiko.pigeon.LookupIndexApi
import com.bereket.kiko.pigeon.NativeEventsFlutterApi
import com.bereket.kiko.pigeon.PendingEventsApi
import com.bereket.kiko.pigeon.PermissionsApi
import com.bereket.kiko.pigeon.RecordingFilesApi
import com.bereket.kiko.pigeon.SettingsSyncApi
import com.bereket.kiko.recordings.RecordingFilesApiImpl
import io.flutter.embedding.engine.FlutterEngine

// ─────────────────────────────────────────────────────────────────────────────
// KikoApplication
// ─────────────────────────────────────────────────────────────────────────────
//
// Application-level singleton that holds the two encrypted native stores so
// they are available to both the Flutter engine (Pigeon) and background
// services (CallScreeningService, overlay) without re-creating them on each
// use.
// ─────────────────────────────────────────────────────────────────────────────

private const val TAG = "KikoApplication"

class KikoApplication : Application() {

    /** Shared singleton lookup store — Kotlin-only read; Dart writes via Pigeon. */
    lateinit var lookupStore: EncryptedLookupStore
        private set

    /** Shared singleton pending-events queue. */
    lateinit var pendingQueue: PendingEventQueue
        private set

    // ── API impl instances ────────────────────────────────────────────────────

    /** Call-log reader; available after [registerActivityHandlers] is called. */
    var callLogApi: CallLogApiImpl? = null
        private set

    /** Recording-files SAF accessor; available after [registerActivityHandlers]. */
    var recordingFilesApi: RecordingFilesApiImpl? = null
        private set

    /**
     * AlarmManager wrapper — available immediately after [onCreate] so that
     * BootReceiver and other background components can reschedule alarms
     * without waiting for a Flutter engine to start.
     */
    lateinit var alarmsApi: AlarmsApiImpl
        private set

    /**
     * Kotlin→Dart event sender. Available after [registerActivityHandlers].
     * Background services (PostCallDialogs, OverlayWindowService) use this
     * to push dialog results back to Flutter.
     */
    var nativeEventsSender: NativeEventsFlutterApi? = null
        private set

    // ── Lifecycle ─────────────────────────────────────────────────────────────

    override fun onCreate() {
        super.onCreate()
        lookupStore  = EncryptedLookupStore(this)
        pendingQueue = PendingEventQueue(this)
        alarmsApi    = AlarmsApiImpl(this)
        NotificationHelper.createChannels(this)
        Log.d(TAG, "KikoApplication initialised.")
    }

    // ── Pigeon registration ───────────────────────────────────────────────────

    /**
     * Registers all Pigeon HostApi handlers and the FlutterApi sender.
     * Called once from MainActivity.configureFlutterEngine.
     */
    fun registerActivityHandlers(activity: ComponentActivity, engine: FlutterEngine) {
        val messenger = engine.dartExecutor.binaryMessenger

        // ── Instantiate impl classes ──────────────────────────────────────────
        callLogApi        = CallLogApiImpl(this)
        recordingFilesApi = RecordingFilesApiImpl(this).also { it.attachActivity(activity) }

        val lookupImpl       = LookupIndexApiImpl(lookupStore)
        val pendingImpl      = PendingEventsApiImpl(pendingQueue)
        val settingsImpl     = SettingsSyncApiImpl(pendingQueue)
        val alarmsImplPigeon = AlarmsApiPigeonImpl(alarmsApi)
        val soundPickerImpl  = SoundPickerApiImpl(activity)

        // ── Register HostApi handlers that must not depend on permissions init ─
        // CallLog and friends are registered BEFORE PermissionsApiImpl so a
        // failure constructing Activity Result launchers cannot leave Recent
        // Calls with an unregistered pigeon channel (channel-error).
        LookupIndexApi.setUp(messenger, lookupImpl)
        PendingEventsApi.setUp(messenger, pendingImpl)
        SettingsSyncApi.setUp(messenger, settingsImpl)
        CallLogApi.setUp(messenger, callLogApi!!)
        RecordingFilesApi.setUp(messenger, recordingFilesApi!!)
        AlarmsApi.setUp(messenger, alarmsImplPigeon)
        SoundPickerApi.setUp(messenger, soundPickerImpl)
        AlarmSettingsSyncImpl(this, messenger) // writes kiko_alarm_prefs on syncAlarmSettings calls

        // ComponentActivity required for Activity Result permission/role flows.
        try {
            val permissionsImpl = PermissionsApiImpl(activity)
            PermissionsApi.setUp(messenger, permissionsImpl)
        } catch (e: Exception) {
            Log.e(TAG, "PermissionsApi registration failed — other channels still live", e)
        }

        // ── Create FlutterApi sender (Kotlin calls → Dart) ────────────────────
        nativeEventsSender = NativeEventsFlutterApi(messenger)

        Log.d(TAG, "Pigeon channels registered.")
    }
}
