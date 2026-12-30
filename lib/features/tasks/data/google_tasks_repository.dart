import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../../../core/events/activity_event_model.dart';
import '../../../core/events/activity_repository.dart';
import '../../../core/services/timezone_service.dart';

/// Offline-first Tasks repository synced through MithDB.
class GoogleTasksRepository {
  GoogleTasksRepository({
    required this.db,
    required this.activityRepo,
  });

  final AppDatabase db;
  final ActivityRepository activityRepo;
  static const _uuid = Uuid();

  Stream<List<Task>> watchAllTasks() {
    return (db.select(db.tasks)
          ..orderBy([
            (t) => OrderingTerm.asc(t.isCompleted),
            (t) => OrderingTerm.desc(t.createdAt),
          ]))
        .watch();
  }

  Future<String> createTask({
    required String title,
    String description = '',
    String categoryName = 'Personal',
    DateTime? dueDate,
    int priority = 1,
  }) async {
    final id = _uuid.v4();
    final now = DateTime.now().toUtc();
    final dueKey =
        dueDate != null ? TimezoneService.instance.dateKeyFor(dueDate) : null;

    await db.into(db.tasks).insert(
          TasksCompanion.insert(
            id: id,
            title: title.trim(),
            description: Value(description.trim()),
            categoryName: Value(categoryName),
            dueDate: Value(dueDate?.toUtc()),
            dueDateKey: Value(dueKey),
            priority: Value(priority),
            createdAt: now,
            updatedAt: now,
          ),
        );
    return id;
  }

  Future<void> toggleTask(Task task) async {
    final now = DateTime.now().toUtc();
    final nextDone = !task.isCompleted;
    final dk = TimezoneService.instance.dateKeyFor(now);

    await (db.update(db.tasks)..where((t) => t.id.equals(task.id))).write(
      TasksCompanion(
        isCompleted: Value(nextDone),
        completedAt: Value(nextDone ? now : null),
        completedDateKey: Value(nextDone ? dk : null),
        updatedAt: Value(now),
      ),
    );

    if (nextDone) {
      await activityRepo.recordEvent(
        type: ActivityEventType.taskCompleted,
        occurredAt: now,
        dateKey: dk,
        referenceId: task.id,
        metadata: {'title': task.title},
      );
    }
  }
}
