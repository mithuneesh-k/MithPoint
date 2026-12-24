import 'package:drift/drift.dart';

@TableIndex(name: 'idx_activity_events_date_key', columns: {#dateKey})
@TableIndex(name: 'idx_activity_events_occurred_at', columns: {#occurredAt})
@TableIndex(name: 'idx_activity_events_dedupe', columns: {#dedupeKey}, unique: true)
class ActivityEvents extends Table {
  TextColumn get id => text()();
  TextColumn get eventType => text()(); // FINANCE_EXPENSE, FINANCE_INCOME, FINANCE_TRANSFER, HABIT_COMPLETED, TASK_COMPLETED, FOCUS_COMPLETED, CALENDAR_EVENT, JOURNAL_CREATED
  DateTimeColumn get occurredAt => dateTime()();
  TextColumn get dateKey => text().withLength(min: 10, max: 10)(); // YYYY-MM-DD
  TextColumn get sourceModule => text()(); // finance, habits, tasks, focus, calendar, journal
  TextColumn get referenceId => text()();
  TextColumn get dedupeKey => text()(); // e.g. "HABIT_COMPLETED:<completionId>"
  TextColumn get metadataJson => text().withDefault(const Constant('{}'))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}
