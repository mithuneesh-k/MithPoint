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

class MithPointHabitsTodayWidgetProvider : AppWidgetProvider() {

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
        const val ACTION_REFRESH = "com.mithpoint.mithpoint.REFRESH_HABITS_TODAY_WIDGET"

        fun refreshAll(context: Context) {
            val mgr = AppWidgetManager.getInstance(context)
            val cn = ComponentName(context, MithPointHabitsTodayWidgetProvider::class.java)
            for (id in mgr.getAppWidgetIds(cn)) updateAppWidget(context, mgr, id)
        }

        private fun updateAppWidget(context: Context, mgr: AppWidgetManager, appWidgetId: Int) {
            val (done, total) = readHabitsToday(context)
            val pct = if (total > 0) (done * 100) / total else 0
            val views = RemoteViews(context.packageName, R.layout.widget_habits_today)
            views.setTextViewText(R.id.habits_today_widget_count, "$done / $total Done")
            views.setTextViewText(R.id.habits_today_widget_pct, "$pct% completed")
            val launchIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
                putExtra("open_route", "habits_open")
            }
            val pi = PendingIntent.getActivity(
                context,
                90000 + appWidgetId,
                launchIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.habits_today_widget_root, pi)
            mgr.updateAppWidget(appWidgetId, views)
        }

        private fun readHabitsToday(context: Context): Pair<Int, Int> {
            val dbFile = listOf(
                File(context.filesDir.parentFile, "app_flutter/mithpoint.sqlite"),
                File(context.filesDir, "mithpoint.sqlite")
            ).firstOrNull { it.exists() } ?: return Pair(0, 0)
            var db: SQLiteDatabase? = null
            return try {
                db = SQLiteDatabase.openDatabase(dbFile.absolutePath, null, SQLiteDatabase.OPEN_READONLY)
                val todayKey = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Calendar.getInstance().time)
                val targets = mutableMapOf<String, Int>()
                db.rawQuery("SELECT id, target_value FROM habits WHERE is_archived = 0", null).use { c ->
                    while (c.moveToNext()) targets[c.getString(0)] = c.getInt(1).coerceAtLeast(1)
                }
                var done = 0
                db.rawQuery(
                    "SELECT habit_id, progress_value FROM habit_completions WHERE date_key = ?",
                    arrayOf(todayKey)
                ).use { c ->
                    while (c.moveToNext()) {
                        val t = targets[c.getString(0)] ?: continue
                        if (c.getInt(1) >= t) done++
                    }
                }
                Pair(done, targets.size)
            } catch (_: Exception) {
                Pair(0, 0)
            } finally {
                db?.close()
            }
        }
    }
}
