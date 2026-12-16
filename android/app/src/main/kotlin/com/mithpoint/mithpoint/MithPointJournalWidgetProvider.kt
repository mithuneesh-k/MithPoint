package com.mithpoint.mithpoint

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.database.sqlite.SQLiteDatabase
import android.os.Bundle
import android.view.View
import android.widget.RemoteViews
import java.io.File
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Locale

class MithPointJournalWidgetProvider : AppWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        for (appWidgetId in appWidgetIds) {
            val options = appWidgetManager.getAppWidgetOptions(appWidgetId)
            updateAppWidget(context, appWidgetManager, appWidgetId, options)
        }
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle
    ) {
        updateAppWidget(context, appWidgetManager, appWidgetId, newOptions)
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
        const val ACTION_REFRESH = "com.mithpoint.mithpoint.REFRESH_JOURNAL_WIDGET"

        fun refreshAll(context: Context) {
            val mgr = AppWidgetManager.getInstance(context)
            val cn = ComponentName(context, MithPointJournalWidgetProvider::class.java)
            val ids = mgr.getAppWidgetIds(cn)
            for (id in ids) {
                updateAppWidget(context, mgr, id, mgr.getAppWidgetOptions(id))
            }
        }

        private fun updateAppWidget(
            context: Context,
            appWidgetManager: AppWidgetManager,
            appWidgetId: Int,
            options: Bundle?
        ) {
            val minWidth = options?.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 110) ?: 110
            val minHeight = options?.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 40) ?: 40

            val data = readJournalStreakFromDb(context)
            val views = RemoteViews(context.packageName, R.layout.widget_journal_streak)

            views.setTextViewText(R.id.journal_widget_count, data.currentStreak.toString())
            views.setTextViewText(
                R.id.journal_widget_subtitle,
                if (data.writtenToday) "Recorded today" else "Write today's entry"
            )
            views.setTextViewText(
                R.id.journal_widget_extra,
                "Best: ${data.longestStreak}d  •  ${data.recentDots}"
            )

            val isCompact = minWidth < 105
            val isExpanded = minHeight >= 95 || minWidth >= 210
            views.setViewVisibility(
                R.id.journal_widget_label_group,
                if (isCompact) View.GONE else View.VISIBLE
            )
            views.setViewVisibility(
                R.id.journal_widget_extra,
                if (isExpanded) View.VISIBLE else View.GONE
            )

            val launchIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val pi = PendingIntent.getActivity(
                context,
                20000 + appWidgetId,
                launchIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.journal_widget_root, pi)

            appWidgetManager.updateAppWidget(appWidgetId, views)
        }

        private data class JournalStreakData(
            val currentStreak: Int,
            val longestStreak: Int,
            val writtenToday: Boolean,
            val recentDots: String
        )

        private fun readJournalStreakFromDb(context: Context): JournalStreakData {
            val dbCandidates = listOf(
                File(context.filesDir.parentFile, "app_flutter/mithpoint.sqlite"),
                File(context.filesDir, "mithpoint.sqlite")
            )
            val dbFile = dbCandidates.firstOrNull { it.exists() }
                ?: return JournalStreakData(0, 0, false, "·······")

            var db: SQLiteDatabase? = null
            return try {
                db = SQLiteDatabase.openDatabase(
                    dbFile.absolutePath,
                    null,
                    SQLiteDatabase.OPEN_READONLY
                )
                val qualifyingDates = mutableSetOf<String>()

                // Only count days with actual user-recorded journal content (never empty auto-created rows)
                db.rawQuery(
                    """
                    SELECT date_key FROM journal_entries
                    WHERE TRIM(COALESCE(content_markdown, '')) != ''
                       OR TRIM(COALESCE(learnings_json, '[]')) NOT IN ('', '[]')
                       OR mood IS NOT NULL
                       OR energy IS NOT NULL
                       OR wake_up_time_minutes IS NOT NULL
                       OR sleep_time_minutes IS NOT NULL
                    """.trimIndent(),
                    null
                ).use { c ->
                    while (c.moveToNext()) {
                        qualifyingDates.add(c.getString(0))
                    }
                }

                db.rawQuery("SELECT DISTINCT date_key FROM learning_resources", null).use { c ->
                    while (c.moveToNext()) {
                        qualifyingDates.add(c.getString(0))
                    }
                }

                db.rawQuery("SELECT DISTINCT date_key FROM journal_contact_links", null).use { c ->
                    while (c.moveToNext()) {
                        qualifyingDates.add(c.getString(0))
                    }
                }

                val sdf = SimpleDateFormat("yyyy-MM-dd", Locale.US)
                val todayKey = sdf.format(Calendar.getInstance().time)
                val writtenToday = qualifyingDates.contains(todayKey)
                val (cur, lng) = computeStreaks(qualifyingDates, todayKey, sdf)

                val dots = StringBuilder()
                for (offset in 6 downTo 0) {
                    val cal = Calendar.getInstance()
                    cal.add(Calendar.DAY_OF_YEAR, -offset)
                    val k = sdf.format(cal.time)
                    dots.append(if (qualifyingDates.contains(k)) "●" else "○")
                }

                JournalStreakData(cur, lng, writtenToday, dots.toString())
            } catch (_: Exception) {
                JournalStreakData(0, 0, false, "·······")
            } finally {
                db?.close()
            }
        }

        private fun computeStreaks(
            keys: Set<String>,
            todayKey: String,
            sdf: SimpleDateFormat
        ): Pair<Int, Int> {
            if (keys.isEmpty()) return Pair(0, 0)

            var current = 0
            val cal = Calendar.getInstance()
            if (!keys.contains(todayKey)) {
                cal.add(Calendar.DAY_OF_YEAR, -1)
            }
            while (keys.contains(sdf.format(cal.time))) {
                current++
                cal.add(Calendar.DAY_OF_YEAR, -1)
            }

            val sorted = keys.sorted()
            var longest = 0
            var run = 0
            var prevMillis: Long? = null
            for (k in sorted) {
                val d = sdf.parse(k)?.time ?: continue
                if (prevMillis != null && ((d - prevMillis) / 86400000L) == 1L) {
                    run++
                } else {
                    run = 1
                }
                if (run > longest) longest = run
                prevMillis = d
            }
            return Pair(current, longest)
        }
    }
}
