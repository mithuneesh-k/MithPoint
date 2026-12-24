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
import 'tables/journal_tables.dart';
import 'tables/learning_tables.dart';
import 'tables/lifestyle_tables.dart';
import 'tables/mithos_tables.dart';
import 'tables/sync_tables.dart';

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
  int get schemaVersion => 10;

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

    // 1. Knowledge Categories (mirrors Personal/MithOS/01 Knowledge)
    const kCats = <(String id, String name, String parent, String icon, String color, int order)>[
      ('kcat_ai', 'AI', 'Technology', 'smart_toy', '#1565C0', 1),
      ('kcat_dsa', 'DSA', 'Technology', 'account_tree', '#283593', 2),
      ('kcat_dbms', 'DBMS', 'Technology', 'storage', '#0277BD', 3),
      ('kcat_fullstack', 'Full Stack', 'Technology', 'code', '#00838F', 4),
      ('kcat_tech', 'Technology', '', 'memory', '#1976D2', 5),
      ('kcat_finance', 'Finance', '', 'savings', '#2E7D32', 6),
      ('kcat_health', 'Health', '', 'favorite', '#C62828', 7),
      ('kcat_language', 'Language', '', 'translate', '#6A1B9A', 8),
      ('kcat_personal', 'Personal', '', 'person', '#00796B', 9),
      ('kcat_productivity', 'Productivity', '', 'bolt', '#EF6C00', 10),
      ('kcat_psychology', 'Psychology', '', 'psychology', '#AD1457', 11),
      ('kcat_spirituality', 'Spirituality', '', 'self_improvement', '#5E35B1', 12),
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

    // 2. People Tags (mirrors Personal/MithOS/05 People)
    const pTags = <(String id, String name)>[
      ('ctag_college', 'College'),
      ('ctag_family', 'Family'),
      ('ctag_friends', 'Friends'),
      ('ctag_professional', 'Professional'),
      ('ctag_relatives', 'Relatives'),
      ('ctag_classmates', 'Classmates'),
      ('ctag_professors', 'Professors'),
      ('ctag_seniors', 'Seniors'),
      ('ctag_codestreak', 'CodeStreak'),
      ('ctag_bms', 'BMS'),
      ('ctag_vvk', 'VVK'),
      ('ctag_cousins', 'Cousins'),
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
      _cat('cat_food', 'Food', false, 'restaurant', '#E65100', 1, now),
      _cat('cat_groceries', 'Groceries', false, 'shopping_basket', '#EF6C00', 2, now,
          parentId: 'cat_food'),
      _cat('cat_dining', 'Dining', false, 'local_dining', '#F57C00', 3, now,
          parentId: 'cat_food'),
      _cat('cat_transport', 'Transportation', false, 'directions_car', '#1565C0', 4, now),
      _cat('cat_education', 'Education', false, 'school', '#283593', 5, now),
      _cat('cat_entertainment', 'Entertainment', false, 'movie', '#AD1457', 6, now),
      _cat('cat_shopping', 'Shopping', false, 'shopping_bag', '#6A1B9A', 7, now),
      _cat('cat_health', 'Healthcare', false, 'favorite', '#C62828', 8, now),
      _cat('cat_personal', 'Personal care', false, 'spa', '#00838F', 9, now),
      _cat('cat_bills', 'Bills', false, 'receipt_long', '#455A64', 10, now),
      _cat('cat_subscriptions', 'Subscriptions', false, 'autorenew', '#5E35B1', 11, now),
      _cat('cat_housing', 'Housing', false, 'home', '#4E342E', 12, now),
      _cat('cat_travel', 'Travel', false, 'flight', '#0277BD', 13, now),
      _cat('cat_gifts', 'Gifts', false, 'card_giftcard', '#D81B60', 14, now),
      _cat('cat_other_exp', 'Other', false, 'category', '#546E7A', 15, now),
      _cat('cat_salary', 'Salary', true, 'work', '#2E7D32', 16, now),
      _cat('cat_freelance', 'Freelance income', true, 'laptop_mac', '#00796B', 17, now),
      _cat('cat_business', 'Business income', true, 'storefront', '#1B5E20', 18, now),
      _cat('cat_gifts_inc', 'Gifts received', true, 'redeem', '#388E3C', 19, now),
      _cat('cat_other_inc', 'Other income', true, 'attach_money', '#43A047', 20, now),
    ];

    for (final cat in categories) {
      await into(financeCategories).insert(cat, mode: InsertMode.insertOrIgnore);
    }
  }

  Future<void> seedDefaultLifeCategories() async {
    final now = DateTime.now().toUtc();
    final defaults = <(String id, String name, String icon, String color, int order, String? finId)>[
      ('lcat_health', 'Health', 'favorite', '#C62828', 1, 'cat_health'),
      ('lcat_fitness', 'Fitness', 'fitness_center', '#2E7D32', 2, null),
      ('lcat_learning', 'Learning', 'school', '#283593', 3, 'cat_education'),
      ('lcat_career', 'Career', 'work', '#1565C0', 4, null),
      ('lcat_mindfulness', 'Mindfulness', 'self_improvement', '#6A1B9A', 5, 'cat_personal'),
      ('lcat_finance', 'Finance', 'savings', '#00796B', 6, null),
      ('lcat_personal', 'Personal', 'spa', '#00838F', 7, 'cat_personal'),
      ('lcat_general', 'General', 'category', '#546E7A', 8, null),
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
      createdAt: now,
    );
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

    // South Indian Food Presets
    final foodItems = <(String id, String name, String meal, String portion, int order)>[
      ('food_idli', 'Idli', 'breakfast', '3 pcs', 1),
      ('food_dosa', 'Dosa', 'breakfast', '2 pcs', 2),
      ('food_pongal', 'Pongal', 'breakfast', '1 bowl', 3),
      ('food_upma', 'Upma', 'breakfast', '1 bowl', 4),
      ('food_bread', 'Bread', 'breakfast', '2 slices', 5),
      ('food_eggs', 'Eggs', 'breakfast', '2 eggs', 6),
      ('food_rice', 'Rice', 'lunch', '1 plate', 7),
      ('food_sambar', 'Sambar', 'lunch', '1 cup', 8),
      ('food_rasam', 'Rasam', 'lunch', '1 cup', 9),
      ('food_curd', 'Curd', 'lunch', '1 cup', 10),
      ('food_poriyal', 'Poriyal', 'lunch', '1 serving', 11),
      ('food_chicken', 'Chicken', 'lunch', '1 serving', 12),
      ('food_chapati', 'Chapati', 'dinner', '2 pcs', 13),
      ('food_dosa_din', 'Dosa', 'dinner', '2 pcs', 14),
      ('food_rice_din', 'Rice', 'dinner', '1 plate', 15),
      ('food_banana', 'Banana', 'snacks', '1 pc', 16),
      ('food_eggs_snk', 'Eggs', 'snacks', '1 boiled', 17),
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

    // Starter Clothing Library
    final clothes = <(String id, String name, String col, String sub, String color)>[
      ('cloth_shirt_blue', 'Blue Oxford Shirt', 'tops', 'Shirts', 'Blue'),
      ('cloth_tshirt_white', 'White Cotton Tee', 'tops', 'T-shirts', 'White'),
      ('cloth_jeans_dark', 'Dark Indigo Jeans', 'bottoms', 'Jeans', 'Indigo'),
      ('cloth_trousers_navy', 'Navy Chinos', 'bottoms', 'Trousers', 'Navy'),
      ('cloth_shorts_grey', 'Grey Shorts', 'bottoms', 'Shorts', 'Grey'),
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
