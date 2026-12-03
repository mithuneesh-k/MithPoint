# MithPoint

**Everything about your day, connected in one place.**

MithPoint is an offline-first, Material You Android personal management system built with Flutter, Riverpod, and Drift (SQLite). It unifies **Finance**, **Habits & Tasks**, **Daily Journal**, **Focus & Time Management**, and **Google Calendar** through a single shared activity-event architecture.

---

## Features

- **Finance (`Module A`)**: Multiple accounts, income/expense/transfers, custom categories & subcategories, weekly/monthly/yearly/custom budgets, recurring transactions & subscriptions, savings goals, interactive charts, search/filtering, and CSV export/import.
- **Habits & Tasks (`Module B`)**: Strictly separated Habit tracking (daily/weekly/custom schedules, streaks, 7-day & stats charts, reminders) and Task management (categories, priorities, optional deadlines).
- **Daily Journal (`Module C`)**: Auto-generated daily journal pages with **Personal Writing** (rich-text/Markdown formatting, mood 1–10, energy 1–5, tags, photos & attachments, templates) and **Automatically Collected Activity** from all other modules (with per-module disable toggles). Export to Markdown, PDF, and Plain Text.
- **Focus & Time Management (`Module D`)**: Pomodoro, short/long breaks, custom countdown, and stopwatch with persisted background timer state, Android completion notifications, optional task linking, and daily/weekly/monthly reports.
- **Google Calendar (`Module E`, Optional)**: OAuth 2.0 read-only sync via `google_sign_in` + Google Calendar API v3, agenda/week/month views, and deduplicated timeline/journal integration. Works 100% offline without a Google account.
- **Home, Global Search, Reports, Security & Backups**: Unified daily overview (customizable sections), cross-module search, cross-module reports, optional PIN + biometric app lock, and validated offline ZIP backup/restore.

---

## Installation (APK)

1. Copy `MithPoint.apk` (or `build/app/outputs/flutter-apk/app-release.apk`) to your Android device (Android 7.0 / API 24+).
2. Enable **Install unknown apps** for your file manager if prompted.
3. Install and launch **MithPoint**.

---

## Build Instructions

### Prerequisites

- Flutter SDK (`3.50.x` / Dart `3.14.x` or compatible)
- Android SDK (API 24+ minSdk, compileSdk per Flutter template)
- Java 17 (e.g. Android Studio JBR)

