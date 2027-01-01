import 'dart:math';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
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
    this.skippedToday = false,
    required this.todayProgress,
    required this.completedDateKeys,
    this.skippedDateKeys = const {},
  });

  final Habit habit;
  final int currentStreak;
  final int longestStreak;
  final int totalCompletions;
  final bool completedToday;
  final bool skippedToday;
  final int todayProgress;
  final Set<String> completedDateKeys;
  final Set<String> skippedDateKeys;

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
    this.onImmediateSync,
  });

  final AppDatabase db;
  final ActivityRepository activityRepo;
  final VoidCallback? onImmediateSync;
  static const _uuid = Uuid();
  static const String waterHabitId = 'habit_water_target';

  static bool isScheduledForDate(Habit habit, String dateKey) {
    if (habit.isSystemWater || habit.scheduleType == 'daily') return true;
    final tz = TimezoneService.instance;
    final target = tz.parseDateKey(dateKey);
    if (habit.scheduleType.startsWith('interval:')) {
      final intervalDays =
          max(1, int.tryParse(habit.scheduleType.split(':').last) ?? 1);
      final anchorKey = tz.dateKeyFor(tz.toLocal(habit.createdAt));
      final anchor = tz.parseDateKey(anchorKey);
      final diff = target.difference(anchor).inDays;
      return diff >= 0 && diff % intervalDays == 0;
    }
    final bit = 1 << (target.weekday - 1);
    return (habit.scheduleDaysMask & bit) != 0;
  }

  void _refreshWidgetAsync() {
    Future.microtask(() => WidgetSyncService.instance.refreshStreakWidget());
  }

  Stream<List<Habit>> watchHabits({bool includeInactive = false}) {
    final q = db.select(db.habits);
    if (!includeInactive) {
      q.where((h) => h.isArchived.equals(false));
    }
    q.orderBy([
      (h) => OrderingTerm.asc(h.sortOrder),
      (h) => OrderingTerm.asc(h.createdAt),
    ]);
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
          final habits = await (db.select(db.habits)
                ..orderBy([
                  (h) => OrderingTerm.asc(h.tier),
                  (h) => OrderingTerm.asc(h.sortOrder),
                  (h) => OrderingTerm.asc(h.createdAt),
                ]))
              .get();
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
            final skippedKeys = <String>{};
            var todayProgress = 0;
            for (final c in list) {
              if (c.dateKey == activeDateKey) {
                todayProgress = c.progressValue;
              }
              if (c.progressValue == -1) {
                skippedKeys.add(c.dateKey);
              } else if (c.progressValue >= h.targetValue) {
                completedKeys.add(c.dateKey);
              }
            }
            final (current, longest) =
                _computeStreaks(completedKeys, skippedKeys, activeDateKey);
            return HabitStats(
              habit: h,
              currentStreak: current,
              longestStreak: longest,
              totalCompletions: completedKeys.length,
              completedToday: completedKeys.contains(activeDateKey),
              skippedToday: skippedKeys.contains(activeDateKey),
              todayProgress: todayProgress,
              completedDateKeys: completedKeys,
              skippedDateKeys: skippedKeys,
            );
          }).toList();
        });
  }

  Future<String> createHabit({
    required String name,
    String description = '',
    String categoryName = 'General',
    String scheduleType = 'daily',
    int scheduleDaysMask = 127,
    String habitType = 'binary',
    int targetValue = 1,
    String unit = '',
    int? reminderTimeMinutes,
    int reminderDaysMask = 127,
    int tier = 1,
    String? habitGroupId,
    bool isGroupParent = false,
    String? stackAnchorHabitId,
    String stackCueText = '',
    String colorHex = '#1565C0',
    String iconName = 'check_circle',
  }) async {
    final id = _uuid.v4();
    final now = DateTime.now().toUtc();
    final effectiveTarget = habitType == 'binary' ? 1 : max(1, targetValue);
    final existingHabits = await db.select(db.habits).get();
    final nextOrder = existingHabits.isEmpty
        ? 0
        : existingHabits.map((h) => h.sortOrder).reduce(max) + 1;

    await db.into(db.habits).insert(
          HabitsCompanion.insert(
            id: id,
            name: name.trim(),
            description: Value(description.trim()),
            categoryName: Value(categoryName.trim()),
            scheduleType: Value(scheduleType),
            scheduleDaysMask: Value(scheduleDaysMask),
            habitType: Value(habitType),
            targetValue: Value(effectiveTarget),
            unit: Value(unit.trim()),
            reminderTimeMinutes: Value(reminderTimeMinutes),
            reminderDaysMask: Value(reminderDaysMask),
            tier: Value(tier.clamp(1, 3)),
            habitGroupId: Value(habitGroupId),
            isGroupParent: Value(isGroupParent),
            stackAnchorHabitId: Value(stackAnchorHabitId),
            stackCueText: Value(stackCueText.trim()),
            colorHex: Value(colorHex),
            iconName: Value(iconName),
            sortOrder: Value(nextOrder),
            createdAt: now,
            updatedAt: now,
          ),
        );
    if (reminderTimeMinutes != null) {
      await NotificationService.instance.scheduleDailyHabitReminder(
        habitId: id,
        habitName: name.trim(),
        minutesFromMidnight: reminderTimeMinutes,
        scheduleDaysMask: reminderDaysMask,
      );
    }
    await WidgetSyncService.instance.refreshStreakWidget();
    onImmediateSync?.call();
    return id;
  }

  Future<void> updateHabit({
    required String id,
    required String name,
    String description = '',
    String categoryName = 'General',
    String scheduleType = 'daily',
    int scheduleDaysMask = 127,
    String habitType = 'binary',
    int targetValue = 1,
    String unit = '',
    int? reminderTimeMinutes,
    int reminderDaysMask = 127,
    int tier = 1,
    String? habitGroupId,
    bool isGroupParent = false,
    String? stackAnchorHabitId,
    String stackCueText = '',
    String colorHex = '#1565C0',
    String iconName = 'check_circle',
    bool isArchived = false,
  }) async {
    final effectiveTarget = habitType == 'binary' ? 1 : max(1, targetValue);
    await (db.update(db.habits)..where((h) => h.id.equals(id))).write(
      HabitsCompanion(
        name: Value(name.trim()),
        description: Value(description.trim()),
        categoryName: Value(categoryName.trim()),
        scheduleType: Value(scheduleType),
        scheduleDaysMask: Value(scheduleDaysMask),
        habitType: Value(habitType),
        targetValue: Value(effectiveTarget),
        unit: Value(unit.trim()),
        reminderTimeMinutes: Value(reminderTimeMinutes),
        reminderDaysMask: Value(reminderDaysMask),
        tier: Value(tier.clamp(1, 3)),
        habitGroupId: Value(habitGroupId),
        isGroupParent: Value(isGroupParent),
        stackAnchorHabitId: Value(stackAnchorHabitId),
        stackCueText: Value(stackCueText.trim()),
        colorHex: Value(colorHex),
        iconName: Value(iconName),
        isArchived: Value(isArchived),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
    if (reminderTimeMinutes != null && !isArchived) {
      await NotificationService.instance.scheduleDailyHabitReminder(
        habitId: id,
        habitName: name.trim(),
        minutesFromMidnight: reminderTimeMinutes,
        scheduleDaysMask: reminderDaysMask,
      );
    } else {
      await NotificationService.instance.cancelHabitReminder(id);
    }
    await WidgetSyncService.instance.refreshStreakWidget();
    onImmediateSync?.call();
  }

  Future<void> setHabitActive(String id, bool active) async {
    await (db.update(db.habits)..where((h) => h.id.equals(id))).write(
      HabitsCompanion(
        isArchived: Value(!active),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
    _refreshWidgetAsync();
  }

  Future<void> reorderHabits(List<String> orderedIds) async {
    final now = DateTime.now().toUtc();
    await db.transaction(() async {
      for (var i = 0; i < orderedIds.length; i++) {
        await (db.update(db.habits)..where((h) => h.id.equals(orderedIds[i])))
            .write(
          HabitsCompanion(
            sortOrder: Value(i),
            updatedAt: Value(now),
          ),
        );
      }
    });
    onImmediateSync?.call();
  }

  Future<void> moveHabit(String habitId, int delta) async {
    final active = await (db.select(db.habits)
          ..where((h) => h.isArchived.equals(false))
          ..orderBy([
            (h) => OrderingTerm.asc(h.sortOrder),
            (h) => OrderingTerm.asc(h.createdAt),
          ]))
        .get();
    final idx = active.indexWhere((h) => h.id == habitId);
    final nextIdx = idx + delta;
    if (idx < 0 || nextIdx < 0 || nextIdx >= active.length) return;
    final reordered = active.map((h) => h.id).toList();
    final moved = reordered.removeAt(idx);
    reordered.insert(nextIdx, moved);
    await reorderHabits(reordered);
  }

  Future<void> deleteHabit(String id) async {
    if (id == waterHabitId) return; // Protect system water habit
    final comps = await (db.select(db.habitCompletions)
          ..where((c) => c.habitId.equals(id)))
        .get();
    await db.transaction(() async {
      for (final c in comps) {
        await activityRepo.deleteByReference(
            ActivityEventType.habitCompleted, c.id);
      }
      await (db.delete(db.habits)..where((h) => h.id.equals(id))).go();
    });
    await NotificationService.instance.cancelHabitReminder(id);
    await WidgetSyncService.instance.refreshStreakWidget();
    onImmediateSync?.call();
  }

  Future<int> setHabitsTierBatch(List<String> ids, int tier) async {
    final cleanIds = ids.toSet().toList();
    if (cleanIds.isEmpty) return 0;
    final safeTier = tier.clamp(1, 3);
    await (db.update(db.habits)..where((h) => h.id.isIn(cleanIds))).write(
      HabitsCompanion(
        tier: Value(safeTier),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
    onImmediateSync?.call();
    return cleanIds.length;
  }

  Future<int> deleteHabitsBatch(List<String> ids) async {
    final deletable = ids.where((id) => id != waterHabitId).toSet().toList();
    if (deletable.isEmpty) return 0;
    final comps = await (db.select(db.habitCompletions)
          ..where((c) => c.habitId.isIn(deletable)))
        .get();
    await db.transaction(() async {
      for (final c in comps) {
        await activityRepo.deleteByReference(
            ActivityEventType.habitCompleted, c.id);
      }
      await (db.delete(db.habits)..where((h) => h.id.isIn(deletable))).go();
    });
    for (final id in deletable) {
      await NotificationService.instance.cancelHabitReminder(id);
    }
    await WidgetSyncService.instance.refreshStreakWidget();
    onImmediateSync?.call();
    return deletable.length;
  }

  /// Cycles a binary habit on [dateKey]: Unchecked -> Done -> Skipped (-) -> Unchecked.
  Future<bool> toggleHabitCompletion({
    required String habitId,
    required String dateKey,
    DateTime? completedAt,
    bool allowSkipCycle = true,
  }) async {
    final habit = await (db.select(db.habits)
          ..where((h) => h.id.equals(habitId)))
        .getSingleOrNull();
    if (habit == null) return false;

    if (habit.habitType == 'measurable') {
      final existing = await (db.select(db.habitCompletions)
            ..where((c) => c.habitId.equals(habitId) & c.dateKey.equals(dateKey)))
          .getSingleOrNull();
      final next = (existing?.progressValue ?? 0) >= habit.targetValue
          ? 0
          : habit.targetValue;
      await setMeasurableProgress(
        habitId: habitId,
        dateKey: dateKey,
        progressValue: next,
        completedAt: completedAt,
      );
      return next >= habit.targetValue;
    }

    final existing = await (db.select(db.habitCompletions)
          ..where((c) => c.habitId.equals(habitId) & c.dateKey.equals(dateKey)))
        .getSingleOrNull();

    if (existing != null) {
      if (allowSkipCycle && existing.progressValue >= 1) {
        // Done -> Skipped (-1): preserves streak without incrementing
        final when = (completedAt ?? TimezoneService.instance.now()).toUtc();
        await db.transaction(() async {
          await (db.update(db.habitCompletions)
                ..where((c) => c.id.equals(existing.id)))
              .write(
            HabitCompletionsCompanion(
              progressValue: const Value(-1),
              completedAt: Value(when),
            ),
          );
          await activityRepo.deleteByReference(
            ActivityEventType.habitCompleted,
            existing.id,
          );
        });
        _refreshWidgetAsync();
        onImmediateSync?.call();
        return false;
      }

      await db.transaction(() async {
        await (db.delete(db.habitCompletions)
              ..where((c) => c.id.equals(existing.id)))
            .go();
        await activityRepo.deleteByReference(
          ActivityEventType.habitCompleted,
          existing.id,
        );
      });
      _refreshWidgetAsync();
      onImmediateSync?.call();
      return false;
    } else {
      final compId = _uuid.v4();
      final when = (completedAt ?? TimezoneService.instance.now()).toUtc();
      await db.transaction(() async {
        await db.into(db.habitCompletions).insert(
              HabitCompletionsCompanion.insert(
                id: compId,
                habitId: habitId,
                dateKey: dateKey,
                completedAt: when,
                progressValue: const Value(1),
              ),
            );
        await activityRepo.recordEvent(
          type: ActivityEventType.habitCompleted,
          occurredAt: when,
          dateKey: dateKey,
          referenceId: compId,
          metadata: {'habitId': habitId},
        );
      });
      await _checkGroupAutoCompletion(habit, dateKey, when);
      _refreshWidgetAsync();
      onImmediateSync?.call();
      return true;
    }
  }

  Future<void> _checkGroupAutoCompletion(
      Habit habit, String dateKey, DateTime when) async {
    final groupId = habit.habitGroupId;
    if (groupId == null || groupId.isEmpty) return;
    final members = await (db.select(db.habits)
          ..where((h) => h.habitGroupId.equals(groupId) & h.isArchived.equals(false)))
        .get();
    if (members.isEmpty) return;
    final dayCompletions = await (db.select(db.habitCompletions)
          ..where((c) => c.dateKey.equals(dateKey)))
        .get();
    final compMap = {for (final c in dayCompletions) c.habitId: c.progressValue};
    final allDone = members.every((m) => (compMap[m.id] ?? 0) >= m.targetValue);
    if (!allDone) return;
    final parentDone = (compMap[groupId] ?? 0) >= 1;
    if (parentDone) return;
    final compId = _uuid.v4();
    await db.into(db.habitCompletions).insert(
          HabitCompletionsCompanion.insert(
            id: compId,
            habitId: groupId,
            dateKey: dateKey,
            completedAt: when,
            progressValue: const Value(1),
          ),
        );
    await activityRepo.recordEvent(
      type: ActivityEventType.habitCompleted,
      occurredAt: when,
      dateKey: dateKey,
      referenceId: compId,
      metadata: {'habitId': groupId, 'autoFromGroup': true},
    );
  }

  Stream<List<HabitScorecardData>> watchScorecard() {
    return (db.select(db.habitScorecard)
          ..orderBy([
            (s) => OrderingTerm.asc(s.sortOrder),
            (s) => OrderingTerm.asc(s.createdAt),
          ]))
        .watch();
  }

  Future<void> addScorecardItem({
    required String title,
    required String rating,
    String categoryName = 'General',
    String pillar = 'Life',
    String notes = '',
  }) async {
    final now = DateTime.now().toUtc();
    await db.into(db.habitScorecard).insert(
          HabitScorecardCompanion.insert(
            id: _uuid.v4(),
            title: title.trim(),
            rating: Value(rating == '-' ? '-' : '+'),
            categoryName: Value(categoryName),
            pillar: Value(pillar),
            notes: Value(notes.trim()),
            createdAt: now,
            updatedAt: now,
          ),
        );
    onImmediateSync?.call();
  }

  Future<void> updateScorecardRating(String id, String rating) async {
    await (db.update(db.habitScorecard)..where((s) => s.id.equals(id))).write(
      HabitScorecardCompanion(
        rating: Value(rating == '-' ? '-' : '+'),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
    onImmediateSync?.call();
  }

  Future<void> deleteScorecardItem(String id) async {
    await (db.delete(db.habitScorecard)..where((s) => s.id.equals(id))).go();
    onImmediateSync?.call();
  }

  Future<Habit?> _ensureWaterHabitExists() async {
    final existing = await (db.select(db.habits)
          ..where((h) => h.id.equals(waterHabitId)))
        .getSingleOrNull();
    if (existing != null) return existing;
    final now = DateTime.now().toUtc();
    await db.into(db.habits).insertOnConflictUpdate(
          HabitsCompanion.insert(
            id: waterHabitId,
            name: 'Water Target',
            description: const Value('Daily hydration goal'),
            categoryName: const Value('Health'),
            scheduleType: const Value('daily'),
            scheduleDaysMask: const Value(127),
            habitType: const Value('measurable'),
            targetValue: const Value(3000),
            unit: const Value('ml'),
            isSystemWater: const Value(true),
            colorHex: const Value('#0284C7'),
            iconName: const Value('droplets'),
            createdAt: now,
            updatedAt: now,
          ),
        );
    return (db.select(db.habits)..where((h) => h.id.equals(waterHabitId)))
        .getSingleOrNull();
  }

  /// Sets or increments progress for a measurable habit (including Water Target).
  /// Only emits HABIT_COMPLETED when [progressValue] >= habit.targetValue.
  Future<void> setMeasurableProgress({
    required String habitId,
    required String dateKey,
    required int progressValue,
    DateTime? completedAt,
  }) async {
    var habit = await (db.select(db.habits)
          ..where((h) => h.id.equals(habitId)))
        .getSingleOrNull();
    if (habit == null && habitId == waterHabitId) {
      habit = await _ensureWaterHabitExists();
    }
    if (habit == null) return;

    final clamped = max(0, progressValue);
    final when = (completedAt ?? TimezoneService.instance.now()).toUtc();

    final existing = await (db.select(db.habitCompletions)
          ..where((c) => c.habitId.equals(habitId) & c.dateKey.equals(dateKey)))
        .getSingleOrNull();

    await db.transaction(() async {
      if (clamped == 0) {
        if (existing != null) {
          await (db.delete(db.habitCompletions)
                ..where((c) => c.id.equals(existing.id)))
              .go();
          await activityRepo.deleteByReference(
            ActivityEventType.habitCompleted,
            existing.id,
          );
        }
        return;
      }

      final compId = existing?.id ?? _uuid.v4();
      if (existing == null) {
        await db.into(db.habitCompletions).insert(
              HabitCompletionsCompanion.insert(
                id: compId,
                habitId: habitId,
                dateKey: dateKey,
                completedAt: when,
                progressValue: Value(clamped),
              ),
            );
      } else {
        await (db.update(db.habitCompletions)
              ..where((c) => c.id.equals(existing.id)))
            .write(
          HabitCompletionsCompanion(
            progressValue: Value(clamped),
            completedAt: Value(when),
          ),
        );
      }

      if (clamped >= habit!.targetValue) {
        await activityRepo.recordEvent(
          type: ActivityEventType.habitCompleted,
          occurredAt: when,
          dateKey: dateKey,
          referenceId: compId,
          metadata: {'habitId': habitId, 'progressValue': clamped},
        );
      } else {
        await activityRepo.deleteByReference(
          ActivityEventType.habitCompleted,
          compId,
        );
      }
    });

    _refreshWidgetAsync();
  }

  Future<void> addMeasurableDelta({
    required String habitId,
    required String dateKey,
    required int delta,
    DateTime? completedAt,
  }) async {
    final existing = await (db.select(db.habitCompletions)
          ..where((c) => c.habitId.equals(habitId) & c.dateKey.equals(dateKey)))
        .getSingleOrNull();
    final next = max(0, (existing?.progressValue ?? 0) + delta);
    await setMeasurableProgress(
      habitId: habitId,
      dateKey: dateKey,
      progressValue: next,
      completedAt: completedAt,
    );
  }

  // ---- Water Tracking (Single Source of Truth via habit_water_target) ----

  Stream<WaterStatus> watchWaterStatus(String dateKey) {
    final habitStream = (db.select(db.habits)
          ..where((h) => h.id.equals(waterHabitId)))
        .watchSingleOrNull();
    return habitStream.asyncExpand((habit) {
      final target = habit?.targetValue ?? 3000;
      return (db.select(db.habitCompletions)
            ..where(
                (c) => c.habitId.equals(waterHabitId) & c.dateKey.equals(dateKey)))
          .watchSingleOrNull()
          .map((comp) {
        final consumed = comp?.progressValue ?? 0;
        return WaterStatus(
          consumedMl: consumed,
          targetMl: target,
          isTargetReached: consumed >= target,
        );
      });
    });
  }

  Future<WaterStatus> getWaterStatus(String dateKey) async {
    final habit = await (db.select(db.habits)
          ..where((h) => h.id.equals(waterHabitId)))
        .getSingleOrNull();
    final target = habit?.targetValue ?? 3000;
    final comp = await (db.select(db.habitCompletions)
          ..where(
              (c) => c.habitId.equals(waterHabitId) & c.dateKey.equals(dateKey)))
        .getSingleOrNull();
    final consumed = comp?.progressValue ?? 0;
    return WaterStatus(
      consumedMl: consumed,
      targetMl: target,
      isTargetReached: consumed >= target,
    );
  }

  Future<void> addWater(String dateKey, int deltaMl) async {
    await addMeasurableDelta(
      habitId: waterHabitId,
      dateKey: dateKey,
      delta: deltaMl,
    );
  }

  Future<void> setWaterConsumed(String dateKey, int totalMl) async {
    await setMeasurableProgress(
      habitId: waterHabitId,
      dateKey: dateKey,
      progressValue: max(0, totalMl),
    );
  }

  Future<void> setWaterTarget(int targetMl) async {
    await _ensureWaterHabitExists();
    final clamped = max(250, targetMl);
    await (db.update(db.habits)..where((h) => h.id.equals(waterHabitId))).write(
      HabitsCompanion(
        targetValue: Value(clamped),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
    _refreshWidgetAsync();
  }

  (int current, int longest) _computeStreaks(
    Set<String> completedKeys,
    Set<String> skippedKeys,
    String anchorDateKey,
  ) {
    if (completedKeys.isEmpty) return (0, 0);
    final tz = TimezoneService.instance;

    var current = 0;
    var cursor = tz.parseDateKey(anchorDateKey);
    if (!completedKeys.contains(anchorDateKey) &&
        !skippedKeys.contains(anchorDateKey)) {
      cursor = cursor.subtract(const Duration(days: 1));
    }
    while (true) {
      final k = tz.dateKeyFor(cursor);
      if (completedKeys.contains(k)) {
        current++;
      } else if (!skippedKeys.contains(k)) {
        break;
      }
      cursor = cursor.subtract(const Duration(days: 1));
    }

    final allKeys = <String>{...completedKeys, ...skippedKeys};
    final sorted = allKeys.map(tz.parseDateKey).toList()..sort();
    var longest = 0;
    var run = 0;
    DateTime? prev;
    for (final d in sorted) {
      final k = tz.dateKeyFor(d);
      if (prev != null && d.difference(prev).inDays == 1) {
        if (completedKeys.contains(k)) run++;
      } else {
        run = completedKeys.contains(k) ? 1 : 0;
      }
      if (run > longest) longest = run;
      prev = d;
    }

    return (current, longest);
  }
}
