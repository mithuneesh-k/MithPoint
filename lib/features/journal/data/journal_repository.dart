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
