import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'tables/activity_tables.dart';
import 'tables/calendar_tables.dart';
import 'tables/crm_tables.dart';
import 'tables/finance_tables.dart';
import 'tables/focus_tables.dart';
import 'tables/habits_tables.dart';
import 'tables/health_tables.dart';
import 'tables/journal_tables.dart';
import 'tables/learning_tables.dart';
import 'tables/lifestyle_tables.dart';
import 'tables/mithos_tables.dart';
import 'tables/sync_tables.dart';
import 'tables/two_pillar_tables.dart';

part 'app_database.g.dart';

class _DbWriteNotifier {
  bool suppress = false;
  void Function()? onWrite;
}

class _SyncNotifyingExecutor extends QueryExecutor {
  _SyncNotifyingExecutor(this._inner, this._notifier);
  final QueryExecutor _inner;
  final _DbWriteNotifier _notifier;

  void _notify() {
    if (!_notifier.suppress) {
      _notifier.onWrite?.call();
    }
  }

  @override
  SqlDialect get dialect => _inner.dialect;

  @override
  Future<bool> ensureOpen(QueryExecutorUser user) => _inner.ensureOpen(user);

  @override
  TransactionExecutor beginTransaction() => _inner.beginTransaction();

  @override
  QueryExecutor beginExclusive() => _inner.beginExclusive();

  @override
  Future<void> runBatched(BatchedStatements statements) async {
    await _inner.runBatched(statements);
    _notify();
  }

  @override
  Future<void> runCustom(String statement, [List<Object?>? args]) async {
    await _inner.runCustom(statement, args);
    final upper = statement.trimLeft().toUpperCase();
    if (upper.startsWith('INSERT') ||
        upper.startsWith('UPDATE') ||
        upper.startsWith('DELETE')) {
      _notify();
    }
  }

  @override
  Future<int> runDelete(String statement, List<Object?> args) async {
    final res = await _inner.runDelete(statement, args);
    if (res > 0) _notify();
    return res;
  }

  @override
  Future<int> runInsert(String statement, List<Object?> args) async {
    final res = await _inner.runInsert(statement, args);
    _notify();
    return res;
  }

  @override
  Future<List<Map<String, Object?>>> runSelect(
      String statement, List<Object?> args) =>
      _inner.runSelect(statement, args);

  @override
  Future<int> runUpdate(String statement, List<Object?> args) async {
    final res = await _inner.runUpdate(statement, args);
    if (res > 0) _notify();
    return res;
  }

  @override
  Future<void> close() => _inner.close();
}

