package com.mithpoint.mithpoint

import android.app.Activity
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.database.sqlite.SQLiteDatabase
import android.graphics.Color
import android.os.Bundle
import android.view.Gravity
import android.view.ViewGroup
import android.widget.ArrayAdapter
import android.widget.Button
import android.widget.LinearLayout
import android.widget.ListView
import android.widget.TextView
import java.io.File

class HabitWidgetConfigActivity : Activity() {
    private var appWidgetId = AppWidgetManager.INVALID_APPWIDGET_ID

    private data class HabitChoice(
        val id: String,
        val name: String,
        val subtitle: String
    )

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setResult(RESULT_CANCELED)

        appWidgetId = intent?.extras?.getInt(
            AppWidgetManager.EXTRA_APPWIDGET_ID,
            AppWidgetManager.INVALID_APPWIDGET_ID
        ) ?: AppWidgetManager.INVALID_APPWIDGET_ID

        if (appWidgetId == AppWidgetManager.INVALID_APPWIDGET_ID) {
            finish()
            return
        }

        val habits = loadActiveHabits()

        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(Color.WHITE)
            setPadding(40, 36, 40, 28)
            layoutParams = ViewGroup.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT
            )
        }

        val title = TextView(this).apply {
            text = "Choose Habit for Widget"
            textSize = 19f
            setTextColor(Color.parseColor("#1565C0"))
            setPadding(0, 0, 0, 8)
        }
        root.addView(title)

        val subtitle = TextView(this).apply {
            text = "Each widget tracks its selected habit independently."
            textSize = 13f
            setTextColor(Color.parseColor("#546E7A"))
            setPadding(0, 0, 0, 20)
        }
        root.addView(subtitle)

        if (habits.isEmpty()) {
            val empty = TextView(this).apply {
                text = "No active habits found yet. Open MithPoint and add a habit first."
                textSize = 14f
                setTextColor(Color.parseColor("#334155"))
                setPadding(0, 12, 0, 24)
            }
            root.addView(empty)

            val cancelBtn = Button(this).apply {
                text = "Close"
                setOnClickListener { finish() }
            }
            root.addView(cancelBtn)
        } else {
            val labels = habits.map { "${it.name}\n${it.subtitle}" }
            val listView = ListView(this).apply {
                adapter = ArrayAdapter(
                    this@HabitWidgetConfigActivity,
                    android.R.layout.simple_list_item_1,
                    labels
                )
                setOnItemClickListener { _, _, position, _ ->
                    val chosen = habits[position]
                    val prefs = getSharedPreferences(
                        MithPointStreakWidgetProvider.PREFS_NAME,
                        Context.MODE_PRIVATE
                    )
                    prefs.edit()
                        .putString(
                            MithPointStreakWidgetProvider.prefKey(appWidgetId),
                            chosen.id
                        )
                        .apply()

                    val mgr = AppWidgetManager.getInstance(this@HabitWidgetConfigActivity)
                    MithPointStreakWidgetProvider.updateAppWidget(
                        this@HabitWidgetConfigActivity,
                        mgr,
                        appWidgetId,
                        mgr.getAppWidgetOptions(appWidgetId)
                    )

                    val resultValue = Intent().apply {
                        putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId)
                    }
                    setResult(RESULT_OK, resultValue)
                    finish()
                }
            }
            val listLp = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                0,
                1f
            )
            root.addView(listView, listLp)

            val cancelBtn = Button(this).apply {
                text = "Cancel"
                gravity = Gravity.CENTER
                setOnClickListener { finish() }
            }
            root.addView(cancelBtn)
        }

        setContentView(root)
    }

    private fun loadActiveHabits(): List<HabitChoice> {
        val dbCandidates = listOf(
            File(filesDir.parentFile, "app_flutter/mithpoint.sqlite"),
            File(filesDir, "mithpoint.sqlite")
        )
        val dbFile = dbCandidates.firstOrNull { it.exists() } ?: return emptyList()
        var db: SQLiteDatabase? = null
        val list = mutableListOf<HabitChoice>()
        return try {
            db = SQLiteDatabase.openDatabase(
                dbFile.absolutePath,
                null,
                SQLiteDatabase.OPEN_READONLY
            )
            db.rawQuery(
                "SELECT id, name, habit_type, target_value, unit FROM habits WHERE is_archived = 0 ORDER BY name ASC",
                null
            ).use { c ->
                while (c.moveToNext()) {
                    val id = c.getString(0)
                    val name = c.getString(1)
                    val hType = c.getString(2) ?: "binary"
                    val target = c.getInt(3)
                    val unit = c.getString(4) ?: ""
                    val sub = if (hType == "measurable") {
                        "Target: $target ${unit.ifBlank { "units" }}"
                    } else {
                        "Daily check habit"
                    }
                    list.add(HabitChoice(id, name, sub))
                }
            }
            list
        } catch (_: Exception) {
            emptyList()
        } finally {
            db?.close()
        }
    }
}
