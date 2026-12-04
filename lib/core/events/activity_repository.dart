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
