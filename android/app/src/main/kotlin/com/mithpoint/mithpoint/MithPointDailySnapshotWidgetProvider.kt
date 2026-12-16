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

class MithPointDailySnapshotWidgetProvider : AppWidgetProvider() {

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
        const val ACTION_REFRESH = "com.mithpoint.mithpoint.REFRESH_SNAPSHOT_WIDGET"

        fun refreshAll(context: Context) {
            val mgr = AppWidgetManager.getInstance(context)
            val cn = ComponentName(context, MithPointDailySnapshotWidgetProvider::class.java)
            for (id in mgr.getAppWidgetIds(cn)) {
                updateAppWidget(context, mgr, id)
            }
        }

        private fun updateAppWidget(context: Context, mgr: AppWidgetManager, appWidgetId: Int) {
            val summary = readSnapshot(context)
            val views = RemoteViews(context.packageName, R.layout.widget_daily_snapshot)
            val dateLabel = SimpleDateFormat("EEE, d MMM", Locale.US).format(Calendar.getInstance().time)
            views.setTextViewText(R.id.snapshot_widget_date, "MithPoint • $dateLabel")
            views.setTextViewText(R.id.snapshot_widget_metrics, summary)

            val launchIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val pi = PendingIntent.getActivity(
                context,
                50000 + appWidgetId,
                launchIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.snapshot_widget_root, pi)
            mgr.updateAppWidget(appWidgetId, views)
        }

        private fun readSnapshot(context: Context): String {
            val dbFile = listOf(
                File(context.filesDir.parentFile, "app_flutter/mithpoint.sqlite"),
                File(context.filesDir, "mithpoint.sqlite")
            ).firstOrNull { it.exists() } ?: return "Habits 0/0 • Spend ₹0 • Focus 0m"

            var db: SQLiteDatabase? = null
            return try {
                db = SQLiteDatabase.openDatabase(dbFile.absolutePath, null, SQLiteDatabase.OPEN_READONLY)
                val todayKey = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Calendar.getInstance().time)

                var totalHabits = 0
                val habitTargets = mutableMapOf<String, Int>()
                db.rawQuery("SELECT id, target_value FROM habits WHERE is_archived = 0", null).use { c ->
                    while (c.moveToNext()) {
                        totalHabits++
                        habitTargets[c.getString(0)] = c.getInt(1).coerceAtLeast(1)
                    }
                }

                var doneHabits = 0
                db.rawQuery(
                    "SELECT habit_id, progress_value FROM habit_completions WHERE date_key = ?",
                    arrayOf(todayKey)
                ).use { c ->
                    while (c.moveToNext()) {
                        val target = habitTargets[c.getString(0)] ?: continue
                        if (c.getInt(1) >= target) doneHabits++
                    }
                }

                var spendMinor = 0L
                db.rawQuery(
                    "SELECT amount_minor FROM transactions WHERE date_key = ? AND type = 'expense'",
                    arrayOf(todayKey)
                ).use { c ->
                    while (c.moveToNext()) spendMinor += c.getLong(0)
                }

                var focusSec = 0L
                db.rawQuery(
                    "SELECT actual_duration_seconds FROM focus_sessions WHERE date_key = ?",
                    arrayOf(todayKey)
                ).use { c ->
                    while (c.moveToNext()) focusSec += c.getLong(0)
                }

                var moodText = "—"
                db.rawQuery(
                    "SELECT mood FROM journal_entries WHERE date_key = ? LIMIT 1",
                    arrayOf(todayKey)
                ).use { c ->
                    if (c.moveToFirst() && !c.isNull(0)) {
                        moodText = "${c.getInt(0)}/10"
                    }
                }

                "Habits $doneHabits/$totalHabits • Spend ₹${spendMinor / 100} • Focus ${focusSec / 60}m • Mood $moodText"
            } catch (_: Exception) {
                "Habits 0/0 • Spend ₹0 • Focus 0m"
            } finally {
                db?.close()
            }
        }
    }
}
