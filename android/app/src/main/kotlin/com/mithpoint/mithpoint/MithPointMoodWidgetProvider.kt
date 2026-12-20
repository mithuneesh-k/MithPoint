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

class MithPointMoodWidgetProvider : AppWidgetProvider() {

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
        const val ACTION_REFRESH = "com.mithpoint.mithpoint.REFRESH_MOOD_WIDGET"

        fun refreshAll(context: Context) {
            val mgr = AppWidgetManager.getInstance(context)
            val cn = ComponentName(context, MithPointMoodWidgetProvider::class.java)
            for (id in mgr.getAppWidgetIds(cn)) updateAppWidget(context, mgr, id)
        }

        private fun updateAppWidget(context: Context, mgr: AppWidgetManager, appWidgetId: Int) {
            val (mood, energy) = readMoodToday(context)
            val views = RemoteViews(context.packageName, R.layout.widget_mood)
            views.setTextViewText(R.id.mood_widget_mood, "Mood ${mood?.toString() ?: "—"} / 10")
            views.setTextViewText(R.id.mood_widget_energy, "Energy ${energy?.toString() ?: "—"} / 10")
            val launchIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
                putExtra("open_route", "journal_open")
            }
            val pi = PendingIntent.getActivity(
                context,
                80000 + appWidgetId,
                launchIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.mood_widget_root, pi)
            mgr.updateAppWidget(appWidgetId, views)
        }

        private fun readMoodToday(context: Context): Pair<Int?, Int?> {
            val dbFile = listOf(
                File(context.filesDir.parentFile, "app_flutter/mithpoint.sqlite"),
                File(context.filesDir, "mithpoint.sqlite")
            ).firstOrNull { it.exists() } ?: return Pair(null, null)
            var db: SQLiteDatabase? = null
            return try {
                db = SQLiteDatabase.openDatabase(dbFile.absolutePath, null, SQLiteDatabase.OPEN_READONLY)
                val todayKey = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Calendar.getInstance().time)
                var mood: Int? = null
                var energy: Int? = null
                db.rawQuery(
                    "SELECT mood, energy FROM journal_entries WHERE date_key = ? LIMIT 1",
                    arrayOf(todayKey)
                ).use { c ->
                    if (c.moveToFirst()) {
                        if (!c.isNull(0)) mood = c.getInt(0)
                        if (!c.isNull(1)) energy = c.getInt(1)
                    }
                }
                Pair(mood, energy)
            } catch (_: Exception) {
                Pair(null, null)
            } finally {
                db?.close()
            }
        }
    }
}
