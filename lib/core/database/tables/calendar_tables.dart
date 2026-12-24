import 'package:drift/drift.dart';

@TableIndex(name: 'idx_calendar_events_date_key', columns: {#dateKey})
@TableIndex(name: 'idx_calendar_events_google_id', columns: {#googleEventId}, unique: true)
class CalendarEvents extends Table {
  TextColumn get id => text()();
  TextColumn get googleEventId => text().nullable()();
  TextColumn get calendarId => text().withDefault(const Constant('primary'))();
  TextColumn get googleEtag => text().nullable()();
  TextColumn get title => text()();
  TextColumn get description => text().withDefault(const Constant(''))();
  TextColumn get location => text().withDefault(const Constant(''))();
  DateTimeColumn get startTime => dateTime()();
  DateTimeColumn get endTime => dateTime()();
  BoolColumn get isAllDay => boolean().withDefault(const Constant(false))();
  TextColumn get dateKey => text().withLength(min: 10, max: 10)(); // YYYY-MM-DD
  BoolColumn get hasReminder => boolean().withDefault(const Constant(false))();
  IntColumn get reminderMinutes => integer().nullable()();
  TextColumn get htmlLink => text().nullable()();
  TextColumn get attendeesJson => text().withDefault(const Constant('[]'))();
  DateTimeColumn get syncedAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}
