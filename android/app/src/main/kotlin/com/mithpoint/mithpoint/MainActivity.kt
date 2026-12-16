package com.mithpoint.mithpoint

import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    private var pendingSharedText: String? = null
    private var shareChannel: MethodChannel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        extractShareIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val shared = extractShareIntent(intent)
        if (shared != null) {
            shareChannel?.invokeMethod("onSharedText", shared)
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
    }
}
