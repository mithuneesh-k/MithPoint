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

### Steps

```powershell
# 1. Install dependencies
flutter pub get

# 2. Generate Drift database code (if modifying tables)
dart run build_runner build --delete-conflicting-outputs

# 3. Run static analysis & tests
flutter analyze
flutter test

# 4. Build release APK
flutter build apk --release
```

The output APK is generated at `build/app/outputs/flutter-apk/app-release.apk`.

---

## Documentation

- [Architecture Documentation](docs/ARCHITECTURE.md)
- [Database Schema](docs/DATABASE_SCHEMA.md)
- [Google Calendar API Setup](docs/GOOGLE_CALENDAR_SETUP.md)
- [Licenses & Attribution](LICENSES_AND_ATTRIBUTION.md)

---

## Known Limitations

- **Google Calendar OAuth**: Requires your own Google Cloud Console Android OAuth 2.0 Client ID (bound to package `com.mithpoint.mithpoint` and your signing SHA-1) before Google Sign-In will succeed. Without it, MithPoint operates offline and surfaces a clear configuration message on sync.
- **Release Signing**: The provided release APK is signed with the standard Android debug keystore unless configured with a production `key.properties` keystore.
- **Device Verification**: Automated unit and cross-module integration tests were run against an in-memory SQLite database; physical Android device/emulator UI testing was not executed in this environment.
