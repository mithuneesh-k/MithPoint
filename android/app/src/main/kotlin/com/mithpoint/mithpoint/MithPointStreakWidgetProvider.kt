package com.mithpoint.mithpoint

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.ContentValues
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
import java.util.UUID

class MithPointStreakWidgetProvider : AppWidgetProvider() {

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

    override fun onDeleted(context: Context, appWidgetIds: IntArray) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val editor = prefs.edit()
        for (id in appWidgetIds) {
            editor.remove(prefKey(id))
        }
        editor.apply()
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        val action = intent.action
        if (action == ACTION_TOGGLE_HABIT) {
            val habitId = intent.getStringExtra(EXTRA_HABIT_ID)
            if (!habitId.isNullOrBlank()) {
                toggleOrIncrementHabit(context, habitId)
                refreshAll(context)
            }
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
        const val ACTION_REFRESH = "com.mithpoint.mithpoint.REFRESH_STREAK_WIDGET"
        const val ACTION_TOGGLE_HABIT = "com.mithpoint.mithpoint.ACTION_TOGGLE_HABIT"
        const val EXTRA_HABIT_ID = "extra_habit_id"
        const val PREFS_NAME = "mithpoint_widget_prefs"

        fun prefKey(appWidgetId: Int): String = "habit_$appWidgetId"

        fun refreshAll(context: Context) {
            val mgr = AppWidgetManager.getInstance(context)
            val cn = ComponentName(context, MithPointStreakWidgetProvider::class.java)
            val ids = mgr.getAppWidgetIds(cn)
            for (id in ids) {
                updateAppWidget(context, mgr, id, mgr.getAppWidgetOptions(id))
            }
        }

        fun updateAppWidget(
            context: Context,
            appWidgetManager: AppWidgetManager,
            appWidgetId: Int,
            options: Bundle?
        ) {
            val minWidth = options?.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 110) ?: 110
            val minHeight = options?.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 40) ?: 40

            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val configuredHabitId = prefs.getString(prefKey(appWidgetId), null)

            val data = readHabitStreakFromDb(context, configuredHabitId)
            val views = RemoteViews(context.packageName, R.layout.widget_streak)

            views.setTextViewText(R.id.widget_streak_count, data.currentStreak.toString())
            views.setTextViewText(R.id.widget_habit_name, data.label)

            val statusText = if (data.isMeasurable) {
                val u = if (data.unit.isNotBlank()) " ${data.unit}" else ""
                "${data.todayProgress}/${data.targetValue}$u"
            } else {
                if (data.completedToday) "Done today" else "Tap to complete"
            }
            views.setTextViewText(
                R.id.widget_streak_label,
                "${data.currentStreak}d • $statusText"
            )
            views.setTextViewText(
                R.id.widget_extra_info,
                "Best: ${data.longestStreak}d  •  ${data.recentDots}"
            )
            views.setImageViewResource(
                R.id.widget_action_btn,
                if (data.completedToday) R.drawable.ic_check_circle_done else R.drawable.ic_check_circle
            )

            // Adaptive sizing without text clipping
            val isCompact = minWidth < 105
            val isExpanded = minHeight >= 95 || minWidth >= 210
            views.setViewVisibility(
                R.id.widget_label_group,
                if (isCompact) View.GONE else View.VISIBLE
            )
            views.setViewVisibility(
                R.id.widget_action_btn,
                if (isCompact || data.habitId == null) View.GONE else View.VISIBLE
            )
            views.setViewVisibility(
                R.id.widget_extra_info,
                if (isExpanded) View.VISIBLE else View.GONE
            )

            val launchIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val launchPi = PendingIntent.getActivity(
                context,
                appWidgetId,
                launchIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.widget_root, launchPi)

            if (data.habitId != null) {
                val toggleIntent = Intent(context, MithPointStreakWidgetProvider::class.java).apply {
                    action = ACTION_TOGGLE_HABIT
                    putExtra(EXTRA_HABIT_ID, data.habitId)
                }
                val togglePi = PendingIntent.getBroadcast(
                    context,
                    10000 + appWidgetId,
                    toggleIntent,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                )
                views.setOnClickPendingIntent(R.id.widget_action_btn, togglePi)
            }

