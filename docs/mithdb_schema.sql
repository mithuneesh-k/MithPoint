-- MithDB PostgreSQL Schema (NeonDB)
-- Mirrors MithPoint Drift SQLite tables + cloud sync, Google Workspace two-way sync,
-- Google Drive attachment IDs, CRM extensions, and Daily Knowledge capture.
-- Every table includes `updated_at` and `deleted_at` (soft delete) for safe delta sync.

CREATE EXTENSION IF NOT EXISTS "pgcrypto";

-- ============================================================================
-- 1. PEOPLE & CRM
-- ============================================================================

CREATE TABLE IF NOT EXISTS contacts (
  id TEXT PRIMARY KEY,
  full_name VARCHAR(160) NOT NULL,
  nickname VARCHAR(80) NOT NULL DEFAULT '',
  photo_path TEXT,
  photo_drive_file_id TEXT,
  phones_json JSONB NOT NULL DEFAULT '[]'::jsonb,
  emails_json JSONB NOT NULL DEFAULT '[]'::jsonb,
  birthday TEXT, -- YYYY-MM-DD or MM-DD
  organisation TEXT NOT NULL DEFAULT '',
  job_title TEXT NOT NULL DEFAULT '',
  relationship_category TEXT NOT NULL DEFAULT '',
  relationship_strength TEXT NOT NULL DEFAULT '', -- strong, medium, weak
  how_we_met TEXT NOT NULL DEFAULT '',
  last_contacted TIMESTAMPTZ,
  notes TEXT NOT NULL DEFAULT '',
  source TEXT NOT NULL DEFAULT 'local', -- local, google, vcf, obsidian
  google_resource_name TEXT,
  google_etag TEXT,
  is_archived BOOLEAN NOT NULL DEFAULT FALSE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);
CREATE INDEX IF NOT EXISTS idx_contacts_google_res ON contacts (google_resource_name);
CREATE INDEX IF NOT EXISTS idx_contacts_updated_at ON contacts (updated_at);

