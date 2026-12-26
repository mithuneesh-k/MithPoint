import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../../../core/events/activity_event_model.dart';
import '../../../core/events/activity_repository.dart';
import '../../../core/services/timezone_service.dart';

class FocusRepository {
  FocusRepository({
    required this.db,
    required this.activityRepo,
    this.onImmediateSync,
  });

  final AppDatabase db;
  final ActivityRepository activityRepo;
  final VoidCallback? onImmediateSync;
  static const _uuid = Uuid();

  Stream<List<FocusSession>> watchSessions({String? dateKey}) {
    final q = db.select(db.focusSessions);
    if (dateKey != null) {
      q.where((s) => s.dateKey.equals(dateKey));
    }
    q.orderBy([(s) => OrderingTerm.desc(s.startedAt)]);
    return q.watch();
  }

  Future<String> recordCompletedSession({
    required String sessionType,
    required String label,
    String categoryName = '',
    String? taskId,
    required int plannedDurationSeconds,
    required int actualDurationSeconds,
    required DateTime startedAt,
    required DateTime endedAt,
    String status = 'completed',
  }) async {
    final id = _uuid.v4();
    final now = DateTime.now().toUtc();
    final dateKey = TimezoneService.instance.dateKeyFor(endedAt);

    await db.transaction(() async {
      await db.into(db.focusSessions).insert(
            FocusSessionsCompanion.insert(
              id: id,
              sessionType: sessionType,
              label: Value(label.trim().isEmpty ? 'Focus Session' : label.trim()),
              categoryName: Value(categoryName.trim()),
              taskId: Value(taskId),
              plannedDurationSeconds: Value(plannedDurationSeconds),
              actualDurationSeconds: actualDurationSeconds,
              startedAt: startedAt.toUtc(),
              endedAt: endedAt.toUtc(),
              dateKey: dateKey,
              status: Value(status),
              createdAt: now,
            ),
          );

      if (status == 'completed' && actualDurationSeconds > 0) {
        await activityRepo.recordEvent(
          type: ActivityEventType.focusCompleted,
          occurredAt: endedAt,
          dateKey: dateKey,
          referenceId: id,
          metadata: {
            'sessionType': sessionType,
            'actualDurationSeconds': actualDurationSeconds,
            'taskId': taskId,
          },
        );
      }
    });

    onImmediateSync?.call();
    return id;
  }

  Future<void> deleteSession(String id) async {
    await db.transaction(() async {
      await activityRepo.deleteByReference(ActivityEventType.focusCompleted, id);
      await (db.delete(db.focusSessions)..where((s) => s.id.equals(id))).go();
    });
    onImmediateSync?.call();
  }
}
