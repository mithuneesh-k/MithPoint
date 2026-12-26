import 'package:drift/drift.dart';

class FoodPresets extends Table {
  TextColumn get id => text()();
  TextColumn get name => text().withLength(min: 1, max: 100)();
  TextColumn get mealCategory =>
      text().withDefault(const Constant('breakfast'))(); // breakfast, lunch, dinner, snacks
  TextColumn get defaultPortion => text().withDefault(const Constant(''))();
  TextColumn get healthImpact =>
      text().withDefault(const Constant('neutral'))();
  IntColumn get calories => integer().nullable()();
  IntColumn get proteinG => integer().nullable()();
  TextColumn get healthNote => text().withDefault(const Constant(''))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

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
  TextColumn get healthImpact => text().withDefault(const Constant(''))();
  IntColumn get calories => integer().nullable()();
  IntColumn get proteinG => integer().nullable()();
  TextColumn get healthNote => text().withDefault(const Constant(''))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

class ClothingItems extends Table {
  TextColumn get id => text()();
  TextColumn get name => text().withLength(min: 1, max: 100)();
  TextColumn get collection => text()(); // tops, bottoms
  TextColumn get subCategory => text().withDefault(const Constant('Other'))();
  TextColumn get colorName => text().withDefault(const Constant(''))();
  TextColumn get description => text().withDefault(const Constant(''))();
  TextColumn get imagePath => text().nullable()();
  TextColumn get imageDriveFileId => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

@TableIndex(name: 'idx_daily_clothing_logs_date_key', columns: {#dateKey})
@TableIndex(
  name: 'idx_daily_clothing_unique',
  columns: {#dateKey, #clothingItemId},
  unique: true,
)
class DailyClothingLogs extends Table {
  TextColumn get id => text()();
  TextColumn get dateKey => text().withLength(min: 10, max: 10)();
  TextColumn get clothingItemId =>
      text().references(ClothingItems, #id, onDelete: KeyAction.cascade)();
  TextColumn get collection => text()(); // tops, bottoms
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}
