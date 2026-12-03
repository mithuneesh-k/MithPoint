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

part 'app_database.g.dart';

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
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor]) : super(executor ?? _openConnection());

  @override
  int get schemaVersion => 3;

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
      },
      beforeOpen: (details) async {
        await customStatement('PRAGMA foreign_keys = ON;');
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
