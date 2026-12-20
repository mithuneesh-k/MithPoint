package com.mithpoint.mithpoint

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.database.sqlite.SQLiteDatabase
import android.widget.RemoteViews
import java.io.File
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Locale

class MithPointFocusWidgetProvider : AppWidgetProvider() {

    override fun onUpdate(context: Context, mgr: AppWidgetManager, ids: IntArray) {
        for (id in ids) updateAppWidget(context, mgr, id)
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        val action = intent.action
        if (action == Intent.ACTION_DATE_CHANGED ||
            action == Intent.ACTION_TIMEZONE_CHANGED ||
            action == Intent.ACTION_BOOT_COMPLETED ||
            action == ACTION_REFRESH
        ) {
            refreshAll(context)
        }
    }

    companion object {
        const val ACTION_REFRESH = "com.mithpoint.mithpoint.REFRESH_FOCUS_WIDGET"

        fun refreshAll(context: Context) {
            val mgr = AppWidgetManager.getInstance(context)
            val cn = ComponentName(context, MithPointFocusWidgetProvider::class.java)
            for (id in mgr.getAppWidgetIds(cn)) updateAppWidget(context, mgr, id)
        }

        private fun updateAppWidget(context: Context, mgr: AppWidgetManager, appWidgetId: Int) {
            val (mins, sessions) = readFocusToday(context)
            val views = RemoteViews(context.packageName, R.layout.widget_focus)
            views.setTextViewText(R.id.focus_widget_minutes, "${mins}m")
            views.setTextViewText(
                R.id.focus_widget_sessions,
                "$sessions session${if (sessions == 1) "" else "s"} • Tap to start"
            )
            val launchIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
                putExtra("open_route", "focus_open")
            }
            val pi = PendingIntent.getActivity(
                context,
                70000 + appWidgetId,
                launchIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.focus_widget_root, pi)
            mgr.updateAppWidget(appWidgetId, views)
        }

        private fun readFocusToday(context: Context): Pair<Int, Int> {
            val dbFile = listOf(
                File(context.filesDir.parentFile, "app_flutter/mithpoint.sqlite"),
                File(context.filesDir, "mithpoint.sqlite")
            ).firstOrNull { it.exists() } ?: return Pair(0, 0)
            var db: SQLiteDatabase? = null
            return try {
                db = SQLiteDatabase.openDatabase(dbFile.absolutePath, null, SQLiteDatabase.OPEN_READONLY)
                val todayKey = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Calendar.getInstance().time)
                var sec = 0
                var count = 0
                db.rawQuery(
                    "SELECT actual_duration_seconds FROM focus_sessions WHERE date_key = ?",
                    arrayOf(todayKey)
                ).use { c ->
                    while (c.moveToNext()) {
                        sec += c.getInt(0)
                        count++
                    }
                }
                Pair(sec / 60, count)
            } catch (_: Exception) {
                Pair(0, 0)
            } finally {
                db?.close()
            }
        }
    }
}
