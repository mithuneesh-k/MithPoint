import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../../../core/events/activity_event_model.dart';
import '../../../core/events/activity_repository.dart';
import '../../../core/services/timezone_service.dart';

class FocusRepository {
  FocusRepository({
    required this.db,
    required this.activityRepo,
  });

  final AppDatabase db;
  final ActivityRepository activityRepo;
  static const _uuid = Uuid();

  Stream<List<FocusSession>> watchSessions({String? dateKey}) {
    final q = db.select(db.focusSessions);
    if (dateKey != null) {
      q.where((s) => s.dateKey.equals(dateKey));
    }
    q.orderBy([(s) => OrderingTerm.desc(s.startedAt)]);
    return q.watch();
  }

