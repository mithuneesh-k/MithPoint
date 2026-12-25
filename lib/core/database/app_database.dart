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
  int get schemaVersion => 12;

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
      // Expense categories + subcategories
      _cat('cat_food', 'Food', false, 'restaurant', '#E65100', 1, now),
      _cat('cat_groceries', 'Groceries', false, 'shopping_basket', '#EF6C00', 2, now,
          parentId: 'cat_food'),
      _cat('cat_dining', 'Dining', false, 'local_dining', '#F57C00', 3, now,
          parentId: 'cat_food'),
      _cat('cat_coffee', 'Coffee & Tea', false, 'coffee', '#6D4C41', 4, now,
          parentId: 'cat_food'),
      _cat('cat_snacks', 'Snacks', false, 'fastfood', '#F9A825', 5, now,
          parentId: 'cat_food'),
      _cat('cat_delivery', 'Food Delivery', false, 'delivery_dining', '#D84315', 6, now,
          parentId: 'cat_food'),

      _cat('cat_transport', 'Transportation', false, 'directions_car', '#1565C0', 7, now),
      _cat('cat_fuel', 'Fuel', false, 'local_gas_station', '#0277BD', 8, now,
          parentId: 'cat_transport'),
      _cat('cat_transit', 'Public Transit', false, 'directions_bus', '#1976D2', 9, now,
          parentId: 'cat_transport'),
      _cat('cat_cab', 'Cab & Ride', false, 'local_taxi', '#0288D1', 10, now,
          parentId: 'cat_transport'),
      _cat('cat_vehicle_maint', 'Vehicle Maintenance', false, 'build', '#455A64', 11, now,
          parentId: 'cat_transport'),

      _cat('cat_education', 'Education', false, 'school', '#283593', 12, now),
      _cat('cat_books_courses', 'Books & Courses', false, 'menu_book', '#3949AB', 13, now,
          parentId: 'cat_education'),
      _cat('cat_tuition', 'Tuition & Fees', false, 'assignment', '#1A237E', 14, now,
          parentId: 'cat_education'),

      _cat('cat_entertainment', 'Entertainment', false, 'movie', '#AD1457', 15, now),
      _cat('cat_games', 'Games', false, 'sports_esports', '#8E24AA', 16, now,
          parentId: 'cat_entertainment'),
      _cat('cat_outings', 'Events & Outings', false, 'celebration', '#D81B60', 17, now,
          parentId: 'cat_entertainment'),

      _cat('cat_shopping', 'Shopping', false, 'shopping_bag', '#6A1B9A', 18, now),
      _cat('cat_clothing', 'Clothing', false, 'checkroom', '#7B1FA2', 19, now,
          parentId: 'cat_shopping'),
      _cat('cat_electronics', 'Electronics', false, 'laptop_mac', '#4527A0', 20, now,
          parentId: 'cat_shopping'),
      _cat('cat_home_supplies', 'Home Supplies', false, 'chair', '#5E35B1', 21, now,
          parentId: 'cat_shopping'),

      _cat('cat_health', 'Healthcare', false, 'favorite', '#C62828', 22, now),
      _cat('cat_medicine', 'Medicine', false, 'medication', '#E53935', 23, now,
          parentId: 'cat_health'),
      _cat('cat_doctor', 'Doctor & Lab', false, 'local_hospital', '#B71C1C', 24, now,
          parentId: 'cat_health'),
      _cat('cat_gym', 'Gym & Fitness', false, 'fitness_center', '#2E7D32', 25, now,
          parentId: 'cat_health'),

      _cat('cat_personal', 'Personal care', false, 'spa', '#00838F', 26, now),
      _cat('cat_bills', 'Bills', false, 'receipt_long', '#455A64', 27, now),
      _cat('cat_electricity', 'Electricity', false, 'electric_bolt', '#F9A825', 28, now,
          parentId: 'cat_bills'),
      _cat('cat_internet', 'Internet & WiFi', false, 'wifi', '#0288D1', 29, now,
          parentId: 'cat_bills'),
      _cat('cat_mobile', 'Mobile & Recharge', false, 'phone_android', '#0097A7', 30, now,
          parentId: 'cat_bills'),

      _cat('cat_subscriptions', 'Subscriptions', false, 'autorenew', '#5E35B1', 31, now),
      _cat('cat_housing', 'Housing', false, 'home', '#4E342E', 32, now),
      _cat('cat_rent', 'Rent', false, 'home', '#5D4037', 33, now,
          parentId: 'cat_housing'),
      _cat('cat_travel', 'Travel', false, 'flight', '#0277BD', 34, now),
      _cat('cat_gifts', 'Gifts', false, 'card_giftcard', '#D81B60', 35, now),
      _cat('cat_family', 'Family & Pets', false, 'family_restroom', '#00796B', 36, now),
      _cat('cat_investments', 'Investments', false, 'trending_up', '#16A36A', 37, now),
      _cat('cat_taxes', 'Taxes & Fees', false, 'percent', '#37474F', 38, now),
      _cat('cat_charity', 'Charity & Donations', false, 'volunteer_activism', '#EC407A', 39, now),
      _cat('cat_other_exp', 'Other', false, 'category', '#546E7A', 40, now),

      // Income categories
      _cat('cat_salary', 'Salary', true, 'work', '#2E7D32', 41, now),
      _cat('cat_freelance', 'Freelance income', true, 'laptop_mac', '#00796B', 42, now),
      _cat('cat_business', 'Business income', true, 'storefront', '#1B5E20', 43, now),
      _cat('cat_dividends', 'Dividends & Interest', true, 'trending_up', '#16A36A', 44, now),
      _cat('cat_refunds', 'Refunds & Cashback', true, 'autorenew', '#0288D1', 45, now),
      _cat('cat_bonus', 'Bonus', true, 'star', '#F9A825', 46, now),
      _cat('cat_gifts_inc', 'Gifts received', true, 'redeem', '#388E3C', 47, now),
      _cat('cat_other_inc', 'Other income', true, 'attach_money', '#43A047', 48, now),
      _cat('cat_friends', 'Friends & Social', false, 'groups', '#D81B60', 49, now),
      _cat('cat_college', 'College & Campus', false, 'school', '#3949AB', 50, now,
          parentId: 'cat_education'),
      _cat('cat_balance_correction', 'Balance Correction', false, 'sync', '#64748B', 51, now),
      _cat('cat_reimbursement', 'Paid Back & Splits', true, 'payments', '#16A36A', 52, now),
    ];

    for (final cat in categories) {
      await into(financeCategories).insert(cat, mode: InsertMode.insertOrIgnore);
    }
  }

  Future<void> seedDefaultLifeCategories() async {
    final now = DateTime.now().toUtc();
    final defaults = <(String id, String name, String icon, String color, int order, String? finId)>[
      ('lcat_pillar_body', 'Body', 'fitness_center', '#EAB308', 1, 'cat_health'),
      ('lcat_pillar_mind', 'Mind', 'self_improvement', '#16A34A', 2, 'cat_books_courses'),
      ('lcat_pillar_career', 'Career', 'work', '#0866FF', 3, 'cat_education'),
      ('lcat_pillar_heart', 'Heart', 'favorite', '#EF4444', 4, 'cat_friends'),
      ('lcat_pillar_life', 'Life', 'public', '#F8FAFC', 5, null),
      ('lcat_health', 'Health', 'favorite', '#EAB308', 10, 'cat_health'),
      ('lcat_fitness', 'Fitness', 'fitness_center', '#EAB308', 11, 'cat_gym'),
      ('lcat_nutrition', 'Nutrition', 'restaurant', '#EAB308', 12, 'cat_food'),
      ('lcat_sleep', 'Sleep', 'bedtime', '#EAB308', 13, null),
      ('lcat_reading', 'Reading', 'menu_book', '#16A34A', 20, 'cat_books_courses'),
      ('lcat_mindfulness', 'Mindfulness', 'self_improvement', '#16A34A', 21, 'cat_personal'),
      ('lcat_journaling', 'Journaling', 'edit_note', '#16A34A', 22, null),
      ('lcat_meditation', 'Meditation', 'spa', '#16A34A', 23, null),
      ('lcat_detox', 'Digital Detox', 'phonelink_off', '#16A34A', 24, null),
      ('lcat_learning', 'Learning', 'school', '#0866FF', 30, 'cat_education'),
      ('lcat_coding', 'Coding', 'code', '#0866FF', 31, null),
      ('lcat_projects', 'Projects', 'rocket_launch', '#0866FF', 32, null),
      ('lcat_business', 'Business', 'storefront', '#0866FF', 33, 'cat_business'),
      ('lcat_ideas', 'Ideas', 'lightbulb', '#0866FF', 34, null),
      ('lcat_social', 'Social', 'groups', '#EF4444', 40, 'cat_friends'),
      ('lcat_family', 'Family', 'family_restroom', '#EF4444', 41, 'cat_family'),
      ('lcat_finance', 'Finance', 'savings', '#F8FAFC', 50, null),
      ('lcat_creativity', 'Creativity', 'palette', '#F8FAFC', 51, null),
      ('lcat_hobbies', 'Hobbies', 'sports_esports', '#F8FAFC', 52, 'cat_entertainment'),
      ('lcat_home', 'Home', 'home', '#F8FAFC', 53, 'cat_housing'),
      ('lcat_travel', 'Travel', 'flight', '#F8FAFC', 54, 'cat_travel'),
      ('lcat_personal', 'Personal', 'spa', '#F8FAFC', 55, 'cat_personal'),
      ('lcat_general', 'General', 'category', '#64748B', 60, null),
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
