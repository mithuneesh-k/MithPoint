import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../database/app_database.dart';
import '../services/timezone_service.dart';
import 'activity_event_model.dart';

class SearchHit {
  const SearchHit({
    required this.module,
    required this.id,
    required this.title,
    required this.subtitle,
    required this.dateKey,
  });

  final String module;
  final String id;
  final String title;
  final String subtitle;
  final String dateKey;
}

class ActivityRepository {
  ActivityRepository(this.db);

  final AppDatabase db;
  static const _uuid = Uuid();

  Future<void> recordEvent({
    required ActivityEventType type,
    required DateTime occurredAt,
    required String dateKey,
    required String referenceId,
    Map<String, dynamic> metadata = const {},
  }) async {
    final dedupeKey = '${type.code}:$referenceId';
    final now = DateTime.now().toUtc();

    await db.into(db.activityEvents).insert(
          ActivityEventsCompanion.insert(
            id: _uuid.v4(),
            eventType: type.code,
            occurredAt: occurredAt.toUtc(),
            dateKey: dateKey,
            sourceModule: type.sourceModule,
            referenceId: referenceId,
            dedupeKey: dedupeKey,
            metadataJson: Value(jsonEncode(metadata)),
            createdAt: now,
          ),
          onConflict: DoUpdate(
            (old) => ActivityEventsCompanion(
              occurredAt: Value(occurredAt.toUtc()),
              dateKey: Value(dateKey),
              metadataJson: Value(jsonEncode(metadata)),
            ),
            target: [db.activityEvents.dedupeKey],
          ),
        );
  }

  Future<void> deleteByReference(
    ActivityEventType type,
    String referenceId,
  ) async {
    final dedupeKey = '${type.code}:$referenceId';
    await (db.delete(db.activityEvents)
          ..where((t) => t.dedupeKey.equals(dedupeKey)))
        .go();
  }

  Stream<List<HydratedActivityEvent>> watchDailyTimeline(
    String dateKey, {
    Set<String> excludedModules = const {},
  }) {
    final query = (db.select(db.activityEvents)
          ..where((t) => t.dateKey.equals(dateKey))
          ..orderBy([(t) => OrderingTerm.desc(t.occurredAt)]))
        .watch();

    return query.asyncMap((rows) async {
      final filtered = rows
          .where((r) => !excludedModules.contains(r.sourceModule))
          .toList();
      return _hydrateRows(filtered);
    });
  }

  Future<List<HydratedActivityEvent>> getDailyTimeline(
    String dateKey, {
    Set<String> excludedModules = const {},
  }) async {
    final rows = await (db.select(db.activityEvents)
          ..where((t) => t.dateKey.equals(dateKey))
          ..orderBy([(t) => OrderingTerm.desc(t.occurredAt)]))
        .get();
    final filtered =
        rows.where((r) => !excludedModules.contains(r.sourceModule)).toList();
    return _hydrateRows(filtered);
  }

