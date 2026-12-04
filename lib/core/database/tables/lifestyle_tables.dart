import 'package:drift/drift.dart';

class FoodPresets extends Table {
  TextColumn get id => text()();
  TextColumn get name => text().withLength(min: 1, max: 100)();
  TextColumn get mealCategory =>
      text().withDefault(const Constant('breakfast'))(); // breakfast, lunch, dinner, snacks
  TextColumn get defaultPortion => text().withDefault(const Constant(''))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

@TableIndex(name: 'idx_daily_food_logs_date_key', columns: {#dateKey})
class DailyFoodLogs extends Table {
  TextColumn get id => text()();
  TextColumn get dateKey => text().withLength(min: 10, max: 10)();
  TextColumn get mealCategory => text()(); // breakfast, lunch, dinner, snacks
  TextColumn get foodPresetId =>
      text().nullable().references(FoodPresets, #id, onDelete: KeyAction.setNull)();
  TextColumn get foodName => text()();
  TextColumn get quantityNote => text().withDefault(const Constant(''))();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

