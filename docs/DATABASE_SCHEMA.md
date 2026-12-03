# MithPoint Database Schema

MithPoint uses **Drift** over **SQLite** with `PRAGMA foreign_keys = ON;` enforced on every open.

## Tables

### 1. Finance (`lib/core/database/tables/finance_tables.dart`)
- **`financial_accounts`**: `id` (PK), `name`, `account_type`, `currency_code` (default `INR`), `currency_symbol` (default `₹`), `initial_balance_minor`, `color_hex`, `icon_name`, `is_default`, `created_at`, `updated_at`.
- **`finance_categories`**: `id` (PK), `name`, `parent_category_id` (nullable self-FK `ON DELETE SET NULL`), `is_income`, `icon_name`, `color_hex`, `sort_order`, `created_at`.
- **`savings_goals`**: `id` (PK), `name`, `target_amount_minor`, `current_amount_minor`, `target_date`, `color_hex`, `icon_name`, `is_completed`, `created_at`.
- **`transactions`**: `id` (PK), `account_id` (FK -> `financial_accounts.id` `CASCADE`), `category_id` (FK -> `finance_categories.id` `SET NULL`), `amount_minor`, `type` (`expense` | `income` | `transfer`), `transfer_to_account_id` (FK -> `financial_accounts.id` `SET NULL`), `title`, `note`, `occurred_at`, `date_key` (indexed), `recurrence_rule`, `is_subscription`, `next_occurrence_at`, `goal_id` (FK -> `savings_goals.id` `SET NULL`), `created_at`, `updated_at`.
- **`budgets`**: `id` (PK), `name`, `amount_minor`, `period_type`, `start_date`, `end_date`, `category_id` (FK -> `finance_categories.id` `CASCADE`), `color_hex`, `created_at`.

### 2. Habits & Tasks (`lib/core/database/tables/habits_tables.dart`)
- **`habits`**: `id` (PK), `name`, `description`, `category_name`, `schedule_type`, `schedule_days_mask`, `target_per_day`, `reminder_time_minutes`, `color_hex`, `icon_name`, `is_archived`, `created_at`, `updated_at`.
- **`habit_completions`**: `id` (PK), `habit_id` (FK -> `habits.id` `CASCADE`), `date_key` (indexed), `completed_at`, `count`, `note`. Unique index on `(habit_id, date_key)`.
- **`tasks`**: `id` (PK), `title`, `description`, `category_name`, `is_completed`, `completed_at`, `completed_date_key`, `due_date`, `due_date_key` (indexed), `priority`, `created_at`, `updated_at`.

### 3. Journal (`lib/core/database/tables/journal_tables.dart`)
- **`journal_entries`**: `id` (PK), `date_key` (indexed), `title`, `content_markdown`, `mood` (1..10), `energy` (1..5), `tags_json`, `template_id`, `is_daily_reflection`, `created_at`, `updated_at`.
- **`journal_attachments`**: `id` (PK), `entry_id` (FK -> `journal_entries.id` `CASCADE`), `file_path`, `file_name`, `mime_type`, `file_size_bytes`, `created_at`.
- **`journal_templates`**: `id` (PK), `name`, `description`, `title_template`, `body_template`, `default_mood`, `default_tags_json`, `is_built_in`, `created_at`.

### 4. Focus (`lib/core/database/tables/focus_tables.dart`)
- **`focus_sessions`**: `id` (PK), `session_type`, `label`, `task_id` (FK -> `tasks.id` `SET NULL`), `planned_duration_seconds`, `actual_duration_seconds`, `started_at`, `ended_at`, `date_key` (indexed), `status`, `created_at`.

### 5. Google Calendar Cache (`lib/core/database/tables/calendar_tables.dart`)
- **`calendar_events`**: `id` (PK), `google_event_id` (unique index), `calendar_id`, `title`, `description`, `location`, `start_time`, `end_time`, `is_all_day`, `date_key` (indexed), `has_reminder`, `reminder_minutes`, `html_link`, `synced_at`.

### 6. Shared Activity Timeline (`lib/core/database/tables/activity_tables.dart`)
- **`activity_events`**: `id` (PK), `event_type`, `occurred_at` (indexed), `date_key` (indexed), `source_module`, `reference_id`, `dedupe_key` (unique index), `metadata_json`, `created_at`.

### 7. Food & Clothing (`lib/core/database/tables/lifestyle_tables.dart`)
- **`food_presets`**: `id` (PK), `name`, `meal_category` (`breakfast` | `lunch` | `dinner` | `snacks`), `default_portion`, `sort_order`, `created_at`.
- **`daily_food_logs`**: `id` (PK), `date_key` (indexed), `meal_category`, `food_preset_id` (FK -> `food_presets.id` `SET NULL`), `food_name`, `quantity_note`, `created_at`.
- **`clothing_items`**: `id` (PK), `name`, `collection` (`tops` | `bottoms`), `sub_category`, `color_name`, `description`, `image_path`, `created_at`.
- **`daily_clothing_logs`**: `id` (PK), `date_key` (indexed), `clothing_item_id` (FK -> `clothing_items.id` `CASCADE`), `collection`, `created_at`. Unique index on `(date_key, clothing_item_id)`.

### Schema v2 Notes
- **Single Daily Journal Entry**: `journal_entries` stores one structured entry per `dateKey` with `content_markdown` (Today paragraph), `highlights_json`, `learnings_json`, `wake_up_time_minutes`, `sleep_time_minutes`, `mood` (1–10), and `energy` (1–10).
- **Water & Habits Single Source of Truth**: `habit_water_target` (`habits.is_system_water = true`, default `3000 ml`) stores daily water intake in `habit_completions.progress_value`. Both Daily Journal Water tracking and the Habits screen read/write this exact row.
