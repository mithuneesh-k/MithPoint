package com.mithpoint.mithpoint

import android.Manifest
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.location.Geocoder
import android.location.Location
import android.location.LocationManager
import android.os.Bundle
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import java.io.File
import java.util.Locale
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    private var pendingSharedText: String? = null
    private var pendingOpenRoute: String? = null
    private var shareChannel: MethodChannel? = null
    private var navChannel: MethodChannel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        extractShareIntent(intent)
        pendingOpenRoute = intent?.getStringExtra("open_route")
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val shared = extractShareIntent(intent)
        if (shared != null) {
            shareChannel?.invokeMethod("onSharedText", shared)
        }
        val route = intent.getStringExtra("open_route")
        if (!route.isNullOrBlank()) {
            pendingOpenRoute = route
            navChannel?.invokeMethod("onOpenRoute", route)
        }
    }

    private fun extractShareIntent(intent: Intent?): String? {
        if (intent == null) return null
        if (intent.action == Intent.ACTION_SEND && intent.type == "text/plain") {
            val text = intent.getStringExtra(Intent.EXTRA_TEXT)
            if (!text.isNullOrBlank()) {
                pendingSharedText = text
                return text
            }
        }
        return null
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.mithpoint.mithpoint/widget"
        ).setMethodCallHandler { call, result ->
            if (call.method == "refreshStreakWidget") {
                MithPointStreakWidgetProvider.refreshAll(this)
                MithPointJournalWidgetProvider.refreshAll(this)
                MithPointFinanceWidgetProvider.refreshAll(this)
                MithPointWaterWidgetProvider.refreshAll(this)
                MithPointDailySnapshotWidgetProvider.refreshAll(this)
                MithPointFocusWidgetProvider.refreshAll(this)
                MithPointMoodWidgetProvider.refreshAll(this)
                MithPointHabitsTodayWidgetProvider.refreshAll(this)
                result.success(null)
            } else {
                result.notImplemented()
            }
        }

        shareChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.mithpoint.mithpoint/share"
        )
        shareChannel?.setMethodCallHandler { call, result ->
            if (call.method == "getInitialSharedText") {
                val value = pendingSharedText
                pendingSharedText = null
                result.success(value)
            } else {
                result.notImplemented()
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.mithpoint.mithpoint/icon"
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "getAppIcon" -> {
                    val whiteCn = ComponentName(this, "$packageName.IconWhite")
                    val state = packageManager.getComponentEnabledSetting(whiteCn)
                    result.success(
                        if (state == PackageManager.COMPONENT_ENABLED_STATE_ENABLED) "white" else "blue"
                    )
                }
                "setAppIcon" -> {
                    val key = (call.arguments as? String) ?: "blue"
                    val blueCn = ComponentName(this, "$packageName.IconBlue")
                    val whiteCn = ComponentName(this, "$packageName.IconWhite")
                    val enableBlue = key != "white"
                    packageManager.setComponentEnabledSetting(
                        blueCn,
                        if (enableBlue) PackageManager.COMPONENT_ENABLED_STATE_ENABLED else PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
                        PackageManager.DONT_KILL_APP
                    )
                    packageManager.setComponentEnabledSetting(
                        whiteCn,
                        if (!enableBlue) PackageManager.COMPONENT_ENABLED_STATE_ENABLED else PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
                        PackageManager.DONT_KILL_APP
                    )
                    result.success(key)
                }
                else -> result.notImplemented()
            }
        }

        navChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.mithpoint.mithpoint/navigation"
        )
        navChannel?.setMethodCallHandler { call, result ->
            if (call.method == "getInitialOpenRoute") {
                val r = pendingOpenRoute
                pendingOpenRoute = null
                result.success(r)
            } else {
                result.notImplemented()
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.mithpoint.mithpoint/location"
        ).setMethodCallHandler { call, result ->
            if (call.method == "getCurrentLocation") {
                val fine = ContextCompat.checkSelfPermission(this, Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED
                val coarse = ContextCompat.checkSelfPermission(this, Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED
                if (!fine && !coarse) {
                    ActivityCompat.requestPermissions(
                        this,
                        arrayOf(Manifest.permission.ACCESS_COARSE_LOCATION, Manifest.permission.ACCESS_FINE_LOCATION),
                        101
                    )
                    result.success(null)
                    return@setMethodCallHandler
                }
                val lm = getSystemService(Context.LOCATION_SERVICE) as? LocationManager
                var best: Location? = null
                if (lm != null) {
                    for (provider in lm.getProviders(true)) {
                        val loc = try { lm.getLastKnownLocation(provider) } catch (_: SecurityException) { null }
                        if (loc != null && (best == null || loc.accuracy < best.accuracy)) {
                            best = loc
                        }
                    }
                }
                if (best == null) {
                    result.success(null)
                    return@setMethodCallHandler
                }
                var label = ""
                try {
                    @Suppress("DEPRECATION")
                    val list = Geocoder(this, Locale.getDefault()).getFromLocation(best.latitude, best.longitude, 1)
                    if (!list.isNullOrEmpty()) {
                        val addr = list[0]
                        label = listOfNotNull(addr.subLocality, addr.locality, addr.adminArea)
                            .distinct()
                            .take(2)
                            .joinToString(", ")
                    }
                } catch (_: Exception) {}
                result.success(
                    mapOf(
                        "latitude" to best.latitude,
                        "longitude" to best.longitude,
                        "locationName" to label
                    )
                )
            } else {
                result.notImplemented()
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.mithpoint.mithpoint/updater"
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "getCacheDir" -> {
                    val dir = externalCacheDir ?: cacheDir
                    result.success(dir.absolutePath)
                }
                "getVersion" -> {
                    val info = packageManager.getPackageInfo(packageName, 0)
                    result.success(info.versionName ?: "1.0.0")
                }
                "installApk" -> {
                    val path = call.argument<String>("filePath")
                    if (path.isNullOrBlank()) {
                        result.error("INVALID_PATH", "Missing APK path", null)
                        return@setMethodCallHandler
                    }
                    try {
                        val file = File(path)
                        val uri = FileProvider.getUriForFile(
                            this,
                            "$packageName.fileprovider",
                            file
                        )
                        val installIntent = Intent(Intent.ACTION_VIEW).apply {
                            setDataAndType(uri, "application/vnd.android.package-archive")
                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        startActivity(installIntent)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("INSTALL_FAILED", e.message, null)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }
}