@DriftDatabase(
  tables: [
    FinancialAccounts,
    FinanceCategories,
    SavingsGoals,
    Transactions,
    Budgets,
    Habits,
    HabitCompletions,
    HabitScorecard,
    Places,
    Tasks,
    LifeCategories,
    JournalEntries,
    JournalAttachments,
    JournalTemplates,
    FocusSessions,
    CalendarEvents,
    ActivityEvents,
    FoodPresets,
    DailyFoodLogs,
    ClothingItems,
    DailyClothingLogs,
    Contacts,
    ContactTags,
    ContactTagLinks,
    ContactRelationships,
    JournalContactLinks,
    LearningResources,
    KnowledgeCategories,
    LibraryItems,
    MithquestItems,
    SyncOutbox,
    JournalRevisions,
    PersonInteractions,
    PersonFollowups,
    KnowledgeNotes,
    LearningSources,
    LibraryCollections,
    LibraryCollectionItems,
    AppTags,
    EntityTags,
    HealthIssues,
    FitnessPlans,
    HealthRecords,
    Goals,
    GoalMilestones,
    GoalRelationships,
    LifeVersions,
    TasteHistory,
    TravelHistory,
    LifeMemories,
    Reviews,
    AutomationRules,
    EntityLinks,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase._internal(QueryExecutor executor, this._notifier)
      : super(executor);

  factory AppDatabase([QueryExecutor? executor]) {
    final notifier = _DbWriteNotifier();
    return AppDatabase._internal(
      _SyncNotifyingExecutor(executor ?? _openConnection(), notifier),
      notifier,
    );
  }

  final _DbWriteNotifier _notifier;

  set onLocalWrite(void Function()? cb) => _notifier.onWrite = cb;
  bool get suppressWriteNotifications => _notifier.suppress;
  set suppressWriteNotifications(bool v) => _notifier.suppress = v;

  @override
  int get schemaVersion => 23;

  @override
  MigrationStrategy get migration {
    return MigrationStrategy(
      onCreate: (Migrator m) async {
        await m.createAll();
        await _seedDefaults();
      },
      onUpgrade: (Migrator m, int from, int to) async {
        if (from < 2) {
          await m.addColumn(financeCategories, financeCategories.isHidden);
          await m.addColumn(financeCategories, financeCategories.isBuiltIn);
          await m.addColumn(transactions, transactions.paymentMethod);

          await m.addColumn(habits, habits.habitType);
          await m.addColumn(habits, habits.targetValue);
          await m.addColumn(habits, habits.unit);
          await m.addColumn(habits, habits.isSystemWater);
          await m.addColumn(habitCompletions, habitCompletions.progressValue);

          await m.addColumn(journalEntries, journalEntries.highlightsJson);
          await m.addColumn(journalEntries, journalEntries.learningsJson);
          await m.addColumn(journalEntries, journalEntries.wakeUpTimeMinutes);
          await m.addColumn(journalEntries, journalEntries.sleepTimeMinutes);

          await m.createTable(foodPresets);
          await m.createTable(dailyFoodLogs);
          await m.createTable(clothingItems);
          await m.createTable(dailyClothingLogs);

          await _seedV2Defaults();
        }
        if (from < 3) {
          await m.createTable(contacts);
          await m.createTable(contactTags);
          await m.createTable(contactTagLinks);
          await m.createTable(contactRelationships);
          await m.createTable(journalContactLinks);
          await m.createTable(learningResources);

          await m.addColumn(financialAccounts, financialAccounts.isArchived);
          await m.addColumn(transactions, transactions.contactId);
          await m.addColumn(transactions, transactions.loanDirection);
          await m.addColumn(calendarEvents, calendarEvents.attendeesJson);
        }
        if (from < 4) {
          await m.addColumn(journalEntries, journalEntries.locationName);
          await m.addColumn(journalEntries, journalEntries.weatherSummary);
          await m.addColumn(journalEntries, journalEntries.latitude);
          await m.addColumn(journalEntries, journalEntries.longitude);
          await m.addColumn(transactions, transactions.locationName);
          await m.addColumn(transactions, transactions.latitude);
          await m.addColumn(transactions, transactions.longitude);
        }
        if (from < 5) {
          await m.addColumn(habits, habits.sortOrder);
          await m.addColumn(focusSessions, focusSessions.categoryName);
          await m.createTable(lifeCategories);
          await seedDefaultLifeCategories();
        }
        if (from < 6) {
          await m.addColumn(contacts, contacts.nickname);
          await m.addColumn(contacts, contacts.photoDriveFileId);
          await m.addColumn(contacts, contacts.relationshipStrength);
          await m.addColumn(contacts, contacts.howWeMet);
          await m.addColumn(contacts, contacts.lastContacted);

          await m.addColumn(journalAttachments, journalAttachments.driveFileId);

          await m.addColumn(learningResources, learningResources.rawCaptureText);
          await m.addColumn(learningResources, learningResources.takeaway);
          await m.addColumn(learningResources, learningResources.sourceType);
          await m.addColumn(learningResources, learningResources.contactId);

          await m.addColumn(tasks, tasks.googleTaskId);
          await m.addColumn(tasks, tasks.googleTaskListId);
          await m.addColumn(tasks, tasks.googleEtag);

          await m.addColumn(clothingItems, clothingItems.imageDriveFileId);

          // Recreate calendar_events so google_event_id becomes nullable and new columns are added.
          await m.alterTable(TableMigration(calendarEvents));

          // Add updated_at safely to tables that previously lacked it.
          const tablesWithCreatedAt = [
            'contact_tags',
            'contact_relationships',
            'journal_contact_links',
            'journal_attachments',
            'journal_templates',
            'finance_categories',
            'savings_goals',
            'budgets',
            'focus_sessions',
            'food_presets',
            'daily_food_logs',
            'clothing_items',
            'daily_clothing_logs',
            'activity_events',
          ];
          for (final t in tablesWithCreatedAt) {
            await customStatement(
              'ALTER TABLE $t ADD COLUMN updated_at INTEGER NOT NULL DEFAULT 0',
            );
            await customStatement(
              'UPDATE $t SET updated_at = COALESCE(created_at, unixepoch())',
            );
          }

          await customStatement(
            'ALTER TABLE contact_tag_links ADD COLUMN updated_at INTEGER NOT NULL DEFAULT 0',
          );
          await customStatement(
            'UPDATE contact_tag_links SET updated_at = unixepoch()',
          );

          await customStatement(
            'ALTER TABLE habit_completions ADD COLUMN updated_at INTEGER NOT NULL DEFAULT 0',
          );
          await customStatement(
            'UPDATE habit_completions SET updated_at = COALESCE(completed_at, unixepoch())',
          );
        }
        if (from < 7) {
          await m.addColumn(contacts, contacts.socialLinksJson);
          await m.addColumn(contacts, contacts.firstMet);
          await m.addColumn(contacts, contacts.interests);
          await m.addColumn(contacts, contacts.career);

          await m.createTable(knowledgeCategories);
          await m.createTable(libraryItems);
          await m.createTable(mithquestItems);
          await _seedMithOsPresets();
        }
        if (from < 8) {
          await m.addColumn(contacts, contacts.addressesJson);
        }
        if (from < 9) {
          await m.createTable(syncOutbox);
          await m.createTable(journalRevisions);
          await m.createTable(personInteractions);
          await m.createTable(personFollowups);
          await m.createTable(knowledgeNotes);
          await m.createTable(learningSources);
          await m.createTable(libraryCollections);
          await m.createTable(libraryCollectionItems);
          await m.createTable(appTags);
          await m.createTable(entityTags);
        }
        if (from < 10) {
          await m.addColumn(contacts, contacts.firstName);
          await m.addColumn(contacts, contacts.lastName);
          await m.addColumn(contacts, contacts.phoneticName);
          await m.addColumn(contacts, contacts.nicknamesJson);
          await m.addColumn(contacts, contacts.gender);
          await m.addColumn(contacts, contacts.nationality);
          await m.addColumn(contacts, contacts.language);
          await m.addColumn(contacts, contacts.importantDatesJson);
          await m.addColumn(contacts, contacts.strengths);
          await m.addColumn(contacts, contacts.weaknesses);
          await m.addColumn(contacts, contacts.valuesText);
          await m.addColumn(contacts, contacts.goals);
          await m.addColumn(contacts, contacts.favoriteTopics);
          await m.addColumn(contacts, contacts.dislikes);
          await m.addColumn(contacts, contacts.funFacts);
        }
        if (from < 11) {
          await seedDefaultFinanceCategories();
          await seedDefaultLifeCategories();
        }
        if (from < 12) {
          await m.addColumn(contacts, contacts.school);
          await m.addColumn(contacts, contacts.college);
          await m.addColumn(contacts, contacts.customFieldsJson);
          await delete(calendarEvents).go();
          await seedJournalFoodAndClothingPresets();
        }
        if (from < 13) {
          await delete(lifeCategories).go();
          await delete(financeCategories).go();
          await seedDefaultLifeCategories();
          await seedDefaultFinanceCategories();
        }
        if (from < 14) {
          await m.addColumn(foodPresets, foodPresets.healthImpact);
          await m.addColumn(foodPresets, foodPresets.calories);
          await m.addColumn(foodPresets, foodPresets.proteinG);
          await m.addColumn(foodPresets, foodPresets.healthNote);
          await m.addColumn(dailyFoodLogs, dailyFoodLogs.healthImpact);
          await m.addColumn(dailyFoodLogs, dailyFoodLogs.calories);
          await m.addColumn(dailyFoodLogs, dailyFoodLogs.proteinG);
          await m.addColumn(dailyFoodLogs, dailyFoodLogs.healthNote);
          await m.createTable(healthIssues);
          await m.createTable(fitnessPlans);
          await m.createTable(healthRecords);
          await m.createTable(goals);
          await m.createTable(goalMilestones);
          await m.createTable(goalRelationships);
          await m.createTable(lifeVersions);
          await m.createTable(tasteHistory);
          await m.createTable(travelHistory);
          await m.createTable(lifeMemories);
          await m.createTable(reviews);
        }
        if (from < 15) {
          await _addColIfMissing('library_items', 'cover_url', "TEXT NOT NULL DEFAULT ''");
          await _addColIfMissing('library_items', 'pdf_url', "TEXT NOT NULL DEFAULT ''");
          await _addColIfMissing('library_items', 'synopsis', "TEXT NOT NULL DEFAULT ''");
          await _addColIfMissing('library_items', 'release_year', "TEXT NOT NULL DEFAULT ''");
          await _addColIfMissing('library_items', 'genres', "TEXT NOT NULL DEFAULT ''");
          await _addColIfMissing('knowledge_categories', 'description', "TEXT NOT NULL DEFAULT ''");
          await _addColIfMissing('knowledge_categories', 'cover_image', "TEXT NOT NULL DEFAULT ''");
          await _addColIfMissing('habits', 'rule_type', "TEXT NOT NULL DEFAULT 'manual'");
          await _addColIfMissing('habits', 'auto_complete', 'INTEGER NOT NULL DEFAULT 0');
          await _addColIfMissing('habits', 'recovery_passes', 'INTEGER NOT NULL DEFAULT 0');
          await _addColIfMissing('habits', 'grace_days', 'INTEGER NOT NULL DEFAULT 0');
          await _addColIfMissing('habits', 'streak_paused', 'INTEGER NOT NULL DEFAULT 0');
          await _addColIfMissing('habit_completions', 'status', "TEXT NOT NULL DEFAULT 'completed'");
          await _addColIfMissing('habit_completions', 'source_event_id', 'TEXT');
          await _addColIfMissing('life_categories', 'pillar', "TEXT NOT NULL DEFAULT ''");
          await _addColIfMissing('finance_categories', 'pillar', "TEXT NOT NULL DEFAULT ''");
          await _addColIfMissing('taste_history', 'source_path', "TEXT NOT NULL DEFAULT ''");
          await _addColIfMissing('travel_history', 'source_path', "TEXT NOT NULL DEFAULT ''");
          await _addColIfMissing('health_records', 'source_path', "TEXT NOT NULL DEFAULT ''");
          await _addColIfMissing('life_memories', 'source_path', "TEXT NOT NULL DEFAULT ''");
          if (!await _tableExists('automation_rules')) {
            await m.createTable(automationRules);
          }
          // Backfill 5-Pillar labels idempotently on existing seeded rows
          await customStatement(
            "UPDATE life_categories SET pillar = 'Body' WHERE pillar = '' AND id IN ('lcat_pillar_body', 'lcat_health', 'lcat_fitness', 'lcat_nutrition', 'lcat_sleep')",
          );
          await customStatement(
            "UPDATE life_categories SET pillar = 'Mind' WHERE pillar = '' AND id IN ('lcat_pillar_mind', 'lcat_reading', 'lcat_mindfulness', 'lcat_journaling', 'lcat_detox', 'lcat_spirituality')",
          );
          await customStatement(
            "UPDATE life_categories SET pillar = 'Career' WHERE pillar = '' AND id IN ('lcat_pillar_career', 'lcat_learning', 'lcat_coding', 'lcat_career', 'lcat_projects', 'lcat_language')",
          );
          await customStatement(
            "UPDATE life_categories SET pillar = 'Heart' WHERE pillar = '' AND id IN ('lcat_pillar_heart', 'lcat_social', 'lcat_family')",
          );
          await customStatement(
            "UPDATE life_categories SET pillar = 'Life' WHERE pillar = ''",
          );
          await customStatement(
            "UPDATE finance_categories SET pillar = 'Body' WHERE pillar = '' AND id IN ('cat_pillar_body', 'cat_food', 'cat_groceries', 'cat_dining', 'cat_coffee', 'cat_snacks', 'cat_delivery', 'cat_health', 'cat_medicine', 'cat_doctor', 'cat_gym')",
          );
          await customStatement(
            "UPDATE finance_categories SET pillar = 'Mind' WHERE pillar = '' AND id IN ('cat_pillar_mind', 'cat_books_courses', 'cat_personal')",
          );
          await customStatement(
            "UPDATE finance_categories SET pillar = 'Career' WHERE pillar = '' AND id IN ('cat_pillar_career', 'cat_education', 'cat_tuition', 'cat_college', 'cat_electronics', 'cat_salary', 'cat_freelance', 'cat_business')",
          );
          await customStatement(
            "UPDATE finance_categories SET pillar = 'Heart' WHERE pillar = '' AND id IN ('cat_pillar_heart', 'cat_friends', 'cat_family', 'cat_gifts', 'cat_gifts_inc', 'cat_charity', 'cat_reimbursement')",
          );
          await customStatement(
            "UPDATE finance_categories SET pillar = 'Life' WHERE pillar = ''",
          );
        }
        if (from < 16) {
          await _addColIfMissing('contacts', 'department', "TEXT NOT NULL DEFAULT ''");
          await _addColIfMissing('contacts', 'roll_number', "TEXT NOT NULL DEFAULT ''");
          await _addColIfMissing('contacts', 'hometown', "TEXT NOT NULL DEFAULT ''");
        }
        if (from < 17) {
          await _addColIfMissing('library_items', 'personal_rating', 'INTEGER');
          await _addColIfMissing('library_items', 'needles_json', "TEXT NOT NULL DEFAULT '[]'");
          await _addColIfMissing('library_items', 'people_ids_json', "TEXT NOT NULL DEFAULT '[]'");
          await _addColIfMissing('library_items', 'categories_json', "TEXT NOT NULL DEFAULT '[]'");
        }
        if (from < 18) {
          if (!await _tableExists('entity_links')) {
            await m.createTable(entityLinks);
          }
        }
        if (from < 19) {
          await _addColIfMissing('travel_history', 'travel_type', "TEXT NOT NULL DEFAULT 'custom'");
          await _addColIfMissing('travel_history', 'pillar', "TEXT NOT NULL DEFAULT 'Life'");
          await _addColIfMissing('travel_history', 'companion_ids_json', "TEXT NOT NULL DEFAULT '[]'");
        }
        if (from < 20) {
          await _addColIfMissing('habits', 'tier', 'INTEGER NOT NULL DEFAULT 1');
          await _addColIfMissing('habits', 'habit_group_id', 'TEXT');
          await _addColIfMissing('habits', 'is_group_parent', 'INTEGER NOT NULL DEFAULT 0');
          await _addColIfMissing('habits', 'stack_anchor_habit_id', 'TEXT');
          await _addColIfMissing('habits', 'stack_cue_text', "TEXT NOT NULL DEFAULT ''");
          await _addColIfMissing('habits', 'reminder_days_mask', 'INTEGER NOT NULL DEFAULT 127');
          await _addColIfMissing('travel_history', 'place_id', 'TEXT');
          await _addColIfMissing('travel_history', 'drive_url', "TEXT NOT NULL DEFAULT ''");
          await _addColIfMissing('travel_history', 'latitude', 'REAL');
          await _addColIfMissing('travel_history', 'longitude', 'REAL');
          await _addColIfMissing('life_memories', 'place_id', 'TEXT');
          if (!await _tableExists('habit_scorecard')) {
            await m.createTable(habitScorecard);
          }
          if (!await _tableExists('places')) {
            await m.createTable(places);
          }
        }
        if (from < 21) {
          await _addColIfMissing('savings_goals', 'piggy_size', "TEXT NOT NULL DEFAULT 'medium'");
          await _addColIfMissing('savings_goals', 'has_definite_end', 'INTEGER NOT NULL DEFAULT 0');
          await _addColIfMissing('savings_goals', 'purpose', "TEXT NOT NULL DEFAULT ''");
          await _addColIfMissing('transactions', 'decision_leaf', "TEXT NOT NULL DEFAULT 'none'");
          await _addColIfMissing('transactions', 'schedule_kind', "TEXT NOT NULL DEFAULT 'none'");
          await _addColIfMissing('transactions', 'reminder_frequency', "TEXT NOT NULL DEFAULT 'none'");
          await _addColIfMissing('transactions', 'is_active_recurring', 'INTEGER NOT NULL DEFAULT 1');
          await _addColIfMissing('transactions', 'loan_term', "TEXT NOT NULL DEFAULT 'one_time'");
          await _addColIfMissing('budgets', 'budget_kind', "TEXT NOT NULL DEFAULT 'expense'");
          await _addColIfMissing('budgets', 'period_count', 'INTEGER NOT NULL DEFAULT 1');
          await _addColIfMissing('budgets', 'tracking_mode', "TEXT NOT NULL DEFAULT 'all'");
          await _addColIfMissing('budgets', 'category_ids_json', "TEXT NOT NULL DEFAULT '[]'");
          await _addColIfMissing('budgets', 'selected_days_json', "TEXT NOT NULL DEFAULT '[]'");
          await _addColIfMissing('budgets', 'notes', "TEXT NOT NULL DEFAULT ''");
        }
        if (from < 22) {
          await _addColIfMissing('places', 'state_region', "TEXT NOT NULL DEFAULT ''");
          await _addColIfMissing('places', 'custom_label', "TEXT NOT NULL DEFAULT ''");
          await _addColIfMissing('places', 'linked_version_ids_json', "TEXT NOT NULL DEFAULT '[]'");
          await _addColIfMissing('places', 'linked_quest_ids_json', "TEXT NOT NULL DEFAULT '[]'");
          await customStatement('UPDATE habits SET tier = 1 WHERE tier IS NULL OR tier < 1');
        }
        if (from < 23) {
          await _addColIfMissing('places', 'icon_name', "TEXT NOT NULL DEFAULT ''");
          await _addColIfMissing('places', 'color_hex', "TEXT NOT NULL DEFAULT ''");
        }
      },
      beforeOpen: (details) async {
        await customStatement('PRAGMA foreign_keys = ON;');
        await customStatement('''
          CREATE TABLE IF NOT EXISTS journal_playlist (
            id TEXT PRIMARY KEY NOT NULL,
            date_key TEXT NOT NULL,
            title TEXT NOT NULL,
            artist TEXT NOT NULL DEFAULT '',
            url TEXT NOT NULL DEFAULT '',
            created_at INTEGER NOT NULL,
            updated_at INTEGER NOT NULL DEFAULT 0
          )
        ''');
        await customStatement('''
          CREATE TABLE IF NOT EXISTS playlist_presets (
            id TEXT PRIMARY KEY NOT NULL,
            name TEXT NOT NULL,
            artist TEXT NOT NULL DEFAULT '',
            url TEXT NOT NULL DEFAULT '',
            created_at INTEGER NOT NULL,
            updated_at INTEGER NOT NULL DEFAULT 0
          )
        ''');
        // Ensure updated_at exists on legacy playlist tables from v5/v6
        for (final pt in ['journal_playlist', 'playlist_presets']) {
          final info = await customSelect('PRAGMA table_info($pt)').get();
          final cols = info.map((r) => r.read<String>('name')).toSet();
          if (!cols.contains('updated_at')) {
            await customStatement(
              'ALTER TABLE $pt ADD COLUMN updated_at INTEGER NOT NULL DEFAULT 0',
            );
            await customStatement(
              'UPDATE $pt SET updated_at = COALESCE(created_at, unixepoch())',
            );
          }
        }
        await _ensureSyncTriggers();
        // Normalize any legacy '#'-prefixed contact/app labels on open
        await customStatement(
          "UPDATE contact_tags SET name = TRIM(LTRIM(name, '#')) WHERE name LIKE '#%'",
        );
        await customStatement(
          "UPDATE app_tags SET name = TRIM(LTRIM(name, '#')) WHERE name LIKE '#%'",
        );
      },
    );
  }

  Future<void> _seedDefaults() async {
    final now = DateTime.now().toUtc();

    await into(financialAccounts).insert(
      FinancialAccountsCompanion.insert(
        id: 'acc_main',
        name: 'Bank Account',
        accountType: const Value('bank'),
        currencyCode: const Value('INR'),
        currencySymbol: const Value('₹'),
        initialBalanceMinor: const Value(0),
        colorHex: const Value('#1565C0'),
        iconName: const Value('account_balance'),
        isDefault: const Value(true),
        createdAt: now,
        updatedAt: now,
      ),
      mode: InsertMode.insertOrIgnore,
    );

    await into(financialAccounts).insert(
      FinancialAccountsCompanion.insert(
        id: 'acc_cash',
        name: 'Cash Wallet',
        accountType: const Value('cash'),
        currencyCode: const Value('INR'),
        currencySymbol: const Value('₹'),
        initialBalanceMinor: const Value(0),
        colorHex: const Value('#0288D1'),
        iconName: const Value('payments'),
        isDefault: const Value(false),
        createdAt: now,
        updatedAt: now,
      ),
      mode: InsertMode.insertOrIgnore,
    );

    await seedDefaultFinanceCategories();
    await seedDefaultLifeCategories();
    await _seedV2Defaults();

    final templates = <JournalTemplatesCompanion>[
      JournalTemplatesCompanion.insert(
        id: 'tpl_daily_reflection',
        name: 'Daily Reflection',
        description: const Value(
            'Balanced evening review of highlights, lessons, and tomorrow.'),
        titleTemplate: const Value('Reflection - {{date}}'),
        bodyTemplate: const Value(
          '## Highlights\n- \n\n## What I Learned\n- ',
        ),
        defaultMood: const Value(7),
        defaultTagsJson: const Value('["reflection"]'),
        isBuiltIn: const Value(true),
        createdAt: now,
      ),
    ];

    for (final tpl in templates) {
      await into(journalTemplates).insert(tpl, mode: InsertMode.insertOrIgnore);
    }

    await _seedMithOsPresets();
  }

  Future<void> _seedMithOsPresets() async {
    final now = DateTime.now().toUtc();

    // 1. Knowledge Categories (7 core books; subcategories created dynamically)
    const kCats = <(String id, String name, String parent, String icon, String color, int order)>[
      ('kcat_tech', 'Technology', '', 'memory', '#1976D2', 1),
      ('kcat_finance', 'Finance', '', 'savings', '#2E7D32', 2),
      ('kcat_health', 'Health', '', 'favorite', '#C62828', 3),
      ('kcat_language', 'Language', '', 'translate', '#6A1B9A', 4),
      ('kcat_productivity', 'Productivity', '', 'bolt', '#EF6C00', 5),
      ('kcat_psychology', 'Psychology', '', 'psychology', '#AD1457', 6),
      ('kcat_philosophy', 'Philosophy', '', 'self_improvement', '#5E35B1', 7),
    ];
    for (final k in kCats) {
      await into(knowledgeCategories).insert(
        KnowledgeCategoriesCompanion.insert(
          id: k.$1,
          name: k.$2,
          parentName: Value(k.$3),
          iconName: Value(k.$4),
          colorHex: Value(k.$5),
          sortOrder: Value(k.$6),
          createdAt: now,
          updatedAt: Value(now),
        ),
        mode: InsertMode.insertOrIgnore,
      );
    }

    // 2. Clean Google-Contacts-style starter Labels (zero '#' prefix)
    const pTags = <(String id, String name)>[
      ('ctag_family', 'Family'),
      ('ctag_friends', 'Friends'),
      ('ctag_professional', 'Work'),
      ('ctag_college', 'College'),
      ('ctag_relatives', 'Relatives'),
    ];
    for (final t in pTags) {
      await into(contactTags).insert(
        ContactTagsCompanion.insert(
          id: t.$1,
          name: t.$2,
          createdAt: now,
          updatedAt: Value(now),
        ),
        mode: InsertMode.insertOrIgnore,
      );
    }

    // 3. Journal Templates (mirrors Personal/MithOS/07 Misc/Templates)
    await into(journalTemplates).insert(
      JournalTemplatesCompanion.insert(
        id: 'tpl_mithos_daily',
        name: 'MithOS Daily Note',
        description: const Value(
            'Mirrors Obsidian Daily Note Template: Highlights, Learnings, Wins, Challenges, Tomorrow Focus.'),
        titleTemplate: const Value('{{date}} - Daily Note'),
        bodyTemplate: const Value(
          '## Highlights\n- \n\n## Learnings / Thoughts\n- \n\n## Wins\n- \n\n## Challenges\n- \n\n## Tomorrow Focus\n- ',
        ),
        defaultMood: const Value(7),
        defaultTagsJson: const Value('["daily"]'),
        isBuiltIn: const Value(true),
        createdAt: now,
        updatedAt: Value(now),
      ),
      mode: InsertMode.insertOrIgnore,
    );
    await into(journalTemplates).insert(
      JournalTemplatesCompanion.insert(
        id: 'tpl_mithos_weekly',
        name: 'MithOS Weekly Review',
        description: const Value(
            'End-of-week consolidation of wins, challenges, lessons learned, and people.'),
        titleTemplate: const Value('Weekly Review - {{date}}'),
        bodyTemplate: const Value(
          '## Wins\n- \n\n## Challenges\n- \n\n## Lessons Learned\n- \n\n## People & Projects\n- ',
        ),
        defaultMood: const Value(7),
        defaultTagsJson: const Value('["weekly-review"]'),
        isBuiltIn: const Value(true),
        createdAt: now,
        updatedAt: Value(now),
      ),
      mode: InsertMode.insertOrIgnore,
    );

    // 4. Extra Life Categories from Everyday Utilities / Knowledge
    await into(lifeCategories).insert(
      LifeCategoriesCompanion.insert(
        id: 'lcat_spirituality',
        name: 'Spirituality',
        iconName: const Value('self_improvement'),
        colorHex: const Value('#5E35B1'),
        sortOrder: const Value(9),
        createdAt: now,
        updatedAt: now,
      ),
      mode: InsertMode.insertOrIgnore,
    );
    await into(lifeCategories).insert(
      LifeCategoriesCompanion.insert(
        id: 'lcat_language',
        name: 'Language',
        iconName: const Value('translate'),
        colorHex: const Value('#6A1B9A'),
        sortOrder: const Value(10),
        createdAt: now,
        updatedAt: now,
      ),
      mode: InsertMode.insertOrIgnore,
    );
  }

  Future<void> seedDefaultFinanceCategories() async {
    final now = DateTime.now().toUtc();
    final categories = <FinanceCategoriesCompanion>[
      // 5 Central Pillars (Top-level Finance Parents)
      _cat('cat_pillar_body', 'Body', false, 'fitness_center', '#EAB308', 1, now, pillar: 'Body'),
      _cat('cat_food', 'Food', false, 'restaurant', '#EAB308', 2, now, parentId: 'cat_pillar_body', pillar: 'Body'),
      _cat('cat_groceries', 'Groceries', false, 'shopping_basket', '#EAB308', 3, now, parentId: 'cat_pillar_body', pillar: 'Body'),
      _cat('cat_dining', 'Dining & Coffee', false, 'local_dining', '#EAB308', 4, now, parentId: 'cat_pillar_body', pillar: 'Body'),
      _cat('cat_health', 'Health & Gym', false, 'favorite', '#EAB308', 5, now, parentId: 'cat_pillar_body', pillar: 'Body'),

      _cat('cat_pillar_mind', 'Mind', false, 'self_improvement', '#16A34A', 6, now, pillar: 'Mind'),
      _cat('cat_books_courses', 'Books & Courses', false, 'menu_book', '#16A34A', 7, now, parentId: 'cat_pillar_mind', pillar: 'Mind'),
      _cat('cat_personal', 'Personal Growth', false, 'spa', '#16A34A', 8, now, parentId: 'cat_pillar_mind', pillar: 'Mind'),

      _cat('cat_pillar_career', 'Career', false, 'work', '#2563EB', 9, now, pillar: 'Career'),
      _cat('cat_education', 'Education & College', false, 'school', '#2563EB', 10, now, parentId: 'cat_pillar_career', pillar: 'Career'),
      _cat('cat_electronics', 'Tech & Tools', false, 'laptop_mac', '#2563EB', 11, now, parentId: 'cat_pillar_career', pillar: 'Career'),
      _cat('cat_salary', 'Salary', true, 'work', '#2563EB', 12, now, parentId: 'cat_pillar_career', pillar: 'Career'),
      _cat('cat_freelance', 'Freelance & Projects', true, 'laptop_mac', '#2563EB', 13, now, parentId: 'cat_pillar_career', pillar: 'Career'),

      _cat('cat_pillar_heart', 'Heart', false, 'favorite', '#EF4444', 14, now, pillar: 'Heart'),
      _cat('cat_family', 'Family & Friends', false, 'family_restroom', '#EF4444', 15, now, parentId: 'cat_pillar_heart', pillar: 'Heart'),
      _cat('cat_gifts', 'Gifts & Charity', false, 'card_giftcard', '#EF4444', 16, now, parentId: 'cat_pillar_heart', pillar: 'Heart'),
      _cat('cat_gifts_inc', 'Gifts & Reimbursements', true, 'redeem', '#EF4444', 17, now, parentId: 'cat_pillar_heart', pillar: 'Heart'),

      _cat('cat_pillar_life', 'Life', false, 'public', '#64748B', 18, now, pillar: 'Life'),
      _cat('cat_transport', 'Transport & Fuel', false, 'directions_car', '#64748B', 19, now, parentId: 'cat_pillar_life', pillar: 'Life'),
      _cat('cat_bills', 'Bills & Subscriptions', false, 'receipt_long', '#64748B', 20, now, parentId: 'cat_pillar_life', pillar: 'Life'),
      _cat('cat_shopping', 'Shopping & Clothing', false, 'shopping_bag', '#64748B', 21, now, parentId: 'cat_pillar_life', pillar: 'Life'),
      _cat('cat_housing', 'Housing & Rent', false, 'home', '#64748B', 22, now, parentId: 'cat_pillar_life', pillar: 'Life'),
      _cat('cat_travel', 'Travel & Outings', false, 'flight', '#64748B', 23, now, parentId: 'cat_pillar_life', pillar: 'Life'),
      _cat('cat_balance_correction', 'Balance Correction', false, 'sync', '#64748B', 24, now, parentId: 'cat_pillar_life', pillar: 'Life'),
      _cat('cat_other_inc', 'Other Income', true, 'attach_money', '#64748B', 25, now, parentId: 'cat_pillar_life', pillar: 'Life'),
    ];

    for (final cat in categories) {
      await into(financeCategories).insert(cat, mode: InsertMode.insertOrIgnore);
    }
  }

  Future<void> seedDefaultLifeCategories() async {
    final now = DateTime.now().toUtc();
    final defaults = <(String id, String name, String icon, String color, int order, String? finId, String pillar)>[
      // 5 Central Pillars
      ('lcat_pillar_body', 'Body', 'fitness_center', '#EAB308', 1, 'cat_pillar_body', 'Body'),
      ('lcat_pillar_mind', 'Mind', 'self_improvement', '#16A34A', 2, 'cat_pillar_mind', 'Mind'),
      ('lcat_pillar_heart', 'Heart', 'favorite', '#EF4444', 3, 'cat_pillar_heart', 'Heart'),
      ('lcat_pillar_career', 'Career', 'work', '#2563EB', 4, 'cat_pillar_career', 'Career'),
      ('lcat_pillar_life', 'Life', 'public', '#64748B', 5, 'cat_pillar_life', 'Life'),
      // Subcategories under the 5 Pillars
      ('lcat_fitness', 'Fitness', 'fitness_center', '#EAB308', 6, 'cat_health', 'Body'),
      ('lcat_nutrition', 'Nutrition', 'restaurant', '#EAB308', 7, 'cat_food', 'Body'),
      ('lcat_sleep', 'Sleep', 'bedtime', '#EAB308', 8, null, 'Body'),
      ('lcat_reading', 'Reading', 'menu_book', '#16A34A', 9, 'cat_books_courses', 'Mind'),
      ('lcat_mindfulness', 'Mindfulness', 'spa', '#16A34A', 10, 'cat_personal', 'Mind'),
      ('lcat_journaling', 'Journaling', 'edit_note', '#16A34A', 11, null, 'Mind'),
      ('lcat_coding', 'Coding', 'code', '#2563EB', 12, null, 'Career'),
      ('lcat_learning', 'Learning', 'school', '#2563EB', 13, 'cat_education', 'Career'),
      ('lcat_projects', 'Projects', 'rocket_launch', '#2563EB', 14, null, 'Career'),
      ('lcat_family', 'Family', 'family_restroom', '#EF4444', 15, 'cat_family', 'Heart'),
      ('lcat_social', 'Friends', 'groups', '#EF4444', 16, 'cat_family', 'Heart'),
      ('lcat_finance', 'Finance', 'savings', '#64748B', 17, 'cat_pillar_life', 'Life'),
      ('lcat_home', 'Home', 'home', '#64748B', 18, 'cat_housing', 'Life'),
      ('lcat_travel', 'Travel', 'flight', '#64748B', 19, 'cat_travel', 'Life'),
    ];

    for (final d in defaults) {
      await into(lifeCategories).insert(
        LifeCategoriesCompanion.insert(
          id: d.$1,
          name: d.$2,
          iconName: Value(d.$3),
          colorHex: Value(d.$4),
          sortOrder: Value(d.$5),
          linkedFinanceCategoryId: Value(d.$6),
          pillar: Value(d.$7),
          createdAt: now,
          updatedAt: now,
        ),
        mode: InsertMode.insertOrIgnore,
      );
    }
  }

  FinanceCategoriesCompanion _cat(
    String id,
    String name,
    bool isIncome,
    String icon,
    String color,
    int order,
    DateTime now, {
    String? parentId,
    String pillar = '',
  }) {
    return FinanceCategoriesCompanion.insert(
      id: id,
      name: name,
      parentCategoryId: Value(parentId),
      isIncome: Value(isIncome),
      iconName: Value(icon),
      colorHex: Value(color),
      sortOrder: Value(order),
      isHidden: const Value(false),
      isBuiltIn: const Value(true),
      pillar: Value(pillar),
      createdAt: now,
    );
  }

  Future<bool> _tableExists(String table) async {
    final rows = await customSelect(
      "SELECT name FROM sqlite_master WHERE type='table' AND name=?",
      variables: [Variable.withString(table)],
    ).get();
    return rows.isNotEmpty;
  }

  Future<void> _addColIfMissing(String table, String column, String sqlTypeAndDefault) async {
    final info = await customSelect('PRAGMA table_info($table)').get();
    final cols = info.map((r) => r.read<String>('name')).toSet();
    if (!cols.contains(column)) {
      await customStatement('ALTER TABLE $table ADD COLUMN $column $sqlTypeAndDefault');
    }
  }

  Future<void> _seedV2Defaults() async {
    final now = DateTime.now().toUtc();

    await seedDefaultFinanceCategories();

    // Built-in measurable Water Target habit (single source of truth for water)
    await into(habits).insert(
      HabitsCompanion.insert(
        id: 'habit_water_target',
        name: 'Water Target',
        description: const Value('Daily hydration synced with Journal Water tracker'),
        categoryName: const Value('Health'),
        scheduleType: const Value('daily'),
        scheduleDaysMask: const Value(127),
        habitType: const Value('measurable'),
        targetValue: const Value(3000),
        unit: const Value('ml'),
        isSystemWater: const Value(true),
        colorHex: const Value('#1565C0'),
        iconName: const Value('water_drop'),
        createdAt: now,
        updatedAt: now,
      ),
      mode: InsertMode.insertOrIgnore,
    );

    await seedJournalFoodAndClothingPresets();
  }

  Future<void> seedJournalFoodAndClothingPresets() async {
    final now = DateTime.now().toUtc();

    // South Indian Food Presets (synced with Personal/MithOS Journal Daily Notes)
    final foodItems = <(String id, String name, String meal, String portion, int order)>[
      ('food_idli', 'Idli', 'breakfast', '3 pcs', 1),
      ('food_dosa', 'Dosa', 'breakfast', '2 pcs', 2),
      ('food_pongal', 'Pongal', 'breakfast', '1 bowl', 3),
      ('food_upma', 'Upma', 'breakfast', '1 bowl', 4),
      ('food_bread', 'Bread', 'breakfast', '2 slices', 5),
      ('food_eggs', 'Eggs', 'breakfast', '2 eggs', 6),
      ('food_chapati_channa', 'Chapati & Channa', 'breakfast', '2 pcs', 7),
      ('food_rice', 'Rice', 'lunch', '1 plate', 8),
      ('food_sambar', 'Sambar', 'lunch', '1 cup', 9),
      ('food_rasam', 'Rasam', 'lunch', '1 cup', 10),
      ('food_curd', 'Curd Rice', 'lunch', '1 cup', 11),
      ('food_poriyal', 'Poriyal', 'lunch', '1 serving', 12),
      ('food_chicken', 'Chicken', 'lunch', '1 serving', 13),
      ('food_biryani', 'Biryani', 'lunch', '1 plate', 14),
      ('food_lemon_rice', 'Lemon Rice & Potato Fry', 'lunch', '1 plate', 15),
      ('food_groundnut_rice', 'Groundnut Rice', 'lunch', '1 plate', 16),
      ('food_murungai_sambar', 'Murungaikaai Sambar Rice', 'lunch', '1 plate', 17),
      ('food_keerai_sambar', 'Murungakeerai Sambar', 'lunch', '1 plate', 18),
      ('food_chicken_rice', 'Chicken Rice', 'lunch', '1 plate', 19),
      ('food_mushroom_biryani', 'Mushroom Biryani', 'lunch', '1 plate', 20),
      ('food_chapati', 'Chapati', 'dinner', '2 pcs', 21),
      ('food_dosa_din', 'Dosa', 'dinner', '2 pcs', 22),
      ('food_rice_din', 'Rice', 'dinner', '1 plate', 23),
      ('food_arisi_paruppu', 'Arisi Paruppu', 'dinner', '1 plate', 24),
      ('food_kollu_paruppu', 'Kollu Paruppu Rice', 'dinner', '1 plate', 25),
      ('food_manjal_paruppu', 'Manjal Paruppu Rice', 'dinner', '1 plate', 26),
      ('food_chilli_dosa', 'Chilli Dosa', 'dinner', '2 pcs', 27),
      ('food_dosa_omelette', 'Dosa & Omelette', 'dinner', '2 pcs', 28),
      ('food_banana', 'Banana', 'snacks', '1 pc', 29),
      ('food_eggs_snk', 'Eggs', 'snacks', '1 boiled', 30),
      ('food_sundal', 'Sundal', 'snacks', '1 cup', 31),
      ('food_paruppu_vada', 'Paruppu Vada', 'snacks', '2 pcs', 32),
      ('food_potato_fingers', 'Potato Fingers', 'snacks', '1 serving', 33),
      ('food_coffee', 'Coffee', 'snacks', '1 cup', 34),
    ];

    for (final f in foodItems) {
      await into(foodPresets).insert(
        FoodPresetsCompanion.insert(
          id: f.$1,
          name: f.$2,
          mealCategory: Value(f.$3),
          defaultPortion: Value(f.$4),
          sortOrder: Value(f.$5),
          createdAt: now,
        ),
        mode: InsertMode.insertOrIgnore,
      );
    }

    // Clothing Library (synced with Personal/MithOS Journal Daily Notes)
    final clothes = <(String id, String name, String col, String sub, String color)>[
      ('cloth_shirt_blue', 'Blue Oxford Shirt', 'tops', 'Shirts', 'Blue'),
      ('cloth_tshirt_white', 'White Cotton Tee', 'tops', 'T-shirts', 'White'),
      ('cloth_hellfire_tee', 'Hellfire T-shirt', 'tops', 'T-shirts', 'Black'),
      ('cloth_black_tee', 'Black T-shirt', 'tops', 'T-shirts', 'Black'),
      ('cloth_blue_tee', 'Blue T-shirt', 'tops', 'T-shirts', 'Blue'),
      ('cloth_maroon_tee', 'Maroon T-shirt', 'tops', 'T-shirts', 'Maroon'),
      ('cloth_checked_black_tee', 'Checked Black T-shirt', 'tops', 'T-shirts', 'Black'),
      ('cloth_black_striped_tee', 'Black Striped T-shirt', 'tops', 'T-shirts', 'Black'),
      ('cloth_black_shirt', 'Black Shirt', 'tops', 'Shirts', 'Black'),
      ('cloth_blue_shirt', 'Blue Shirt', 'tops', 'Shirts', 'Blue'),
      ('cloth_green_shirt', 'Green Shirt', 'tops', 'Shirts', 'Green'),
      ('cloth_orange_shirt', 'Orange Shirt', 'tops', 'Shirts', 'Orange'),
      ('cloth_red_checked_shirt', 'Red Checked Shirt', 'tops', 'Shirts', 'Red'),
      ('cloth_red_striped_shirt', 'Red Striped Shirt', 'tops', 'Shirts', 'Red'),
      ('cloth_lined_shirt', 'Lined Shirt', 'tops', 'Shirts', 'White'),
      ('cloth_basketball_sweatshirt', 'Basketball Sweatshirt', 'tops', 'Sweatshirts', 'Black'),
      ('cloth_jeans_dark', 'Dark Indigo Jeans', 'bottoms', 'Jeans', 'Indigo'),
      ('cloth_trousers_navy', 'Navy Chinos', 'bottoms', 'Trousers', 'Navy'),
      ('cloth_shorts_grey', 'Grey Shorts', 'bottoms', 'Shorts', 'Grey'),
      ('cloth_black_shorts', 'Black Shorts', 'bottoms', 'Shorts', 'Black'),
      ('cloth_blue_shorts', 'Blue Shorts', 'bottoms', 'Shorts', 'Blue'),
      ('cloth_polished_shorts', 'Polished Shorts', 'bottoms', 'Shorts', 'Grey'),
      ('cloth_ls_shorts', 'LS Shorts', 'bottoms', 'Shorts', 'Black'),
      ('cloth_white_pant', 'White Pant', 'bottoms', 'Trousers', 'White'),
      ('cloth_half_white_pant', 'Half White Pant', 'bottoms', 'Trousers', 'White'),
      ('cloth_blue_pant', 'Blue Pant', 'bottoms', 'Trousers', 'Blue'),
    ];

    for (final c in clothes) {
      await into(clothingItems).insert(
        ClothingItemsCompanion.insert(
          id: c.$1,
          name: c.$2,
          collection: c.$3,
          subCategory: Value(c.$4),
          colorName: Value(c.$5),
          createdAt: now,
        ),
        mode: InsertMode.insertOrIgnore,
      );
    }
  }

  Future<void> _ensureSyncTriggers() async {
    await customStatement('''
      CREATE TABLE IF NOT EXISTS sync_tombstones (
        table_name TEXT NOT NULL,
        record_id TEXT NOT NULL,
        deleted_at INTEGER NOT NULL,
        PRIMARY KEY (table_name, record_id)
      )
    ''');

    const syncedIdTables = [
      'contacts',
      'contact_tags',
      'contact_relationships',
      'journal_contact_links',
      'journal_entries',
      'journal_attachments',
      'journal_templates',
      'financial_accounts',
      'finance_categories',
      'savings_goals',
      'transactions',
      'budgets',
      'habits',
      'habit_completions',
      'habit_scorecard',
      'places',
      'tasks',
      'life_categories',
      'focus_sessions',
      'calendar_events',
      'learning_resources',
      'food_presets',
      'daily_food_logs',
      'clothing_items',
      'daily_clothing_logs',
      'activity_events',
      'knowledge_categories',
      'library_items',
      'mithquest_items',
      'journal_playlist',
      'playlist_presets',
      'journal_revisions',
      'person_interactions',
      'person_followups',
      'knowledge_notes',
      'learning_sources',
      'library_collections',
      'app_tags',
      'health_issues',
      'fitness_plans',
      'health_records',
      'goals',
      'goal_milestones',
      'goal_relationships',
      'life_versions',
      'taste_history',
      'travel_history',
      'life_memories',
      'reviews',
      'automation_rules',
    ];

    for (final t in syncedIdTables) {
      await customStatement('''
        CREATE TRIGGER IF NOT EXISTS trg_${t}_delete_tombstone
        AFTER DELETE ON $t
        BEGIN
          INSERT OR REPLACE INTO sync_tombstones (table_name, record_id, deleted_at)
          VALUES ('$t', OLD.id, unixepoch());
        END;
      ''');

      await customStatement('''
        CREATE TRIGGER IF NOT EXISTS trg_${t}_touch_updated_at
        AFTER UPDATE ON $t
        WHEN NEW.updated_at = OLD.updated_at
        BEGIN
          UPDATE $t SET updated_at = unixepoch() WHERE id = NEW.id;
        END;
      ''');
    }

    // Composite PK trigger for contact_tag_links
    await customStatement('''
      CREATE TRIGGER IF NOT EXISTS trg_contact_tag_links_delete_tombstone
      AFTER DELETE ON contact_tag_links
      BEGIN
        INSERT OR REPLACE INTO sync_tombstones (table_name, record_id, deleted_at)
        VALUES ('contact_tag_links', OLD.contact_id || '::' || OLD.tag_id, unixepoch());
      END;
    ''');

    await customStatement('''
      CREATE TRIGGER IF NOT EXISTS trg_library_collection_items_delete_tombstone
      AFTER DELETE ON library_collection_items
      BEGIN
        INSERT OR REPLACE INTO sync_tombstones (table_name, record_id, deleted_at)
        VALUES ('library_collection_items', OLD.collection_id || '::' || OLD.resource_id, unixepoch());
      END;
    ''');

    await customStatement('''
      CREATE TRIGGER IF NOT EXISTS trg_entity_tags_delete_tombstone
      AFTER DELETE ON entity_tags
      BEGIN
        INSERT OR REPLACE INTO sync_tombstones (table_name, record_id, deleted_at)
        VALUES ('entity_tags', OLD.tag_id || '::' || OLD.entity_type || '::' || OLD.entity_id, unixepoch());
      END;
    ''');
  }

  static Future<File> databaseFile() async {
    final dir = await getApplicationDocumentsDirectory();
    return File(p.join(dir.path, 'mithpoint.sqlite'));
  }

  static QueryExecutor _openConnection() {
    return LazyDatabase(() async {
      final file = await databaseFile();
      return NativeDatabase.createInBackground(file);
    });
  }
}
