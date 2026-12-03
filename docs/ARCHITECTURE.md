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
