import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mithpoint/core/database/app_database.dart';
import 'package:mithpoint/core/events/activity_repository.dart';
import 'package:mithpoint/core/services/preferences_service.dart';
import 'package:mithpoint/core/services/timezone_service.dart';
import 'package:mithpoint/core/utils/category_icons.dart';
import 'package:mithpoint/features/export/data/export_service.dart';
import 'package:mithpoint/features/finance/data/finance_repository.dart';
import 'package:mithpoint/features/focus/data/focus_repository.dart';
import 'package:mithpoint/features/focus/data/focus_timer_controller.dart';
import 'package:mithpoint/features/habits/data/habits_repository.dart';
import 'package:mithpoint/features/journal/data/journal_repository.dart';
import 'package:mithpoint/features/learnings/data/learning_repository.dart';
import 'package:mithpoint/features/lifestyle/data/lifestyle_repository.dart';
import 'package:mithpoint/features/people/data/people_repository.dart';
import 'package:mithpoint/features/people/data/vcf_parser.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDatabase db;
  late ActivityRepository activityRepo;
  late FinanceRepository financeRepo;
  late HabitsRepository habitsRepo;
  late JournalRepository journalRepo;
  late FocusRepository focusRepo;
  late LifestyleRepository lifestyleRepo;
  late LearningRepository learningRepo;
  late PeopleRepository peopleRepo;

  setUp(() {
    TimezoneService.instance.initialize('Asia/Kolkata');
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase(NativeDatabase.memory());
    activityRepo = ActivityRepository(db);
    financeRepo = FinanceRepository(db: db, activityRepo: activityRepo);
    habitsRepo = HabitsRepository(db: db, activityRepo: activityRepo);
    journalRepo = JournalRepository(db: db, activityRepo: activityRepo);
    focusRepo = FocusRepository(db: db, activityRepo: activityRepo);
    lifestyleRepo = LifestyleRepository(db);
    learningRepo = LearningRepository(db);
    peopleRepo = PeopleRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  test('Habit stream updates immediately on toggle and uncheck', () async {
    const dk = '2026-12-14';
    final habitId = await habitsRepo.createHabit(name: 'Meditation');

    final emitted = <bool>[];
    final sub = habitsRepo.watchHabitsWithStats(dk).listen((stats) {
      final h = stats.where((s) => s.habit.id == habitId).firstOrNull;
      if (h != null) emitted.add(h.completedToday);
    });

