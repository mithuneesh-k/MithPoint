import 'dart:convert';
import 'dart:math';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../../../core/services/timezone_service.dart';

class CategoryZoneAnalytics {
  const CategoryZoneAnalytics({
    required this.category,
    required this.habitCount,
    required this.habitRate7d,
    required this.habitRatePrev7d,
    required this.habitRate30d,
    required this.bestStreak,
    required this.taskTotal,
    required this.taskDone,
    required this.taskDone7d,
    required this.focusMinutes7d,
    required this.focusMinutesPrev7d,
    required this.focusMinutesTotal,
    required this.learningCount,
    required this.financeSpent30dMinor,
    required this.linkedFinanceCategoryName,
    required this.avgMoodOnActiveDays,
    required this.zoneScore,
    required this.improvementDelta,
    required this.dailyPulse14d,
    required this.insight,
  });

  final LifeCategory category;
  final int habitCount;
  final double habitRate7d; // 0..1
  final double habitRatePrev7d; // 0..1
  final double habitRate30d; // 0..1
  final int bestStreak;
  final int taskTotal;
  final int taskDone;
  final int taskDone7d;
  final int focusMinutes7d;
  final int focusMinutesPrev7d;
  final int focusMinutesTotal;
  final int learningCount;
  final int financeSpent30dMinor;
  final String? linkedFinanceCategoryName;
  final double? avgMoodOnActiveDays;
  final int zoneScore; // 0..100
  final int improvementDelta; // percentage points vs prev 7d
  final List<double> dailyPulse14d; // 14 days oldest->newest, 0..1
  final String insight;

  bool get hasAnyActivity =>
      habitCount > 0 ||
      taskTotal > 0 ||
      focusMinutesTotal > 0 ||
      learningCount > 0 ||
      financeSpent30dMinor > 0;
}

class CategoryRepository {
  CategoryRepository(this.db, {this.onImmediateSync});

  final AppDatabase db;
  final VoidCallback? onImmediateSync;
  static const _uuid = Uuid();

  static const List<String> paletteColors = [
    '#1565C0',
    '#0288D1',
    '#2E7D32',
    '#00796B',
    '#6A1B9A',
    '#E65100',
    '#C62828',
    '#546E7A',
  ];

  Stream<List<LifeCategory>> watchCategories() {
    return (db.select(db.lifeCategories)
          ..orderBy([
            (c) => OrderingTerm.asc(c.sortOrder),
            (c) => OrderingTerm.asc(c.name),
          ]))
        .watch();
  }

  Future<List<LifeCategory>> getCategories() {
    return (db.select(db.lifeCategories)
          ..orderBy([
            (c) => OrderingTerm.asc(c.sortOrder),
            (c) => OrderingTerm.asc(c.name),
          ]))
        .get();
  }

