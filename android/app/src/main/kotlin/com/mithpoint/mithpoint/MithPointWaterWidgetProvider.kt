package com.mithpoint.mithpoint

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.database.sqlite.SQLiteDatabase
import android.widget.RemoteViews
import java.io.File
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Locale
import java.util.UUID

class MithPointWaterWidgetProvider : AppWidgetProvider() {

    override fun onUpdate(context: Context, mgr: AppWidgetManager, ids: IntArray) {
        for (id in ids) updateAppWidget(context, mgr, id)
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        val action = intent.action
        if (action == ACTION_ADD_WATER) {
            addWaterMl(context, 250)
            refreshAll(context)
            MithPointStreakWidgetProvider.refreshAll(context)
            MithPointDailySnapshotWidgetProvider.refreshAll(context)
            return
        }
        if (action == Intent.ACTION_DATE_CHANGED ||
            action == Intent.ACTION_TIMEZONE_CHANGED ||
            action == Intent.ACTION_BOOT_COMPLETED ||
            action == ACTION_REFRESH
        ) {
            refreshAll(context)
        }
    }

    companion object {
        const val ACTION_REFRESH = "com.mithpoint.mithpoint.REFRESH_WATER_WIDGET"
        const val ACTION_ADD_WATER = "com.mithpoint.mithpoint.ACTION_ADD_WATER"
        private const val WATER_HABIT_ID = "habit_water_target"

        fun refreshAll(context: Context) {
            val mgr = AppWidgetManager.getInstance(context)
            val cn = ComponentName(context, MithPointWaterWidgetProvider::class.java)
            for (id in mgr.getAppWidgetIds(cn)) {
                updateAppWidget(context, mgr, id)
            }
        }

        private fun updateAppWidget(context: Context, mgr: AppWidgetManager, appWidgetId: Int) {
            val (consumed, target) = readWaterStatus(context)
            val pct = ((consumed.toDouble() / target.coerceAtLeast(1)) * 100).toInt().coerceIn(0, 999)
            val views = RemoteViews(context.packageName, R.layout.widget_water)
            views.setTextViewText(R.id.water_widget_amount, "$consumed / $target ml")
            views.setTextViewText(R.id.water_widget_percent, "$pct% of goal")

            val launchIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val launchPi = PendingIntent.getActivity(
                context,
                40000 + appWidgetId,
                launchIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.water_widget_root, launchPi)

            val addIntent = Intent(context, MithPointWaterWidgetProvider::class.java).apply {
                action = ACTION_ADD_WATER
            }
            val addPi = PendingIntent.getBroadcast(
                context,
                41000 + appWidgetId,
                addIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.water_widget_add_btn, addPi)

            mgr.updateAppWidget(appWidgetId, views)
        }

        private fun openDb(context: Context, readOnly: Boolean): SQLiteDatabase? {
            val dbFile = listOf(
                File(context.filesDir.parentFile, "app_flutter/mithpoint.sqlite"),
                File(context.filesDir, "mithpoint.sqlite")
            ).firstOrNull { it.exists() } ?: return null
            val flags = if (readOnly) SQLiteDatabase.OPEN_READONLY else SQLiteDatabase.OPEN_READWRITE
            return SQLiteDatabase.openDatabase(dbFile.absolutePath, null, flags)
        }

        private fun readWaterStatus(context: Context): Pair<Int, Int> {
            var db: SQLiteDatabase? = null
            return try {
                db = openDb(context, readOnly = true) ?: return Pair(0, 3000)
                var target = 3000
                db.rawQuery("SELECT target_value FROM habits WHERE id = ? LIMIT 1", arrayOf(WATER_HABIT_ID))
                    .use { c -> if (c.moveToFirst()) target = c.getInt(0).coerceAtLeast(250) }

                val todayKey = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Calendar.getInstance().time)
                var consumed = 0
                db.rawQuery(
                    "SELECT progress_value FROM habit_completions WHERE habit_id = ? AND date_key = ? LIMIT 1",
                    arrayOf(WATER_HABIT_ID, todayKey)
                ).use { c -> if (c.moveToFirst()) consumed = c.getInt(0) }

                Pair(consumed, target)
            } catch (_: Exception) {
                Pair(0, 3000)
            } finally {
                db?.close()
            }
        }

        private fun addWaterMl(context: Context, deltaMl: Int) {
            var db: SQLiteDatabase? = null
            try {
                db = openDb(context, readOnly = false) ?: return
                val todayKey = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Calendar.getInstance().time)
                val nowSec = System.currentTimeMillis() / 1000L

                var existingId: String? = null
                var existingProgress = 0
                db.rawQuery(
                    "SELECT id, progress_value FROM habit_completions WHERE habit_id = ? AND date_key = ? LIMIT 1",
                    arrayOf(WATER_HABIT_ID, todayKey)
                ).use { c ->
                    if (c.moveToFirst()) {
                        existingId = c.getString(0)
                        existingProgress = c.getInt(1)
                    }
                }

                val nextProg = existingProgress + deltaMl
                if (existingId != null) {
                    val cv = ContentValues().apply {
                        put("progress_value", nextProg)
                        put("completed_at", nowSec)
                    }
                    db.update("habit_completions", cv, "id = ?", arrayOf(existingId))
                } else {
                    val cv = ContentValues().apply {
                        put("id", UUID.randomUUID().toString())
                        put("habit_id", WATER_HABIT_ID)
                        put("date_key", todayKey)
                        put("completed_at", nowSec)
                        put("count", 1)
                        put("progress_value", nextProg)
                        put("note", "")
                    }
                    db.insert("habit_completions", null, cv)
                }
            } catch (_: Exception) {
                // Ignore transient errors
            } finally {
                db?.close()
            }
        }
    }
}
