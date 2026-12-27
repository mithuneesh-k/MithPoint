import 'package:drift/drift.dart';

class HealthIssues extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text().withDefault(const Constant('owner'))();
  TextColumn get domain =>
      text().withDefault(const Constant('physical'))(); // physical, mental
  TextColumn get title => text().withLength(min: 1, max: 200)();
  TextColumn get severity =>
      text().withDefault(const Constant('moderate'))(); // mild, moderate, high
  TextColumn get status =>
      text().withDefault(const Constant('active'))(); // active, improving, resolved
  TextColumn get details => text().withDefault(const Constant(''))();
  TextColumn get rootCause => text().withDefault(const Constant(''))();
  TextColumn get actionPlan => text().withDefault(const Constant(''))();
  TextColumn get linkedHabitIdsJson =>
      text().withDefault(const Constant('[]'))();
  TextColumn get linkedGoalId => text().nullable()();
  TextColumn get triggerFoods => text().withDefault(const Constant(''))();
  TextColumn get helpfulFoods => text().withDefault(const Constant(''))();
  IntColumn get revision => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

class FitnessPlans extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text().withDefault(const Constant('owner'))();
  TextColumn get title => text().withLength(min: 1, max: 200)();
  TextColumn get planType =>
      text().withDefault(const Constant('idea'))(); // idea, routine, program
  TextColumn get focusArea => text().withDefault(const Constant('Strength'))();
  TextColumn get status =>
      text().withDefault(const Constant('idea'))(); // idea, active, paused, completed
  TextColumn get description => text().withDefault(const Constant(''))();
  TextColumn get exercisesJson => text().withDefault(const Constant('[]'))();
  TextColumn get scheduleNotes => text().withDefault(const Constant(''))();
  TextColumn get nutritionNotes => text().withDefault(const Constant(''))();
  TextColumn get linkedHabitIdsJson =>
      text().withDefault(const Constant('[]'))();
  TextColumn get linkedGoalId => text().nullable()();
  IntColumn get revision => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

class HealthRecords extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text().withDefault(const Constant('owner'))();
  TextColumn get recordType =>
      text().withDefault(const Constant('observation'))();
  TextColumn get title => text().withLength(min: 1, max: 160)();
  TextColumn get valueText => text().withDefault(const Constant(''))();
  TextColumn get unit => text().withDefault(const Constant(''))();
  TextColumn get recordedDate => text()();
  TextColumn get notes => text().withDefault(const Constant(''))();
  TextColumn get source => text().withDefault(const Constant('manual'))();
  TextColumn get sourcePath => text().withDefault(const Constant(''))();
  IntColumn get revision => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}
