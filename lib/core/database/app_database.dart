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