            appWidgetManager.updateAppWidget(appWidgetId, views)
        }

        private data class HabitWidgetData(
            val habitId: String?,
            val currentStreak: Int,
            val longestStreak: Int,
            val label: String,
            val recentDots: String,
            val isMeasurable: Boolean,
            val todayProgress: Int,
            val targetValue: Int,
            val unit: String,
            val completedToday: Boolean
        )

        private fun openDb(context: Context, readOnly: Boolean): SQLiteDatabase? {
            val dbCandidates = listOf(
                File(context.filesDir.parentFile, "app_flutter/mithpoint.sqlite"),
                File(context.filesDir, "mithpoint.sqlite")
            )
            val dbFile = dbCandidates.firstOrNull { it.exists() } ?: return null
            val flags = if (readOnly) SQLiteDatabase.OPEN_READONLY else SQLiteDatabase.OPEN_READWRITE
            return SQLiteDatabase.openDatabase(dbFile.absolutePath, null, flags)
        }

        private fun readHabitStreakFromDb(
            context: Context,
            configuredHabitId: String?
        ): HabitWidgetData {
            var db: SQLiteDatabase? = null
            return try {
                db = openDb(context, readOnly = true)
                    ?: return HabitWidgetData(
                        null, 0, 0, "MithPoint Habits", "·······", false, 0, 1, "", false
                    )

                data class HabitMeta(
                    val id: String,
                    val name: String,
                    val habitType: String,
                    val targetValue: Int,
                    val unit: String
                )

                val activeHabits = mutableMapOf<String, HabitMeta>()
                db.rawQuery(
                    "SELECT id, name, habit_type, target_value, unit FROM habits WHERE is_archived = 0",
                    null
                ).use { c ->
                    while (c.moveToNext()) {
                        val id = c.getString(0)
                        activeHabits[id] = HabitMeta(
                            id = id,
                            name = c.getString(1),
                            habitType = c.getString(2) ?: "binary",
                            targetValue = c.getInt(3).coerceAtLeast(1),
                            unit = c.getString(4) ?: ""
                        )
                    }
                }
                if (activeHabits.isEmpty()) {
                    return HabitWidgetData(
                        null, 0, 0, "No Active Habits", "·······", false, 0, 1, "", false
                    )
                }

                val sdf = SimpleDateFormat("yyyy-MM-dd", Locale.US)
                val todayKey = sdf.format(Calendar.getInstance().time)

                val completedDatesByHabit = mutableMapOf<String, MutableSet<String>>()
                val todayProgressByHabit = mutableMapOf<String, Int>()
                db.rawQuery(
                    "SELECT habit_id, date_key, progress_value FROM habit_completions",
                    null
                ).use { c ->
                    while (c.moveToNext()) {
                        val hId = c.getString(0)
                        val dk = c.getString(1)
                        val prog = c.getInt(2)
                        val meta = activeHabits[hId] ?: continue
                        if (dk == todayKey) {
                            todayProgressByHabit[hId] = prog
                        }
                        if (prog >= meta.targetValue) {
                            completedDatesByHabit.getOrPut(hId) { mutableSetOf() }.add(dk)
                        }
                    }
                }

                val chosenMeta: HabitMeta = if (configuredHabitId != null && activeHabits.containsKey(configuredHabitId)) {
                    activeHabits[configuredHabitId]!!
                } else {
                    // Fallback to best active habit when unconfigured
                    var fallback = activeHabits.values.first()
                    var bestCur = -1
                    for (meta in activeHabits.values) {
                        val keys = completedDatesByHabit[meta.id] ?: emptySet()
                        val (cur, _) = computeStreaks(keys, todayKey, sdf)
                        if (cur > bestCur) {
                            bestCur = cur
                            fallback = meta
                        }
                    }
                    fallback
                }

                val keys = completedDatesByHabit[chosenMeta.id] ?: emptySet()
                val (cur, lng) = computeStreaks(keys, todayKey, sdf)
                val todayProg = todayProgressByHabit[chosenMeta.id] ?: 0
                val isCompletedToday = todayProg >= chosenMeta.targetValue

                val dots = StringBuilder()
                for (offset in 6 downTo 0) {
                    val cal = Calendar.getInstance()
                    cal.add(Calendar.DAY_OF_YEAR, -offset)
                    val k = sdf.format(cal.time)
                    dots.append(if (keys.contains(k)) "●" else "○")
                }

                HabitWidgetData(
                    habitId = chosenMeta.id,
                    currentStreak = cur,
                    longestStreak = lng,
                    label = chosenMeta.name,
                    recentDots = dots.toString(),
                    isMeasurable = chosenMeta.habitType == "measurable",
                    todayProgress = todayProg,
                    targetValue = chosenMeta.targetValue,
                    unit = chosenMeta.unit,
                    completedToday = isCompletedToday
                )
            } catch (_: Exception) {
                HabitWidgetData(
                    null, 0, 0, "MithPoint Habits", "·······", false, 0, 1, "", false
                )
            } finally {
                db?.close()
            }
        }

        private fun toggleOrIncrementHabit(context: Context, habitId: String) {
            var db: SQLiteDatabase? = null
            try {
                db = openDb(context, readOnly = false) ?: return
                var habitName = "Habit"
                var habitType = "binary"
                var targetValue = 1
                var unit = ""
                var isSystemWater = false

                db.rawQuery(
                    "SELECT name, habit_type, target_value, unit, is_system_water FROM habits WHERE id = ? LIMIT 1",
                    arrayOf(habitId)
                ).use { c ->
                    if (!c.moveToFirst()) return
                    habitName = c.getString(0)
                    habitType = c.getString(1) ?: "binary"
                    targetValue = c.getInt(2).coerceAtLeast(1)
                    unit = c.getString(3) ?: ""
                    isSystemWater = c.getInt(4) == 1
                }

                val sdf = SimpleDateFormat("yyyy-MM-dd", Locale.US)
                val todayKey = sdf.format(Calendar.getInstance().time)
                val nowSec = System.currentTimeMillis() / 1000L

                var existingId: String? = null
                var existingProgress = 0
                db.rawQuery(
                    "SELECT id, progress_value FROM habit_completions WHERE habit_id = ? AND date_key = ? LIMIT 1",
                    arrayOf(habitId, todayKey)
                ).use { c ->
                    if (c.moveToFirst()) {
                        existingId = c.getString(0)
                        existingProgress = c.getInt(1)
                    }
                }

                db.beginTransaction()
                try {
                    if (habitType == "binary") {
                        if (existingId != null) {
                            db.delete(
                                "habit_completions",
                                "id = ?",
                                arrayOf(existingId)
                            )
                            db.delete(
                                "activity_events",
                                "source_module = 'habits' AND reference_id = ?",
                                arrayOf(existingId)
                            )
                        } else {
                            val compId = UUID.randomUUID().toString()
                            val cv = ContentValues().apply {
                                put("id", compId)
                                put("habit_id", habitId)
                                put("date_key", todayKey)
                                put("completed_at", nowSec)
                                put("count", 1)
                                put("progress_value", targetValue)
                                put("note", "")
                            }
                            db.insert("habit_completions", null, cv)

                            val ev = ContentValues().apply {
                                put("id", UUID.randomUUID().toString())
                                put("event_type", "HABIT_COMPLETED")
                                put("occurred_at", nowSec)
                                put("date_key", todayKey)
                                put("source_module", "habits")
                                put("reference_id", compId)
                                put("title", habitName)
                                put("subtitle", "Completed")
                                put("metadata_json", "{\"habitId\":\"$habitId\"}")
                            }
                            db.insert("activity_events", null, ev)
                        }
                    } else {
                        val step = if (isSystemWater || unit.equals("ml", ignoreCase = true)) 250 else 1
                        val nextProgress = existingProgress + step
                        val compId = existingId ?: UUID.randomUUID().toString()
                        if (existingId != null) {
                            val cv = ContentValues().apply {
                                put("progress_value", nextProgress)
                                put("completed_at", nowSec)
                            }
                            db.update("habit_completions", cv, "id = ?", arrayOf(compId))
                        } else {
                            val cv = ContentValues().apply {
                                put("id", compId)
                                put("habit_id", habitId)
                                put("date_key", todayKey)
                                put("completed_at", nowSec)
                                put("count", 1)
                                put("progress_value", nextProgress)
                                put("note", "")
                            }
                            db.insert("habit_completions", null, cv)
                        }

                        if (nextProgress >= targetValue) {
                            var hasEvent = false
                            db.rawQuery(
                                "SELECT 1 FROM activity_events WHERE source_module = 'habits' AND reference_id = ? LIMIT 1",
                                arrayOf(compId)
                            ).use { c ->
                                hasEvent = c.moveToFirst()
                            }
                            if (!hasEvent) {
                                val ev = ContentValues().apply {
                                    put("id", UUID.randomUUID().toString())
                                    put("event_type", "HABIT_COMPLETED")
                                    put("occurred_at", nowSec)
                                    put("date_key", todayKey)
                                    put("source_module", "habits")
                                    put("reference_id", compId)
                                    put("title", habitName)
                                    put("subtitle", "$nextProgress/$targetValue $unit")
                                    put("metadata_json", "{\"habitId\":\"$habitId\"}")
                                }
                                db.insert("activity_events", null, ev)
                            }
                        }
                    }
                    db.setTransactionSuccessful()
                } finally {
                    db.endTransaction()
                }
            } catch (_: Exception) {
                // Ignore transient lock errors on background widget tap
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