  Future<List<HydratedActivityEvent>> _hydrateRows(
    List<ActivityEvent> rows,
  ) async {
    if (rows.isEmpty) return const [];

    final txIds = <String>[];
    final habitCompIds = <String>[];
    final taskIds = <String>[];
    final focusIds = <String>[];
    final calendarIds = <String>[];
    final journalIds = <String>[];

    for (final r in rows) {
      switch (ActivityEventType.fromCode(r.eventType)) {
        case ActivityEventType.financeExpense:
        case ActivityEventType.financeIncome:
        case ActivityEventType.financeTransfer:
          txIds.add(r.referenceId);
        case ActivityEventType.habitCompleted:
          habitCompIds.add(r.referenceId);
        case ActivityEventType.taskCompleted:
          taskIds.add(r.referenceId);
        case ActivityEventType.focusCompleted:
          focusIds.add(r.referenceId);
        case ActivityEventType.calendarEvent:
          calendarIds.add(r.referenceId);
        case ActivityEventType.journalCreated:
          journalIds.add(r.referenceId);
      }
    }

    final txMap = <String, Transaction>{};
    if (txIds.isNotEmpty) {
      final txs = await (db.select(db.transactions)
            ..where((t) => t.id.isIn(txIds)))
          .get();
      for (final tx in txs) {
        txMap[tx.id] = tx;
      }
    }

    final catMap = <String, FinanceCategory>{};
    final accMap = <String, FinancialAccount>{};
    if (txMap.isNotEmpty) {
      final cats = await db.select(db.financeCategories).get();
      for (final c in cats) {
        catMap[c.id] = c;
      }
      final accs = await db.select(db.financialAccounts).get();
      for (final a in accs) {
        accMap[a.id] = a;
      }
    }

    final compMap = <String, HabitCompletion>{};
    final habitMap = <String, Habit>{};
    if (habitCompIds.isNotEmpty) {
      final comps = await (db.select(db.habitCompletions)
            ..where((t) => t.id.isIn(habitCompIds)))
          .get();
      for (final c in comps) {
        compMap[c.id] = c;
      }
      final habitIds = comps.map((c) => c.habitId).toSet().toList();
      if (habitIds.isNotEmpty) {
        final habits = await (db.select(db.habits)
              ..where((t) => t.id.isIn(habitIds)))
            .get();
        for (final h in habits) {
          habitMap[h.id] = h;
        }
      }
    }

    final taskMap = <String, Task>{};
    if (taskIds.isNotEmpty) {
      final tasks =
          await (db.select(db.tasks)..where((t) => t.id.isIn(taskIds))).get();
      for (final t in tasks) {
        taskMap[t.id] = t;
      }
    }

    final focusMap = <String, FocusSession>{};
    if (focusIds.isNotEmpty) {
      final sessions = await (db.select(db.focusSessions)
            ..where((t) => t.id.isIn(focusIds)))
          .get();
      for (final s in sessions) {
        focusMap[s.id] = s;
      }
    }

    final calMap = <String, CalendarEvent>{};
    if (calendarIds.isNotEmpty) {
      final calEvents = await (db.select(db.calendarEvents)
            ..where((t) => t.id.isIn(calendarIds)))
          .get();
      for (final e in calEvents) {
        calMap[e.id] = e;
      }
    }

    final journalMap = <String, JournalEntry>{};
    if (journalIds.isNotEmpty) {
      final entries = await (db.select(db.journalEntries)
            ..where((t) => t.id.isIn(journalIds)))
          .get();
      for (final j in entries) {
        journalMap[j.id] = j;
      }
    }

    final tz = TimezoneService.instance;
    final result = <HydratedActivityEvent>[];

    for (final r in rows) {
      final type = ActivityEventType.fromCode(r.eventType);
      switch (type) {
        case ActivityEventType.financeExpense:
        case ActivityEventType.financeIncome:
        case ActivityEventType.financeTransfer:
          final tx = txMap[r.referenceId];
          if (tx == null) continue;
          final acc = accMap[tx.accountId];
          final symbol = acc?.currencySymbol ?? '₹';
          final amountStr = '$symbol${(tx.amountMinor / 100).toStringAsFixed(tx.amountMinor % 100 == 0 ? 0 : 2)}';
          final cat = tx.categoryId != null ? catMap[tx.categoryId] : null;
          final prefix = type == ActivityEventType.financeExpense
              ? '-'
              : type == ActivityEventType.financeIncome
                  ? '+'
                  : '⇄ ';
          result.add(
            HydratedActivityEvent(
              id: r.id,
              type: type,
              occurredAt: tx.occurredAt,
              dateKey: r.dateKey,
              sourceModule: r.sourceModule,
              referenceId: r.referenceId,
              title: tx.title,
              subtitle:
                  '${cat?.name ?? (type == ActivityEventType.financeTransfer ? 'Transfer' : 'Uncategorized')} • ${acc?.name ?? 'Account'} • ${tz.formatTime(tx.occurredAt)}',
              trailingText: '$prefix$amountStr',
              accentHex: cat?.colorHex,
            ),
          );
        case ActivityEventType.habitCompleted:
          final comp = compMap[r.referenceId];
          final habit = comp != null ? habitMap[comp.habitId] : null;
          if (comp == null || habit == null) continue;
          result.add(
            HydratedActivityEvent(
              id: r.id,
              type: type,
              occurredAt: comp.completedAt,
              dateKey: r.dateKey,
              sourceModule: r.sourceModule,
              referenceId: r.referenceId,
              title: habit.name,
              subtitle:
                  'Habit completed (${habit.categoryName}) • ${tz.formatTime(comp.completedAt)}',
              trailingText: 'Done',
              accentHex: habit.colorHex,
            ),
          );
        case ActivityEventType.taskCompleted:
          final task = taskMap[r.referenceId];
          if (task == null || !task.isCompleted) continue;
          final when = task.completedAt ?? r.occurredAt;
          result.add(
            HydratedActivityEvent(
              id: r.id,
              type: type,
              occurredAt: when,
              dateKey: r.dateKey,
              sourceModule: r.sourceModule,
              referenceId: r.referenceId,
              title: task.title,
              subtitle: 'Task completed (${task.categoryName}) • ${tz.formatTime(when)}',
              trailingText: 'Done',
            ),
          );
        case ActivityEventType.focusCompleted:
          final s = focusMap[r.referenceId];
          if (s == null) continue;
          final mins = (s.actualDurationSeconds / 60).round();
          result.add(
            HydratedActivityEvent(
              id: r.id,
              type: type,
              occurredAt: s.endedAt,
              dateKey: r.dateKey,
              sourceModule: r.sourceModule,
              referenceId: r.referenceId,
              title: s.label,
              subtitle:
                  '${_formatSessionType(s.sessionType)} • ${tz.formatTime(s.startedAt)} – ${tz.formatTime(s.endedAt)}',
              trailingText: '${mins}m',
            ),
          );
        case ActivityEventType.calendarEvent:
          final cal = calMap[r.referenceId];
          if (cal == null) continue;
          final timeStr = cal.isAllDay
              ? 'All day'
              : '${tz.formatTime(cal.startTime)} – ${tz.formatTime(cal.endTime)}';
          result.add(
            HydratedActivityEvent(
              id: r.id,
              type: type,
              occurredAt: cal.startTime,
              dateKey: r.dateKey,
              sourceModule: r.sourceModule,
              referenceId: r.referenceId,
              title: cal.title,
              subtitle:
                  cal.location.isNotEmpty ? '$timeStr • ${cal.location}' : timeStr,
              trailingText: 'Calendar',
            ),
          );
        case ActivityEventType.journalCreated:
          final j = journalMap[r.referenceId];
          if (j == null) continue;
          result.add(
            HydratedActivityEvent(
              id: r.id,
              type: type,
              occurredAt: j.createdAt,
              dateKey: r.dateKey,
              sourceModule: r.sourceModule,
              referenceId: r.referenceId,
              title: j.title.isNotEmpty ? j.title : 'Journal Entry',
              subtitle: 'Personal writing • ${tz.formatTime(j.createdAt)}',
              isAutoCollected: false,
            ),
          );
      }
    }

    return result;
  }

