import 'package:drift/drift.dart';
import 'habits_tables.dart';

@TableIndex(name: 'idx_focus_sessions_date_key', columns: {#dateKey})
class FocusSessions extends Table {
  TextColumn get id => text()();
  TextColumn get sessionType => text()(); // pomodoro, countdown, stopwatch, short_break, long_break
  TextColumn get label => text().withDefault(const Constant('Focus Session'))();
  TextColumn get categoryName => text().withDefault(const Constant(''))();
  TextColumn get taskId => text().nullable().references(Tasks, #id, onDelete: KeyAction.setNull)();
  IntColumn get plannedDurationSeconds => integer().withDefault(const Constant(1500))();
  IntColumn get actualDurationSeconds => integer()();
  DateTimeColumn get startedAt => dateTime()();
  DateTimeColumn get endedAt => dateTime()();
  TextColumn get dateKey => text().withLength(min: 10, max: 10)(); // YYYY-MM-DD
  TextColumn get status => text().withDefault(const Constant('completed'))(); // completed, cancelled
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}