CREATE TABLE IF NOT EXISTS contact_tags (
  id TEXT PRIMARY KEY,
  name VARCHAR(60) NOT NULL UNIQUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS contact_tag_links (
  contact_id TEXT NOT NULL REFERENCES contacts(id) ON DELETE CASCADE,
  tag_id TEXT NOT NULL REFERENCES contact_tags(id) ON DELETE CASCADE,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ,
  PRIMARY KEY (contact_id, tag_id)
);

CREATE TABLE IF NOT EXISTS contact_relationships (
  id TEXT PRIMARY KEY,
  from_contact_id TEXT NOT NULL REFERENCES contacts(id) ON DELETE CASCADE,
  to_contact_id TEXT NOT NULL REFERENCES contacts(id) ON DELETE CASCADE,
  relationship_label VARCHAR(80) NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS journal_contact_links (
  id TEXT PRIMARY KEY,
  date_key CHAR(10) NOT NULL, -- YYYY-MM-DD
  contact_id TEXT NOT NULL REFERENCES contacts(id) ON DELETE CASCADE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ,
  UNIQUE (date_key, contact_id)
);
CREATE INDEX IF NOT EXISTS idx_journal_contact_date ON journal_contact_links (date_key);

-- ============================================================================
-- 2. JOURNAL & GOOGLE DRIVE ATTACHMENTS
-- ============================================================================

CREATE TABLE IF NOT EXISTS journal_entries (
  id TEXT PRIMARY KEY,
  date_key CHAR(10) NOT NULL,
  title TEXT NOT NULL DEFAULT '',
  content_markdown TEXT NOT NULL DEFAULT '',
  highlights_json JSONB NOT NULL DEFAULT '[]'::jsonb,
  learnings_json JSONB NOT NULL DEFAULT '[]'::jsonb,
  wake_up_time_minutes INTEGER,
  sleep_time_minutes INTEGER,
  mood INTEGER,
  energy INTEGER,
  tags_json JSONB NOT NULL DEFAULT '[]'::jsonb,
  template_id TEXT,
  is_daily_reflection BOOLEAN NOT NULL DEFAULT FALSE,
  location_name TEXT NOT NULL DEFAULT '',
  weather_summary TEXT NOT NULL DEFAULT '',
  latitude DOUBLE PRECISION,
  longitude DOUBLE PRECISION,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);
CREATE INDEX IF NOT EXISTS idx_journal_entries_date_key ON journal_entries (date_key);
CREATE INDEX IF NOT EXISTS idx_journal_entries_updated_at ON journal_entries (updated_at);

CREATE TABLE IF NOT EXISTS journal_attachments (
  id TEXT PRIMARY KEY,
  entry_id TEXT NOT NULL REFERENCES journal_entries(id) ON DELETE CASCADE,
  file_path TEXT NOT NULL DEFAULT '',
  drive_file_id TEXT, -- Stored in Google Drive (15 GB free tier)
  file_name TEXT NOT NULL,
  mime_type TEXT NOT NULL DEFAULT 'application/octet-stream',
  file_size_bytes BIGINT NOT NULL DEFAULT 0,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS journal_templates (
  id TEXT PRIMARY KEY,
  name VARCHAR(100) NOT NULL,
  description TEXT NOT NULL DEFAULT '',
  title_template TEXT NOT NULL DEFAULT '',
  body_template TEXT NOT NULL DEFAULT '',
  default_mood INTEGER,
  default_tags_json JSONB NOT NULL DEFAULT '[]'::jsonb,
  is_built_in BOOLEAN NOT NULL DEFAULT FALSE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);

-- ============================================================================
-- 3. FINANCE
-- ============================================================================

CREATE TABLE IF NOT EXISTS financial_accounts (
  id TEXT PRIMARY KEY,
  name VARCHAR(100) NOT NULL,
  account_type TEXT NOT NULL DEFAULT 'bank',
  currency_code TEXT NOT NULL DEFAULT 'INR',
  currency_symbol TEXT NOT NULL DEFAULT '₹',
  initial_balance_minor BIGINT NOT NULL DEFAULT 0,
  color_hex TEXT NOT NULL DEFAULT '#2E7D32',
  icon_name TEXT NOT NULL DEFAULT 'account_balance_wallet',
  is_default BOOLEAN NOT NULL DEFAULT FALSE,
  is_archived BOOLEAN NOT NULL DEFAULT FALSE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS finance_categories (
  id TEXT PRIMARY KEY,
  name VARCHAR(80) NOT NULL,
  parent_category_id TEXT REFERENCES finance_categories(id) ON DELETE SET NULL,
  is_income BOOLEAN NOT NULL DEFAULT FALSE,
  icon_name TEXT NOT NULL DEFAULT 'category',
  color_hex TEXT NOT NULL DEFAULT '#1976D2',
  sort_order INTEGER NOT NULL DEFAULT 0,
  is_hidden BOOLEAN NOT NULL DEFAULT FALSE,
  is_built_in BOOLEAN NOT NULL DEFAULT FALSE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS savings_goals (
  id TEXT PRIMARY KEY,
  name VARCHAR(120) NOT NULL,
  target_amount_minor BIGINT NOT NULL,
  current_amount_minor BIGINT NOT NULL DEFAULT 0,
  target_date TIMESTAMPTZ,
  color_hex TEXT NOT NULL DEFAULT '#00897B',
  icon_name TEXT NOT NULL DEFAULT 'savings',
  is_completed BOOLEAN NOT NULL DEFAULT FALSE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS transactions (
  id TEXT PRIMARY KEY,
  account_id TEXT NOT NULL REFERENCES financial_accounts(id) ON DELETE CASCADE,
  category_id TEXT REFERENCES finance_categories(id) ON DELETE SET NULL,
  amount_minor BIGINT NOT NULL,
  type TEXT NOT NULL, -- expense, income, transfer
  transfer_to_account_id TEXT REFERENCES financial_accounts(id) ON DELETE SET NULL,
  title VARCHAR(160) NOT NULL,
  note TEXT NOT NULL DEFAULT '',
  payment_method TEXT NOT NULL DEFAULT 'UPI',
  occurred_at TIMESTAMPTZ NOT NULL,
  date_key CHAR(10) NOT NULL,
  recurrence_rule TEXT NOT NULL DEFAULT 'none',
  is_subscription BOOLEAN NOT NULL DEFAULT FALSE,
  next_occurrence_at TIMESTAMPTZ,
  goal_id TEXT REFERENCES savings_goals(id) ON DELETE SET NULL,
  contact_id TEXT REFERENCES contacts(id) ON DELETE SET NULL,
  loan_direction TEXT NOT NULL DEFAULT 'none',
  location_name TEXT NOT NULL DEFAULT '',
  latitude DOUBLE PRECISION,
  longitude DOUBLE PRECISION,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);
CREATE INDEX IF NOT EXISTS idx_transactions_date_key ON transactions (date_key);
CREATE INDEX IF NOT EXISTS idx_transactions_account ON transactions (account_id);
CREATE INDEX IF NOT EXISTS idx_transactions_contact ON transactions (contact_id);
CREATE INDEX IF NOT EXISTS idx_transactions_updated_at ON transactions (updated_at);

CREATE TABLE IF NOT EXISTS budgets (
  id TEXT PRIMARY KEY,
  name VARCHAR(120) NOT NULL,
  amount_minor BIGINT NOT NULL,
  period_type TEXT NOT NULL DEFAULT 'monthly',
  start_date TIMESTAMPTZ NOT NULL,
  end_date TIMESTAMPTZ NOT NULL,
  category_id TEXT REFERENCES finance_categories(id) ON DELETE CASCADE,
  color_hex TEXT NOT NULL DEFAULT '#5E35B1',
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);

-- ============================================================================
-- 4. HABITS, TASKS & FOCUS
-- ============================================================================

CREATE TABLE IF NOT EXISTS habits (
  id TEXT PRIMARY KEY,
  name VARCHAR(120) NOT NULL,
  description TEXT NOT NULL DEFAULT '',
  category_name TEXT NOT NULL DEFAULT 'General',
  schedule_type TEXT NOT NULL DEFAULT 'daily',
  schedule_days_mask INTEGER NOT NULL DEFAULT 127,
  target_per_day INTEGER NOT NULL DEFAULT 1,
  reminder_time_minutes INTEGER,
  habit_type TEXT NOT NULL DEFAULT 'binary',
  target_value INTEGER NOT NULL DEFAULT 1,
  unit TEXT NOT NULL DEFAULT '',
  is_system_water BOOLEAN NOT NULL DEFAULT FALSE,
  color_hex TEXT NOT NULL DEFAULT '#1565C0',
  icon_name TEXT NOT NULL DEFAULT 'check_circle',
  sort_order INTEGER NOT NULL DEFAULT 0,
  is_archived BOOLEAN NOT NULL DEFAULT FALSE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS habit_completions (
  id TEXT PRIMARY KEY,
  habit_id TEXT NOT NULL REFERENCES habits(id) ON DELETE CASCADE,
  date_key CHAR(10) NOT NULL,
  completed_at TIMESTAMPTZ NOT NULL,
  count INTEGER NOT NULL DEFAULT 1,
  progress_value INTEGER NOT NULL DEFAULT 1,
  note TEXT NOT NULL DEFAULT '',
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ,
  UNIQUE (habit_id, date_key)
);
CREATE INDEX IF NOT EXISTS idx_habit_completions_date_key ON habit_completions (date_key);

CREATE TABLE IF NOT EXISTS tasks (
  id TEXT PRIMARY KEY,
  title VARCHAR(200) NOT NULL,
  description TEXT NOT NULL DEFAULT '',
  category_name TEXT NOT NULL DEFAULT 'Personal',
  is_completed BOOLEAN NOT NULL DEFAULT FALSE,
  completed_at TIMESTAMPTZ,
  completed_date_key TEXT,
  due_date TIMESTAMPTZ,
  due_date_key TEXT,
  priority INTEGER NOT NULL DEFAULT 1,
  google_task_id TEXT,
  google_task_list_id TEXT DEFAULT '@default',
  google_etag TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);
CREATE INDEX IF NOT EXISTS idx_tasks_due_date_key ON tasks (due_date_key);
CREATE INDEX IF NOT EXISTS idx_tasks_google_id ON tasks (google_task_id);

CREATE TABLE IF NOT EXISTS life_categories (
  id TEXT PRIMARY KEY,
  name VARCHAR(80) NOT NULL,
  icon_name TEXT NOT NULL DEFAULT 'category',
  color_hex TEXT NOT NULL DEFAULT '#1565C0',
  sort_order INTEGER NOT NULL DEFAULT 0,
  linked_finance_category_id TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS focus_sessions (
  id TEXT PRIMARY KEY,
  session_type TEXT NOT NULL,
  label TEXT NOT NULL DEFAULT 'Focus Session',
  category_name TEXT NOT NULL DEFAULT '',
  task_id TEXT REFERENCES tasks(id) ON DELETE SET NULL,
  planned_duration_seconds INTEGER NOT NULL DEFAULT 1500,
  actual_duration_seconds INTEGER NOT NULL,
  started_at TIMESTAMPTZ NOT NULL,
  ended_at TIMESTAMPTZ NOT NULL,
  date_key CHAR(10) NOT NULL,
  status TEXT NOT NULL DEFAULT 'completed',
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);
CREATE INDEX IF NOT EXISTS idx_focus_sessions_date_key ON focus_sessions (date_key);

-- ============================================================================
-- 5. CALENDAR (TWO-WAY GOOGLE SYNC)
-- ============================================================================

CREATE TABLE IF NOT EXISTS calendar_events (
  id TEXT PRIMARY KEY,
  google_event_id TEXT UNIQUE, -- Nullable for offline-created events before push
  calendar_id TEXT NOT NULL DEFAULT 'primary',
  google_etag TEXT,
  title TEXT NOT NULL,
  description TEXT NOT NULL DEFAULT '',
  location TEXT NOT NULL DEFAULT '',
  start_time TIMESTAMPTZ NOT NULL,
  end_time TIMESTAMPTZ NOT NULL,
  is_all_day BOOLEAN NOT NULL DEFAULT FALSE,
  date_key CHAR(10) NOT NULL,
  has_reminder BOOLEAN NOT NULL DEFAULT FALSE,
  reminder_minutes INTEGER,
  html_link TEXT,
  attendees_json JSONB NOT NULL DEFAULT '[]'::jsonb,
  synced_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);
CREATE INDEX IF NOT EXISTS idx_calendar_events_date_key ON calendar_events (date_key);

-- ============================================================================
-- 6. LEARNINGS & DAILY KNOWLEDGE CAPTURE
-- ============================================================================

CREATE TABLE IF NOT EXISTS learning_resources (
  id TEXT PRIMARY KEY,
  url TEXT NOT NULL DEFAULT '',
  normalized_url TEXT NOT NULL DEFAULT '',
  title TEXT NOT NULL DEFAULT '',
  notes TEXT NOT NULL DEFAULT '',
  raw_capture_text TEXT NOT NULL DEFAULT '', -- Original voice/text dump
  takeaway TEXT NOT NULL DEFAULT '',
  source_type TEXT NOT NULL DEFAULT 'general', -- voice_note, keep_share, youtube, book, college, person, general
  category TEXT NOT NULL DEFAULT 'General',
  tags_json JSONB NOT NULL DEFAULT '[]'::jsonb,
  contact_id TEXT REFERENCES contacts(id) ON DELETE SET NULL, -- Auto-parsed person
  thumbnail_url TEXT,
  source_domain TEXT NOT NULL DEFAULT '',
  date_key CHAR(10) NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);
CREATE INDEX IF NOT EXISTS idx_learning_resources_date ON learning_resources (date_key);
CREATE INDEX IF NOT EXISTS idx_learning_resources_contact ON learning_resources (contact_id);

-- ============================================================================
-- 7. LIFESTYLE (FOOD & CLOTHING)
-- ============================================================================

CREATE TABLE IF NOT EXISTS food_presets (
  id TEXT PRIMARY KEY,
  name VARCHAR(100) NOT NULL,
  meal_category TEXT NOT NULL DEFAULT 'breakfast',
  default_portion TEXT NOT NULL DEFAULT '',
  sort_order INTEGER NOT NULL DEFAULT 0,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS daily_food_logs (
  id TEXT PRIMARY KEY,
  date_key CHAR(10) NOT NULL,
  meal_category TEXT NOT NULL,
  food_preset_id TEXT REFERENCES food_presets(id) ON DELETE SET NULL,
  food_name TEXT NOT NULL,
  quantity_note TEXT NOT NULL DEFAULT '',
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);
CREATE INDEX IF NOT EXISTS idx_daily_food_logs_date_key ON daily_food_logs (date_key);

CREATE TABLE IF NOT EXISTS clothing_items (
  id TEXT PRIMARY KEY,
  name VARCHAR(100) NOT NULL,
  collection TEXT NOT NULL,
  sub_category TEXT NOT NULL DEFAULT 'Other',
  color_name TEXT NOT NULL DEFAULT '',
  description TEXT NOT NULL DEFAULT '',
  image_path TEXT,
  image_drive_file_id TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS daily_clothing_logs (
  id TEXT PRIMARY KEY,
  date_key CHAR(10) NOT NULL,
  clothing_item_id TEXT NOT NULL REFERENCES clothing_items(id) ON DELETE CASCADE,
  collection TEXT NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ,
  UNIQUE (date_key, clothing_item_id)
);
CREATE INDEX IF NOT EXISTS idx_daily_clothing_logs_date_key ON daily_clothing_logs (date_key);

-- ============================================================================
-- 8. ACTIVITY EVENTS & SYNC STATE
-- ============================================================================

CREATE TABLE IF NOT EXISTS activity_events (
  id TEXT PRIMARY KEY,
  event_type TEXT NOT NULL,
  occurred_at TIMESTAMPTZ NOT NULL,
  date_key CHAR(10) NOT NULL,
  source_module TEXT NOT NULL,
  reference_id TEXT NOT NULL,
  dedupe_key TEXT NOT NULL UNIQUE,
  metadata_json JSONB NOT NULL DEFAULT '{}'::jsonb,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);
CREATE INDEX IF NOT EXISTS idx_activity_events_date_key ON activity_events (date_key);
CREATE INDEX IF NOT EXISTS idx_activity_events_occurred_at ON activity_events (occurred_at);

CREATE TABLE IF NOT EXISTS sync_state (
  key TEXT PRIMARY KEY,
  value TEXT NOT NULL DEFAULT '',
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