  String _formatSessionType(String type) {
    return switch (type) {
      'pomodoro' => 'Pomodoro',
      'countdown' => 'Timer',
      'stopwatch' => 'Stopwatch',
      'short_break' => 'Short Break',
      'long_break' => 'Long Break',
      _ => 'Focus',
    };
  }

  Future<List<SearchHit>> globalSearch(String rawQuery) async {
    final q = rawQuery.trim().toLowerCase();
    if (q.isEmpty) return const [];
    final hits = <SearchHit>[];

    final txs = await (db.select(db.transactions)
          ..orderBy([(t) => OrderingTerm.desc(t.occurredAt)])
          ..limit(200))
        .get();
    for (final t in txs) {
      if (t.title.toLowerCase().contains(q) || t.note.toLowerCase().contains(q)) {
        hits.add(SearchHit(
          module: 'Finance',
          id: t.id,
          title: t.title,
          subtitle: '${t.type.toUpperCase()} • ₹${(t.amountMinor / 100).toStringAsFixed(0)} • ${t.note}',
          dateKey: t.dateKey,
        ));
      }
    }

    final habits = await db.select(db.habits).get();
    for (final h in habits) {
      if (h.name.toLowerCase().contains(q) ||
          h.description.toLowerCase().contains(q) ||
          h.categoryName.toLowerCase().contains(q)) {
        hits.add(SearchHit(
          module: 'Habits',
          id: h.id,
          title: h.name,
          subtitle: '${h.categoryName} • ${h.scheduleType}',
          dateKey: TimezoneService.instance.dateKeyFor(h.createdAt),
        ));
      }
    }

    final entries = await (db.select(db.journalEntries)
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)])
          ..limit(200))
        .get();
    for (final e in entries) {
      if (e.title.toLowerCase().contains(q) ||
          e.contentMarkdown.toLowerCase().contains(q) ||
          e.tagsJson.toLowerCase().contains(q)) {
        hits.add(SearchHit(
          module: 'Journal',
          id: e.id,
          title: e.title.isNotEmpty ? e.title : 'Journal (${e.dateKey})',
          subtitle: e.contentMarkdown.replaceAll('\n', ' '),
          dateKey: e.dateKey,
        ));
      }
    }

    final sessions = await (db.select(db.focusSessions)
          ..orderBy([(t) => OrderingTerm.desc(t.startedAt)])
          ..limit(100))
        .get();
    for (final s in sessions) {
      if (s.label.toLowerCase().contains(q)) {
        hits.add(SearchHit(
          module: 'Focus',
          id: s.id,
          title: s.label,
          subtitle: '${(s.actualDurationSeconds / 60).round()}m • ${s.sessionType}',
          dateKey: s.dateKey,
        ));
      }
    }

    final events = await (db.select(db.calendarEvents)
          ..orderBy([(t) => OrderingTerm.desc(t.startTime)])
          ..limit(200))
        .get();
    for (final c in events) {
      if (c.title.toLowerCase().contains(q) ||
          c.description.toLowerCase().contains(q) ||
          c.location.toLowerCase().contains(q)) {
        hits.add(SearchHit(
          module: 'Calendar',
          id: c.id,
          title: c.title,
          subtitle: c.location.isNotEmpty ? c.location : 'Google Calendar',
          dateKey: c.dateKey,
        ));
      }
    }

    return hits;
  }
}
