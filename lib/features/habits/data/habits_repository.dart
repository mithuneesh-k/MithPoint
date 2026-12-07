import 'dart:math';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../../../core/events/activity_event_model.dart';
import '../../../core/events/activity_repository.dart';
import '../../../core/services/notification_service.dart';
import '../../../core/services/timezone_service.dart';
import '../../../core/services/widget_sync_service.dart';

class HabitStats {
  const HabitStats({
    required this.habit,
    required this.currentStreak,
    required this.longestStreak,
    required this.totalCompletions,
    required this.completedToday,
    required this.todayProgress,
    required this.completedDateKeys,
  });

  final Habit habit;
  final int currentStreak;
  final int longestStreak;
  final int totalCompletions;
  final bool completedToday;
  final int todayProgress;
  final Set<String> completedDateKeys;

  bool get isMeasurable => habit.habitType == 'measurable';
  double get todayRatio => habit.targetValue <= 0
      ? (completedToday ? 1.0 : 0.0)
      : (todayProgress / habit.targetValue).clamp(0.0, 1.0);
}

class WaterStatus {
  const WaterStatus({
    required this.consumedMl,
    required this.targetMl,
    required this.isTargetReached,
  });

  final int consumedMl;
  final int targetMl;
  final bool isTargetReached;

  double get ratio => targetMl <= 0 ? 0.0 : (consumedMl / targetMl).clamp(0.0, 1.0);
}

class HabitsRepository {
  HabitsRepository({
    required this.db,
    required this.activityRepo,
  });

  final AppDatabase db;
  final ActivityRepository activityRepo;
  static const _uuid = Uuid();
  static const String waterHabitId = 'habit_water_target';

  Stream<List<Habit>> watchHabits({bool includeInactive = false}) {
    final q = db.select(db.habits);
    if (!includeInactive) {
      q.where((h) => h.isArchived.equals(false));
    }
    q.orderBy([(h) => OrderingTerm.asc(h.createdAt)]);
    return q.watch();
  }

  Stream<List<HabitStats>> watchHabitsWithStats(
    String activeDateKey, {
    bool includeInactive = false,
  }) {
    // Watch BOTH habits and habitCompletions so any check/uncheck immediately
    // updates both HabitsScreen and Daily Journal in real time.
    return db
        .customSelect(
          'SELECT 1',
          readsFrom: {db.habits, db.habitCompletions},
        )
        .watch()
        .asyncMap((_) async {
          final habits = await db.select(db.habits).get();
          final listHabits = includeInactive
              ? habits
              : habits.where((h) => !h.isArchived).toList();
          final completions = await db.select(db.habitCompletions).get();
          final byHabit = <String, List<HabitCompletion>>{};
          for (final c in completions) {
            byHabit.putIfAbsent(c.habitId, () => []).add(c);
          }

          return listHabits.map((h) {
            final list = byHabit[h.id] ?? const [];
            final completedKeys = <String>{};
            var todayProgress = 0;
            for (final c in list) {
              if (c.dateKey == activeDateKey) {
                todayProgress = c.progressValue;
              }
              if (c.progressValue >= h.targetValue) {
                completedKeys.add(c.dateKey);
              }
            }
            final (current, longest) =
                _computeStreaks(completedKeys, activeDateKey);
            return HabitStats(
              habit: h,
              currentStreak: current,
              longestStreak: longest,
              totalCompletions: completedKeys.length,
              completedToday: completedKeys.contains(activeDateKey),
              todayProgress: todayProgress,
              completedDateKeys: completedKeys,
            );
          }).toList();
        });
  }

  Future<String> createHabit({
    required String name,
    String description = '',
    String categoryName = 'General',
