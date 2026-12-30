import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../../../core/events/activity_event_model.dart';
import '../../../core/events/activity_repository.dart';
import '../../../core/services/preferences_service.dart';
import '../../../core/services/timezone_service.dart';

class CalendarSyncStatus {
  const CalendarSyncStatus({
    required this.isSignedIn,
    this.accountEmail,
    this.lastSyncAt,
    this.lastMessage,
    this.isError = false,
  });

  final bool isSignedIn;
  final String? accountEmail;
  final DateTime? lastSyncAt;
  final String? lastMessage;
  final bool isError;
}

class CalendarRepository {
  CalendarRepository({
    required this.db,
    required this.activityRepo,
    this.prefs,
  });

  final AppDatabase db;
  final ActivityRepository activityRepo;
  final PreferencesService? prefs;
  static const _uuid = Uuid();

  Stream<List<CalendarEvent>> watchEventsForDate(String dateKey) {
    return (db.select(db.calendarEvents)
          ..where((c) => c.dateKey.equals(dateKey))
          ..orderBy([(c) => OrderingTerm.asc(c.startTime)]))
        .watch();
  }

  Stream<List<CalendarEvent>> watchUpcomingEvents() {
    final cutoff = DateTime.now().toUtc().subtract(const Duration(hours: 2));
    return (db.select(db.calendarEvents)
          ..where((c) => c.endTime.isBiggerOrEqualValue(cutoff))
          ..orderBy([(c) => OrderingTerm.asc(c.startTime)])
          ..limit(50))
        .watch();
  }

  Stream<List<CalendarEvent>> watchAllEvents() {
    return (db.select(db.calendarEvents)
          ..orderBy([(c) => OrderingTerm.asc(c.startTime)]))
        .watch();
  }

  Future<String> saveLocalEventAndPush({
    String? id,
    required String title,
    String description = '',
    String location = '',
    required DateTime startTime,
    required DateTime endTime,
    bool isAllDay = false,
    String calendarId = 'primary',
  }) async {
    final now = DateTime.now().toUtc();
    final eventId = id ?? _uuid.v4();
    final startUtc = startTime.toUtc();
    final endUtc = endTime.isAfter(startTime)
        ? endTime.toUtc()
        : startUtc.add(const Duration(hours: 1));
    final dk = TimezoneService.instance.dateKeyFor(startUtc);

    CalendarEvent? existing;
    if (id != null) {
      existing = await (db.select(db.calendarEvents)
            ..where((c) => c.id.equals(id)))
          .getSingleOrNull();
    }

    await db.into(db.calendarEvents).insert(
          CalendarEventsCompanion.insert(
            id: eventId,
            googleEventId: Value(existing?.googleEventId),
            calendarId: Value(calendarId),
            title: title.trim(),
            description: Value(description.trim()),
            location: Value(location.trim()),
            startTime: startUtc,
            endTime: endUtc,
            isAllDay: Value(isAllDay),
            dateKey: dk,
            syncedAt: now,
            updatedAt: Value(now),
          ),
          mode: InsertMode.insertOrReplace,
        );

    await activityRepo.recordEvent(
      type: ActivityEventType.calendarEvent,
      occurredAt: startUtc,
      dateKey: dk,
      referenceId: eventId,
      metadata: {'title': title.trim()},
    );
    return eventId;
  }

  Future<void> deleteEventAndPush(CalendarEvent ev) async {
    await (db.delete(db.calendarEvents)..where((c) => c.id.equals(ev.id))).go();
  }
}
