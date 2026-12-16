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

class MithPointFinanceWidgetProvider : AppWidgetProvider() {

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
        const val ACTION_REFRESH = "com.mithpoint.mithpoint.REFRESH_FINANCE_WIDGET"

        fun refreshAll(context: Context) {
            val mgr = AppWidgetManager.getInstance(context)
            val cn = ComponentName(context, MithPointFinanceWidgetProvider::class.java)
            for (id in mgr.getAppWidgetIds(cn)) {
                updateAppWidget(context, mgr, id)
            }
        }

        private fun updateAppWidget(context: Context, mgr: AppWidgetManager, appWidgetId: Int) {
            val (todaySpend, monthNet) = readFinanceSummary(context)
            val views = RemoteViews(context.packageName, R.layout.widget_finance)
            views.setTextViewText(R.id.finance_widget_today, "Today: ₹$todaySpend")
            val sign = if (monthNet >= 0) "+" else "-"
            views.setTextViewText(R.id.finance_widget_month, "Month Net: ${sign}₹${kotlin.math.abs(monthNet)}")

            val launchIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val pi = PendingIntent.getActivity(
                context,
                30000 + appWidgetId,
                launchIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.finance_widget_root, pi)
            mgr.updateAppWidget(appWidgetId, views)
        }

        private fun readFinanceSummary(context: Context): Pair<Long, Long> {
            val dbFile = listOf(
                File(context.filesDir.parentFile, "app_flutter/mithpoint.sqlite"),
                File(context.filesDir, "mithpoint.sqlite")
            ).firstOrNull { it.exists() } ?: return Pair(0L, 0L)

            var db: SQLiteDatabase? = null
            return try {
                db = SQLiteDatabase.openDatabase(dbFile.absolutePath, null, SQLiteDatabase.OPEN_READONLY)
                val todayKey = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Calendar.getInstance().time)
                val monthPrefix = todayKey.substring(0, 7)

                var todayExpMinor = 0L
                var monthIncMinor = 0L
                var monthExpMinor = 0L

                db.rawQuery(
                    "SELECT amount_minor, type, date_key FROM transactions WHERE date_key LIKE ?",
                    arrayOf("$monthPrefix%")
                ).use { c ->
                    while (c.moveToNext()) {
                        val amt = c.getLong(0)
                        val type = c.getString(1)
                        val dk = c.getString(2)
                        if (type == "expense") {
                            monthExpMinor += amt
                            if (dk == todayKey) todayExpMinor += amt
                        } else if (type == "income") {
                            monthIncMinor += amt
                        }
                    }
                }
                Pair(todayExpMinor / 100L, (monthIncMinor - monthExpMinor) / 100L)
            } catch (_: Exception) {
                Pair(0L, 0L)
            } finally {
                db?.close()
            }
        }
    }
}
