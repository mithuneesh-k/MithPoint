import 'package:drift/drift.dart';

class Habits extends Table {
  TextColumn get id => text()();
  TextColumn get name => text().withLength(min: 1, max: 120)();
  TextColumn get description => text().withDefault(const Constant(''))();
  TextColumn get categoryName => text().withDefault(const Constant('General'))();
  TextColumn get scheduleType => text().withDefault(const Constant('daily'))(); // daily, weekly, custom
  IntColumn get scheduleDaysMask => integer().withDefault(const Constant(127))(); // Bitmask Mon(1)..Sun(64)
  IntColumn get targetPerDay => integer().withDefault(const Constant(1))();
  IntColumn get reminderTimeMinutes => integer().nullable()(); // Minutes from midnight
  TextColumn get habitType => text().withDefault(const Constant('binary'))(); // binary, measurable
  IntColumn get targetValue => integer().withDefault(const Constant(1))();
  TextColumn get unit => text().withDefault(const Constant(''))();
  BoolColumn get isSystemWater => boolean().withDefault(const Constant(false))();
  TextColumn get colorHex => text().withDefault(const Constant('#1565C0'))();
  TextColumn get iconName => text().withDefault(const Constant('check_circle'))();
  BoolColumn get isArchived => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

@TableIndex(name: 'idx_habit_completions_date_key', columns: {#dateKey})
@TableIndex(name: 'idx_habit_completions_unique', columns: {#habitId, #dateKey}, unique: true)
class HabitCompletions extends Table {
  TextColumn get id => text()();
