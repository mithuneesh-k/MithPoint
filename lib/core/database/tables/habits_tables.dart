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
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  BoolColumn get isArchived => boolean().withDefault(const Constant(false))();
  TextColumn get ruleType => text().withDefault(const Constant('manual'))();
  BoolColumn get autoComplete =>
      boolean().withDefault(const Constant(false))();
  IntColumn get recoveryPasses => integer().withDefault(const Constant(0))();
  IntColumn get graceDays => integer().withDefault(const Constant(0))();
  BoolColumn get streakPaused =>
      boolean().withDefault(const Constant(false))();
  IntColumn get tier => integer().withDefault(const Constant(1))(); // 1=I, 2=II, 3=III
  TextColumn get habitGroupId => text().nullable()();
  BoolColumn get isGroupParent => boolean().withDefault(const Constant(false))();
  TextColumn get stackAnchorHabitId => text().nullable()();
  TextColumn get stackCueText => text().withDefault(const Constant(''))();
  IntColumn get reminderDaysMask => integer().withDefault(const Constant(127))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

class HabitScorecard extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text().withDefault(const Constant('owner'))();
  TextColumn get title => text().withLength(min: 1, max: 200)();
  TextColumn get rating => text().withDefault(const Constant('+'))(); // '+' | '-'
  TextColumn get categoryName => text().withDefault(const Constant('General'))();
  TextColumn get pillar => text().withDefault(const Constant('Life'))();
  TextColumn get notes => text().withDefault(const Constant(''))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

@TableIndex(name: 'idx_habit_completions_date_key', columns: {#dateKey})
@TableIndex(name: 'idx_habit_completions_unique', columns: {#habitId, #dateKey}, unique: true)
class HabitCompletions extends Table {
  TextColumn get id => text()();
  TextColumn get habitId => text().references(Habits, #id, onDelete: KeyAction.cascade)();
  TextColumn get dateKey => text().withLength(min: 10, max: 10)(); // YYYY-MM-DD
  DateTimeColumn get completedAt => dateTime()();
  IntColumn get count => integer().withDefault(const Constant(1))();
  IntColumn get progressValue => integer().withDefault(const Constant(1))();
  TextColumn get note => text().withDefault(const Constant(''))();
  TextColumn get status => text().withDefault(const Constant('completed'))();
  TextColumn get sourceEventId => text().nullable()();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

@TableIndex(name: 'idx_tasks_due_date_key', columns: {#dueDateKey})
class Tasks extends Table {
  TextColumn get id => text()();
  TextColumn get title => text().withLength(min: 1, max: 200)();
  TextColumn get description => text().withDefault(const Constant(''))();
  TextColumn get categoryName => text().withDefault(const Constant('Personal'))();
  BoolColumn get isCompleted => boolean().withDefault(const Constant(false))();
  DateTimeColumn get completedAt => dateTime().nullable()();
  TextColumn get completedDateKey => text().nullable()();
  DateTimeColumn get dueDate => dateTime().nullable()();
  TextColumn get dueDateKey => text().nullable()();
  IntColumn get priority => integer().withDefault(const Constant(1))(); // 0=low, 1=medium, 2=high
  TextColumn get googleTaskId => text().nullable()();
  TextColumn get googleTaskListId =>
      text().withDefault(const Constant('@default'))();
  TextColumn get googleEtag => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

class LifeCategories extends Table {
  TextColumn get id => text()();
  TextColumn get name => text().withLength(min: 1, max: 80)();
  TextColumn get iconName => text().withDefault(const Constant('category'))();
  TextColumn get colorHex => text().withDefault(const Constant('#1565C0'))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  TextColumn get linkedFinanceCategoryId => text().nullable()();
  TextColumn get pillar => text().withDefault(const Constant(''))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}