  /// Ensures a category with [name] exists in `LifeCategories` (case-insensitive)
  /// and returns its canonical name.
  Future<String> ensureCategory(
    String name, {
    String iconName = 'category',
    String? colorHex,
    String? linkedFinanceCategoryId,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return 'General';

    final existing = await getCategories();
    for (final c in existing) {
      if (c.name.toLowerCase() == trimmed.toLowerCase()) {
        return c.name;
      }
    }

    final now = DateTime.now().toUtc();
    final nextOrder = existing.isEmpty
        ? 0
        : existing.map((c) => c.sortOrder).reduce(max) + 1;
    final pickedColor =
        colorHex ?? paletteColors[existing.length % paletteColors.length];

    await db.into(db.lifeCategories).insert(
          LifeCategoriesCompanion.insert(
            id: _uuid.v4(),
            name: trimmed,
            iconName: Value(iconName),
            colorHex: Value(pickedColor),
            sortOrder: Value(nextOrder),
            linkedFinanceCategoryId: Value(linkedFinanceCategoryId),
            createdAt: now,
            updatedAt: now,
          ),
        );
    onImmediateSync?.call();
    return trimmed;
  }

  Future<void> updateCategory({
    required String id,
    required String name,
    required String iconName,
    required String colorHex,
    String? linkedFinanceCategoryId,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;

    final current = await (db.select(db.lifeCategories)
          ..where((c) => c.id.equals(id)))
        .getSingleOrNull();
    if (current == null) return;

    final oldName = current.name;
    final now = DateTime.now().toUtc();

    await db.transaction(() async {
      await (db.update(db.lifeCategories)..where((c) => c.id.equals(id))).write(
        LifeCategoriesCompanion(
          name: Value(trimmed),
          iconName: Value(iconName),
          colorHex: Value(colorHex),
          linkedFinanceCategoryId: Value(linkedFinanceCategoryId),
          updatedAt: Value(now),
        ),
      );

      // Interlink cascade: update references across Habits, Tasks, Learning, Focus
      if (oldName != trimmed) {
        await (db.update(db.habits)
              ..where((h) => h.categoryName.equals(oldName)))
            .write(HabitsCompanion(
          categoryName: Value(trimmed),
          updatedAt: Value(now),
        ));
        await (db.update(db.tasks)
              ..where((t) => t.categoryName.equals(oldName)))
            .write(TasksCompanion(
          categoryName: Value(trimmed),
          updatedAt: Value(now),
        ));
        await (db.update(db.learningResources)
              ..where((l) => l.category.equals(oldName)))
            .write(LearningResourcesCompanion(
          category: Value(trimmed),
          updatedAt: Value(now),
        ));
        await (db.update(db.focusSessions)
              ..where((f) => f.categoryName.equals(oldName)))
            .write(FocusSessionsCompanion(
          categoryName: Value(trimmed),
        ));
      }
    });
    onImmediateSync?.call();
  }

  Future<void> deleteCategory(String id) async {
    await (db.delete(db.lifeCategories)..where((c) => c.id.equals(id))).go();
    onImmediateSync?.call();
  }

  /// Syncs any category names used in Habits, Tasks, Learning, or Focus into
  /// `LifeCategories` so dynamic categories are always up to date.
  Future<void> syncDiscoveredCategories() async {
    final habits = await db.select(db.habits).get();
    final tasks = await db.select(db.tasks).get();
    final learnings = await db.select(db.learningResources).get();
    final focus = await db.select(db.focusSessions).get();

    final names = <String>{
      for (final h in habits)
        if (h.categoryName.trim().isNotEmpty) h.categoryName.trim(),
      for (final t in tasks)
        if (t.categoryName.trim().isNotEmpty) t.categoryName.trim(),
      for (final l in learnings)
        if (l.category.trim().isNotEmpty) l.category.trim(),
      for (final f in focus)
        if (f.categoryName.trim().isNotEmpty) f.categoryName.trim(),
    };

    for (final name in names) {
      await ensureCategory(name);
    }
  }

  Stream<List<CategoryZoneAnalytics>> watchCategoryZoneAnalytics(
      String activeDateKey) {
    return db.customSelect(
      'SELECT 1',
      readsFrom: {
        db.lifeCategories,
        db.habits,
        db.habitCompletions,
        db.tasks,
        db.focusSessions,
        db.learningResources,
        db.financeCategories,
        db.transactions,
        db.journalEntries,
      },
    ).watch().asyncMap((_) => _computeAnalytics(activeDateKey));
  }

  Future<List<CategoryZoneAnalytics>> _computeAnalytics(
      String activeDateKey) async {
    await syncDiscoveredCategories();

    final categories = await getCategories();
    final habits =
        await (db.select(db.habits)..where((h) => h.isArchived.equals(false)))
            .get();
    final completions = await db.select(db.habitCompletions).get();
    final tasks = await db.select(db.tasks).get();
    final focusSessions = await db.select(db.focusSessions).get();
    final learnings = await db.select(db.learningResources).get();
    final finCategories = await db.select(db.financeCategories).get();
    final transactions = await db.select(db.transactions).get();
    final journalEntries = await db.select(db.journalEntries).get();

    final tz = TimezoneService.instance;
    final anchor = tz.parseDateKey(activeDateKey);
    final last7Keys = {
      for (var i = 0; i < 7; i++)
        tz.dateKeyFor(anchor.subtract(Duration(days: i))),
    };
    final prev7Keys = {
      for (var i = 7; i < 14; i++)
        tz.dateKeyFor(anchor.subtract(Duration(days: i))),
    };
    final last14Keys = [
      for (var i = 13; i >= 0; i--)
        tz.dateKeyFor(anchor.subtract(Duration(days: i))),
    ];
    final last30Keys = {
      for (var i = 0; i < 30; i++)
        tz.dateKeyFor(anchor.subtract(Duration(days: i))),
    };

    // Index habit completions by habitId -> Set<dateKey>
    final completedByHabit = <String, Set<String>>{};
    final habitById = <String, Habit>{for (final h in habits) h.id: h};
    for (final c in completions) {
      final h = habitById[c.habitId];
      if (h != null && c.progressValue >= h.targetValue) {
        completedByHabit.putIfAbsent(c.habitId, () => {}).add(c.dateKey);
      }
    }

    // Index tasks by id for focus->task->category resolution
    final taskById = <String, Task>{for (final t in tasks) t.id: t};
    // Index habits by lowercase name for focus->label->category resolution
    final habitCatByName = <String, String>{
      for (final h in habits) h.name.trim().toLowerCase(): h.categoryName.trim(),
    };
    final finCatById = <String, FinanceCategory>{
      for (final fc in finCategories) fc.id: fc,
    };

    final results = <CategoryZoneAnalytics>[];

    for (final cat in categories) {
      final catLower = cat.name.trim().toLowerCase();

      // 1. Habits in this category
      final catHabits = habits
          .where((h) => h.categoryName.trim().toLowerCase() == catLower)
          .toList();
      final habitCount = catHabits.length;

      double rate7d = 0;
      double ratePrev7d = 0;
      double rate30d = 0;
      int bestStreak = 0;
      final activeCategoryDateKeys = <String>{};

      if (habitCount > 0) {
        var hits7 = 0;
        var hitsPrev7 = 0;
        var hits30 = 0;
        for (final h in catHabits) {
          final keys = completedByHabit[h.id] ?? const <String>{};
          activeCategoryDateKeys.addAll(keys);
          hits7 += keys.where(last7Keys.contains).length;
          hitsPrev7 += keys.where(prev7Keys.contains).length;
          hits30 += keys.where(last30Keys.contains).length;
          final streak = _longestStreak(keys);
          if (streak > bestStreak) bestStreak = streak;
        }
        rate7d = hits7 / (habitCount * 7);
        ratePrev7d = hitsPrev7 / (habitCount * 7);
        rate30d = hits30 / (habitCount * 30);
      }

      // 2. Tasks in this category
      final catTasks = tasks
          .where((t) => t.categoryName.trim().toLowerCase() == catLower)
          .toList();
      final taskTotal = catTasks.length;
      final taskDone = catTasks.where((t) => t.isCompleted).length;
      final taskDone7d = catTasks
          .where((t) =>
              t.isCompleted &&
              t.completedDateKey != null &&
              last7Keys.contains(t.completedDateKey))
          .length;
      final taskDonePrev7d = catTasks
          .where((t) =>
              t.isCompleted &&
              t.completedDateKey != null &&
              prev7Keys.contains(t.completedDateKey))
          .length;

      // 3. Focus Sessions in this category (direct categoryName, linked task, or habit label match)
      var focusSec7d = 0;
      var focusSecPrev7d = 0;
      var focusSecTotal = 0;
      final focusSecByDay = <String, int>{};

      for (final f in focusSessions) {
        String? resolvedCat;
        if (f.categoryName.trim().isNotEmpty) {
          resolvedCat = f.categoryName.trim().toLowerCase();
        } else if (f.taskId != null && taskById.containsKey(f.taskId)) {
          resolvedCat = taskById[f.taskId]!.categoryName.trim().toLowerCase();
        } else {
          resolvedCat = habitCatByName[f.label.trim().toLowerCase()];
        }

        if (resolvedCat == catLower) {
          focusSecTotal += f.actualDurationSeconds;
          activeCategoryDateKeys.add(f.dateKey);
          focusSecByDay[f.dateKey] =
              (focusSecByDay[f.dateKey] ?? 0) + f.actualDurationSeconds;
          if (last7Keys.contains(f.dateKey)) {
            focusSec7d += f.actualDurationSeconds;
          } else if (prev7Keys.contains(f.dateKey)) {
            focusSecPrev7d += f.actualDurationSeconds;
          }
        }
      }

      final focusMin7d = focusSec7d ~/ 60;
      final focusMinPrev7d = focusSecPrev7d ~/ 60;
      final focusMinTotal = focusSecTotal ~/ 60;

      // 4. Learning resources
      final learningCount = learnings
          .where((l) => l.category.trim().toLowerCase() == catLower)
          .length;

      // 5. Finance link (explicit linkedFinanceCategoryId or matching name)
      FinanceCategory? linkedFin;
      if (cat.linkedFinanceCategoryId != null) {
        linkedFin = finCatById[cat.linkedFinanceCategoryId];
      }
      linkedFin ??= finCategories.cast<FinanceCategory?>().firstWhere(
            (fc) => fc!.name.trim().toLowerCase() == catLower,
            orElse: () => null,
          );

      var financeSpent30dMinor = 0;
      if (linkedFin != null) {
        for (final tx in transactions) {
          if (tx.type == 'expense' &&
              tx.categoryId == linkedFin.id &&
              last30Keys.contains(tx.dateKey)) {
            financeSpent30dMinor += tx.amountMinor;
          }
        }
      }

      // 6. Journal mood correlation on active days or tagged entries
      final moods = <int>[];
      for (final j in journalEntries) {
        if (j.mood == null) continue;
        var matchesTag = false;
        try {
          final tags = (jsonDecode(j.tagsJson) as List)
              .map((e) => e.toString().toLowerCase())
              .toSet();
          matchesTag = tags.contains(catLower);
        } catch (_) {}
        if (activeCategoryDateKeys.contains(j.dateKey) || matchesTag) {
          moods.add(j.mood!);
        }
      }
      final avgMood =
          moods.isEmpty ? null : moods.reduce((a, b) => a + b) / moods.length;

      // 7. 14-day daily pulse (combines habit completion ratio + focus bonus)
      final pulse14d = <double>[];
      for (final key in last14Keys) {
        double dayVal = 0.0;
        if (habitCount > 0) {
          final doneOnDay = catHabits
              .where((h) => (completedByHabit[h.id] ?? const {}).contains(key))
              .length;
          dayVal = doneOnDay / habitCount;
        }
        final focusDayMin = (focusSecByDay[key] ?? 0) ~/ 60;
        if (focusDayMin > 0) {
          dayVal = max(dayVal, (focusDayMin / 45.0).clamp(0.25, 1.0));
        }
        pulse14d.add(dayVal.clamp(0.0, 1.0));
      }

      // 8. Composite Zone Score (0..100) & Week-over-Week Improvement Delta
      double currentScore = 0;
      double prevScore = 0;
      double totalWeight = 0;

      if (habitCount > 0) {
        currentScore += rate7d * 60;
        prevScore += ratePrev7d * 60;
        totalWeight += 60;
      }
      if (taskTotal > 0) {
        final taskRatio = taskDone / taskTotal;
        final taskPrevRatio =
            max(0, taskDone - taskDone7d + taskDonePrev7d) / taskTotal;
        currentScore += taskRatio * 20;
        prevScore += taskPrevRatio * 20;
        totalWeight += 20;
      }
      if (focusMin7d > 0 || focusMinPrev7d > 0) {
        // 150m/week (~20m/day) = full focus score
        currentScore += (focusMin7d / 150.0).clamp(0.0, 1.0) * 20;
        prevScore += (focusMinPrev7d / 150.0).clamp(0.0, 1.0) * 20;
        totalWeight += 20;
      }

      final zoneScore = totalWeight == 0
          ? 0
          : ((currentScore / totalWeight) * 100).round().clamp(0, 100);
      final prevZoneScore = totalWeight == 0
          ? 0
          : ((prevScore / totalWeight) * 100).round().clamp(0, 100);
      final improvementDelta = zoneScore - prevZoneScore;

      final insight = _buildInsight(
        catName: cat.name,
        habitCount: habitCount,
        rate7d: rate7d,
        improvementDelta: improvementDelta,
        taskPending: taskTotal - taskDone,
        focusMin7d: focusMin7d,
        learningCount: learningCount,
      );

      results.add(
        CategoryZoneAnalytics(
          category: cat,
          habitCount: habitCount,
          habitRate7d: rate7d,
          habitRatePrev7d: ratePrev7d,
          habitRate30d: rate30d,
          bestStreak: bestStreak,
          taskTotal: taskTotal,
          taskDone: taskDone,
          taskDone7d: taskDone7d,
          focusMinutes7d: focusMin7d,
          focusMinutesPrev7d: focusMinPrev7d,
          focusMinutesTotal: focusMinTotal,
          learningCount: learningCount,
          financeSpent30dMinor: financeSpent30dMinor,
          linkedFinanceCategoryName: linkedFin?.name,
          avgMoodOnActiveDays: avgMood,
          zoneScore: zoneScore,
          improvementDelta: improvementDelta,
          dailyPulse14d: pulse14d,
          insight: insight,
        ),
      );
    }

    // Sort active zones first (by habitCount + zoneScore), then empty ones
    results.sort((a, b) {
      if (a.hasAnyActivity != b.hasAnyActivity) {
        return a.hasAnyActivity ? -1 : 1;
      }
      final cmp = b.zoneScore.compareTo(a.zoneScore);
      if (cmp != 0) return cmp;
      return a.category.sortOrder.compareTo(b.category.sortOrder);
    });

    return results;
  }

  int _longestStreak(Set<String> keys) {
    if (keys.isEmpty) return 0;
    final tz = TimezoneService.instance;
    final sorted = keys.toList()..sort();
    var longest = 1;
    var run = 1;
    for (var i = 1; i < sorted.length; i++) {
      final prev = tz.parseDateKey(sorted[i - 1]);
      final curr = tz.parseDateKey(sorted[i]);
      if (curr.difference(prev).inDays == 1) {
        run++;
        if (run > longest) longest = run;
      } else {
        run = 1;
      }
    }
    return longest;
  }

  String _buildInsight({
    required String catName,
    required int habitCount,
    required double rate7d,
    required int improvementDelta,
    required int taskPending,
    required int focusMin7d,
    required int learningCount,
  }) {
    if (habitCount == 0 && taskPending == 0 && focusMin7d == 0) {
      return 'No active habits or tasks in $catName yet. Add one to start tracking momentum.';
    }
    if (improvementDelta >= 15) {
      return 'Strong upward momentum (+$improvementDelta% vs last week). Keep locking in this routine!';
    }
    if (improvementDelta <= -10) {
      return 'Activity dipped $improvementDelta% this week. Try one small quick-win today to rebuild consistency.';
    }
    if (habitCount > 0 && rate7d >= 0.8 && focusMin7d == 0) {
      return 'Great habit consistency (${(rate7d * 100).round()}%)! Pair it with a 25m Focus session for deeper progress.';
    }
    if (taskPending > 0) {
      return '$taskPending pending task${taskPending == 1 ? '' : 's'} in $catName — clearing one boosts your zone score.';
    }
    if (learningCount > 0 && focusMin7d > 0) {
      return '$focusMin7d min focused & $learningCount saved resource${learningCount == 1 ? '' : 's'} linked to $catName.';
    }
    return 'Steady progress in $catName (${(rate7d * 100).round()}% 7-day habit rate).';
  }
}
