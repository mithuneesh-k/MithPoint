import 'package:drift/drift.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/tasks/v1.dart' as gtasks;
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../../../core/events/activity_event_model.dart';
import '../../../core/events/activity_repository.dart';
import '../../../core/services/timezone_service.dart';

class _TasksAuthClient extends http.BaseClient {
  _TasksAuthClient(this._headers);
  final Map<String, String> _headers;
  final http.Client _inner = http.Client();

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    return _inner.send(request..headers.addAll(_headers));
  }
}

/// Google Tasks provider synced into local `tasks` table (offline-first).
class GoogleTasksRepository {
  GoogleTasksRepository({
    required this.db,
    required this.activityRepo,
  });

  final AppDatabase db;
  final ActivityRepository activityRepo;
  static const _uuid = Uuid();

  // Google Tasks disconnected per MithOS directive (only Google Contacts authorized).
  final GoogleSignIn _googleSignIn = GoogleSignIn(scopes: const []);

  GoogleSignInAccount? get currentUser => _googleSignIn.currentUser;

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

  Future<String> syncWithGoogleTasks({bool interactive = false}) async {
    try {
      var account = _googleSignIn.currentUser ?? await _googleSignIn.signInSilently();
      if (account == null && interactive) {
        account = await _googleSignIn.signIn();
      }
      if (account == null) return 'Google Tasks sign-in cancelled.';

      final headers = await account.authHeaders;
      final api = gtasks.TasksApi(_TasksAuthClient(headers));

      // 1. Discover all Google Task Lists
      final listsResp = await api.tasklists.list();
      final rawLists = listsResp.items ?? const <gtasks.TaskList>[];
      final discoveredLists = rawLists
          .where((l) => l.id != null && l.id!.isNotEmpty)
          .map((l) => {'id': l.id!, 'title': (l.title ?? 'Tasks').trim()})
          .toList();
      final activeListId = discoveredLists.isNotEmpty
          ? discoveredLists.first['id']!
          : '@default';

      // 2. Push local tasks without googleTaskId
      final localUnsynced = await (db.select(db.tasks)
            ..where((t) => t.googleTaskId.isNull()))
          .get();
      for (final local in localUnsynced) {
        final gTask = gtasks.Task()
          ..title = local.title
          ..notes = local.description.isNotEmpty ? local.description : null
          ..status = local.isCompleted ? 'completed' : 'needsAction'
          ..due = local.dueDate?.toUtc().toIso8601String();
        final created = await api.tasks.insert(gTask, local.googleTaskListId);
        if (created.id != null) {
          await (db.update(db.tasks)..where((t) => t.id.equals(local.id))).write(
            TasksCompanion(
              googleTaskId: Value(created.id),
              googleEtag: Value(created.etag),
              updatedAt: Value(DateTime.now().toUtc()),
            ),
          );
        }
      }

      // 3. Pull tasks from all discovered lists (or @default)
      final listsToPull = discoveredLists.isNotEmpty
          ? discoveredLists
          : [
              {'id': activeListId, 'title': 'My Tasks'}
            ];
      var count = 0;
      final now = DateTime.now().toUtc();

      for (final tl in listsToPull) {
        final listId = tl['id']!;
        final resp = await api.tasks
            .list(listId, showCompleted: true, maxResults: 100);
        final items = resp.items ?? const <gtasks.Task>[];

        for (final item in items) {
          final gId = item.id;
          final title = (item.title ?? '').trim();
          if (gId == null || title.isEmpty) continue;

          final existing = await (db.select(db.tasks)
                ..where((t) => t.googleTaskId.equals(gId)))
              .getSingleOrNull();

          final isDone = item.status == 'completed';
          final dueDt =
              item.due != null ? DateTime.tryParse(item.due!)?.toUtc() : null;
          final dueKey =
              dueDt != null ? TimezoneService.instance.dateKeyFor(dueDt) : null;

          if (existing == null) {
            await db.into(db.tasks).insert(
                  TasksCompanion.insert(
                    id: _uuid.v4(),
                    title: title,
                    description: Value(item.notes ?? ''),
                    isCompleted: Value(isDone),
                    completedAt: Value(isDone ? now : null),
                    dueDate: Value(dueDt),
                    dueDateKey: Value(dueKey),
                    googleTaskId: Value(gId),
                    googleTaskListId: Value(listId),
                    googleEtag: Value(item.etag),
                    createdAt: now,
                    updatedAt: now,
                  ),
                );
          } else {
            await (db.update(db.tasks)..where((t) => t.id.equals(existing.id)))
                .write(
              TasksCompanion(
                title: Value(title),
                description: Value(item.notes ?? existing.description),
                isCompleted: Value(isDone),
                dueDate: Value(dueDt),
                dueDateKey: Value(dueKey),
                googleTaskListId: Value(listId),
                googleEtag: Value(item.etag),
                updatedAt: Value(now),
              ),
            );
          }
          count++;
        }
      }

      return 'Synced $count Google Tasks across ${listsToPull.length} lists.';
    } catch (e) {
      return 'Google Tasks sync unavailable: $e';
    }
  }
}
