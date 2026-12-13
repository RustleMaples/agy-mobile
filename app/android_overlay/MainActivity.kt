package io.agymobile.agy_mobile

import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.view.Display
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "agy.mobile/core"
    private var refreshRateMode: String = "auto"
    private var frameActive: Boolean = false
    private var methodChannel: MethodChannel? = null
    private var initialDeepLink: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val uri = intent?.dataString
        if (!uri.isNullOrEmpty() && uri.startsWith("antigravity://")) {
            initialDeepLink = uri
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val uri = intent.dataString
        if (!uri.isNullOrEmpty() && uri.startsWith("antigravity://")) {
            initialDeepLink = uri
            runOnUiThread {
                methodChannel?.invokeMethod("onDeepLink", uri)
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        flutterEngine.plugins.add(FeelPlugin())
        val ch = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
        methodChannel = ch
        ch.setMethodCallHandler { call, result ->
                when (call.method) {
                    "getNativeLibDir" -> result.success(applicationInfo.nativeLibraryDir)
                    "getAppFilesDir" -> result.success(applicationContext.filesDir.absolutePath)
                    "getInitialDeepLink" -> {
                        val link = initialDeepLink
                        initialDeepLink = null
                        result.success(link)
                    }
                    "setKeepScreenOn" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: false
                        runOnUiThread {
                            if (enabled) {
                                window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                            } else {
                                window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                            }
                        }
                        result.success(true)
                    }
                    "setRefreshRateMode" -> {
                        val mode = call.argument<String>("mode") ?: "auto"
                        refreshRateMode = mode
                        runOnUiThread { applyRefreshRate() }
                        result.success(null)
                    }
                    "setFrameActive" -> {
                        val active = call.argument<Boolean>("active") ?: false
                        frameActive = active
                        if (refreshRateMode == "auto") {
                            runOnUiThread { applyRefreshRate() }
                        }
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onResume() {
        super.onResume()
        applyRefreshRate()
    }

    private fun applyRefreshRate() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return
        val currentDisplay: Display? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            display
        } else {
            @Suppress("DEPRECATION")
            windowManager.defaultDisplay
        }
        val disp = currentDisplay ?: return
        val wantHigh = (refreshRateMode == "max") || (refreshRateMode == "auto" && frameActive)
        val targetModeId = if (!wantHigh) {
            0
        } else {
            val activeMode = disp.mode
            disp.supportedModes
                .filter {
                    it.physicalWidth == activeMode.physicalWidth &&
                        it.physicalHeight == activeMode.physicalHeight
                }
                .maxByOrNull { it.refreshRate }
                ?.modeId ?: 0
        }
        val attrs = window.attributes
        if (attrs.preferredDisplayModeId != targetModeId) {
            attrs.preferredDisplayModeId = targetModeId
            window.attributes = attrs
        }
    }
}
