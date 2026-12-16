# MithPoint Architecture

## Design Philosophy

MithPoint is built as a **single unified application** with a shared local-first SQLite database (Drift) and a central **Activity Event System** (`activity_events` table + `ActivityRepository`). Modules never duplicate each other's domain records; instead, they emit typed, deduplicated activity events referencing the original record ID.

## Directory Structure

```text
lib/
  main.dart                          # App bootstrap, SharedPreferences, TimezoneService (Asia/Kolkata), NotificationService
  app/
    app.dart                         # DynamicColorBuilder (Material You), ThemeMode, AppLock gate
    theme/mithpoint_theme.dart       # Material 3 Expressive surface hierarchy, rounded shapes, seed palette
    navigation/app_shell.dart        # 5-tab NavigationBar (Home, Finance, Habits, Journal, More)
  core/
    database/
      app_database.dart              # Central Drift database, foreign keys, migrations, default seeds
      tables/                        # Finance, Habits/Tasks, Journal, Focus, Calendar, Activity tables
    events/
      activity_event_model.dart      # ActivityEventType enum & HydratedActivityEvent model
      activity_repository.dart       # Deduplicated event recording, live hydration, global search
    providers/                       # Riverpod providers for core services & module repositories
    services/                        # TimezoneService, NotificationService, SecurityService, BackupService, PreferencesService
    widgets/                         # Shared EmptyState, SectionHeader, ActivityTile
  features/
    home/                            # Central daily overview + unified timeline
    finance/                         # Accounts, categories, transactions, budgets, goals, CSV
    habits/                          # Habits (streaks/schedules) + separate Tasks (deadlines/priority)
    journal/                         # Personal writing + auto-collected daily activity + PDF/MD/TXT export
    focus/                           # Pomodoro/timer/stopwatch + persisted background state + reports
    calendar/                        # Optional Google Calendar OAuth 2.0 + offline cache
    reports/                         # Cross-module analytics
    search/                          # Global search across all modules
    more/                            # Navigation hub & Settings
```

## Shared Activity Event Flow

1. A user performs an action in any module (e.g., adds a ₹150 expense, checks off a habit, completes a 45-minute focus session, or syncs a Google Calendar event).
2. Inside the same Drift `db.transaction(...)`, the module repository:
   - Writes the domain record to its own table (`transactions`, `habit_completions`, `tasks`, `focus_sessions`, `calendar_events`, `journal_entries`).
   - Calls `ActivityRepository.recordEvent(...)` with `dedupeKey = "<EVENT_TYPE>:<referenceId>"`.
3. `ActivityRepository.watchDailyTimeline(dateKey)` watches `activity_events` for that day and **hydrates** each event by batch-fetching from the original domain tables—ensuring edits or deletions immediately reflect without stale or duplicated data.
4. The **Daily Journal** reads the same stream (excluding `journal` and any user-disabled modules) to render its **Automatically Collected Activity** section separately from **Personal Writing**.

## Background Timer Reliability

`FocusTimerController` persists `startedAtUtc`, `targetEndAtUtc`, `remainingSeconds`, `mode`, `label`, and `taskId` in `SharedPreferences` and schedules an exact Android notification via `NotificationService.scheduleFocusCompletion`. If the user locks the screen, switches apps, or restarts MithPoint, `_restoreState()` recomputes remaining/elapsed time from wall-clock UTC timestamps and automatically logs completed sessions.
