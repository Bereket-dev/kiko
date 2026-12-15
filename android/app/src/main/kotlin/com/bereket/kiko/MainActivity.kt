package com.bereket.kiko

import android.content.Intent
import android.media.AudioManager
import android.os.Bundle
import android.view.WindowManager
import com.bereket.kiko.bridge.KikoApplication
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// FlutterFragmentActivity is required by local_auth (BiometricPrompt needs a FragmentActivity).
//
// Also forwards kiko:// deep links (alarm ring screen + shade notifications)
// to Dart via the "com.bereket.kiko/deep_link" MethodChannel:
//   • takeInitialRoute — Dart pulls the launch/cold-start route once.
//   • route           — Kotlin pushes a route when the Activity gets a
//                       new VIEW intent while Flutter is already running.
class MainActivity : FlutterFragmentActivity() {

    private var pendingRoute: String? = null
    private var deepLinkChannel: MethodChannel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        pendingRoute = routeFromIntent(intent)
        // Route hardware volume keys to the media stream so the in-app
        // recording player follows the device volume controller.
        volumeControlStream = AudioManager.STREAM_MUSIC
    }

    override fun onResume() {
        super.onResume()
        // Route hardware volume keys to the media stream so the in-app
        // recording player follows the device volume controller.
        volumeControlStream = AudioManager.STREAM_MUSIC
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        routeFromIntent(intent)?.let(::deliverRoute)
    }

    /** Normalises a kiko:// VIEW intent into an in-app router path. */
    private fun routeFromIntent(intent: Intent?): String? {
        val data = intent?.data ?: return null
        if (data.scheme != "kiko") return null
        var raw = data.toString()
        for (prefix in listOf("kiko://", "kiko:/", "kiko:")) {
            if (raw.startsWith(prefix)) {
                raw = raw.removePrefix(prefix)
                break
            }
        }
        raw = raw.trimStart('/')
        if (raw.isBlank()) return null
        return "/$raw"
    }

    private fun deliverRoute(route: String) {
        // Keep the pending copy so a cold start can still pick it up if the
        // push arrives before Dart has registered its method-call handler.
        pendingRoute = route
        deepLinkChannel?.invokeMethod("route", route)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Pigeon handlers are registered in KikoApplication.
        // Activity-level handlers (permissions requiring Activity context)
        // are registered here once the engine is ready.
        val app = application as? KikoApplication ?: return
        app.registerActivityHandlers(this, flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.bereket.kiko/deep_link",
        ).also { channel ->
            deepLinkChannel = channel
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "takeInitialRoute" -> {
                        val route = pendingRoute
                        pendingRoute = null
                        result.success(route)
                    }
                    else -> result.notImplemented()
                }
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.bereket.kiko/secure_flag",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "setSecureFlag" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: false
                    runOnUiThread {
                        if (enabled) {
                            window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        } else {
                            window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        }
                    }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }
}
