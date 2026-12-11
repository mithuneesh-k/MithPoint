import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../../../core/events/activity_event_model.dart';
import '../../../core/events/activity_repository.dart';
import '../../../core/services/backup_service.dart';
import '../../../core/services/widget_sync_service.dart';

class JournalRepository {
  JournalRepository({
    required this.db,
    required this.activityRepo,
  });

  final AppDatabase db;
  final ActivityRepository activityRepo;
  static const _uuid = Uuid();

  Stream<JournalEntry?> watchDailyEntry(String dateKey) {
    return (db.select(db.journalEntries)
          ..where((e) => e.dateKey.equals(dateKey))
          ..orderBy([(e) => OrderingTerm.desc(e.updatedAt)])
          ..limit(1))
        .watchSingleOrNull();
  }

  Future<JournalEntry?> getDailyEntry(String dateKey) {
    return (db.select(db.journalEntries)
          ..where((e) => e.dateKey.equals(dateKey))
          ..orderBy([(e) => OrderingTerm.desc(e.updatedAt)])
          ..limit(1))
        .getSingleOrNull();
  }

  Stream<List<JournalEntry>> watchAllEntries({String? search}) {
    return (db.select(db.journalEntries)
          ..orderBy([(e) => OrderingTerm.desc(e.dateKey)]))
        .watch()
        .map((rows) {
      // Ensure at most one entry per dateKey in history view
      final seen = <String>{};
      final deduped = <JournalEntry>[];
      for (final r in rows) {
        if (seen.add(r.dateKey)) {
          deduped.add(r);
        }
      }
      if (search == null || search.trim().isEmpty) return deduped;
      final q = search.trim().toLowerCase();
      return deduped.where((e) {
        return e.contentMarkdown.toLowerCase().contains(q) ||
            e.highlightsJson.toLowerCase().contains(q) ||
            e.learningsJson.toLowerCase().contains(q) ||
            e.dateKey.contains(q);
      }).toList();
    });
  }

  Stream<List<JournalAttachment>> watchAttachments(String entryId) {
    return (db.select(db.journalAttachments)
          ..where((a) => a.entryId.equals(entryId)))
        .watch();
  }

  Future<String> saveDailyEntry({
    required String dateKey,
    String? todayParagraph,
    List<String>? highlights,
    List<String>? learnings,
    int? wakeUpTimeMinutes,
    bool clearWakeUp = false,
    int? sleepTimeMinutes,
    bool clearSleep = false,
    int? mood,
    int? energy,
  }) async {
    final existing = await getDailyEntry(dateKey);
    final now = DateTime.now().toUtc();
    final entryId = existing?.id ?? _uuid.v4();

    await db.transaction(() async {
      if (existing == null) {
        await db.into(db.journalEntries).insert(
              JournalEntriesCompanion.insert(
                id: entryId,
                dateKey: dateKey,
                title: Value('Daily Log - $dateKey'),
                contentMarkdown: Value(todayParagraph ?? ''),
                highlightsJson: Value(jsonEncode(highlights ?? const [])),
                learningsJson: Value(jsonEncode(learnings ?? const [])),
                wakeUpTimeMinutes: Value(wakeUpTimeMinutes),
                sleepTimeMinutes: Value(sleepTimeMinutes),
                mood: Value(mood),
                energy: Value(energy),
                createdAt: now,
                updatedAt: now,
              ),
            );
      } else {
        await (db.update(db.journalEntries)
              ..where((e) => e.id.equals(existing.id)))
            .write(
          JournalEntriesCompanion(
            contentMarkdown: todayParagraph != null
                ? Value(todayParagraph)
                : const Value.absent(),
            highlightsJson: highlights != null
                ? Value(jsonEncode(highlights))
                : const Value.absent(),
            learningsJson: learnings != null
                ? Value(jsonEncode(learnings))
                : const Value.absent(),
            wakeUpTimeMinutes: clearWakeUp
                ? const Value(null)
                : (wakeUpTimeMinutes != null
                    ? Value(wakeUpTimeMinutes)
                    : const Value.absent()),
            sleepTimeMinutes: clearSleep
                ? const Value(null)
                : (sleepTimeMinutes != null
                    ? Value(sleepTimeMinutes)
                    : const Value.absent()),
            mood: mood != null ? Value(mood) : const Value.absent(),
            energy: energy != null ? Value(energy) : const Value.absent(),
            updatedAt: Value(now),
          ),
        );
      }

      await activityRepo.recordEvent(
        type: ActivityEventType.journalCreated,
        occurredAt: now,
        dateKey: dateKey,
        referenceId: entryId,
        metadata: {'dateKey': dateKey},
      );
    });

    unawaited(WidgetSyncService.instance.refreshStreakWidget());
    return entryId;
  }

  Future<JournalAttachment> addAttachment({
    required String entryId,
    required File sourceFile,
    required String mimeType,
