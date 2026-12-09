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
