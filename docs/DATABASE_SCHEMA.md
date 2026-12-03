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
