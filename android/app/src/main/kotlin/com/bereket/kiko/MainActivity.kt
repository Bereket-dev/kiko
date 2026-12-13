package com.bereket.kiko

import android.media.AudioManager
import android.view.WindowManager
import com.bereket.kiko.bridge.KikoApplication
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// FlutterFragmentActivity is required by local_auth (BiometricPrompt needs a FragmentActivity).
class MainActivity : FlutterFragmentActivity() {

    override fun onResume() {
        super.onResume()
        // Route hardware volume keys to the media stream so the in-app
        // recording player follows the device volume controller.
        volumeControlStream = AudioManager.STREAM_MUSIC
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
