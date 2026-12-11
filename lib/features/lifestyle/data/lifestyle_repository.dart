import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';

class LifestyleRepository {
  LifestyleRepository(this.db);

  final AppDatabase db;
  static const _uuid = Uuid();

  // ---- Food Presets & Daily Food Logs ----

  Stream<List<FoodPreset>> watchFoodPresets({String? mealCategory}) {
    final q = db.select(db.foodPresets);
    if (mealCategory != null) {
      q.where((f) => f.mealCategory.equals(mealCategory));
    }
    q.orderBy([
      (f) => OrderingTerm.asc(f.sortOrder),
      (f) => OrderingTerm.asc(f.name),
    ]);
    return q.watch();
  }

  Future<String> addFoodPreset({
    required String name,
    required String mealCategory,
    String defaultPortion = '',
  }) async {
    final id = _uuid.v4();
    final existing = await db.select(db.foodPresets).get();
    await db.into(db.foodPresets).insert(
          FoodPresetsCompanion.insert(
            id: id,
            name: name.trim(),
            mealCategory: Value(mealCategory),
            defaultPortion: Value(defaultPortion.trim()),
            sortOrder: Value(existing.length + 1),
            createdAt: DateTime.now().toUtc(),
          ),
        );
    return id;
  }

  Future<void> updateFoodPreset({
    required String id,
    required String name,
    required String mealCategory,
    String defaultPortion = '',
  }) async {
    await (db.update(db.foodPresets)..where((f) => f.id.equals(id))).write(
      FoodPresetsCompanion(
        name: Value(name.trim()),
        mealCategory: Value(mealCategory),
        defaultPortion: Value(defaultPortion.trim()),
      ),
    );
  }

  Future<void> reorderFoodPresets(List<FoodPreset> ordered) async {
    await db.transaction(() async {
      for (var i = 0; i < ordered.length; i++) {
        await (db.update(db.foodPresets)..where((f) => f.id.equals(ordered[i].id)))
            .write(FoodPresetsCompanion(sortOrder: Value(i + 1)));
      }
    });
  }

  Future<void> deleteFoodPreset(String id) async {
    await (db.delete(db.foodPresets)..where((f) => f.id.equals(id))).go();
  }

  Stream<List<DailyFoodLog>> watchFoodLogsForDate(String dateKey) {
    return (db.select(db.dailyFoodLogs)
          ..where((f) => f.dateKey.equals(dateKey))
          ..orderBy([(f) => OrderingTerm.asc(f.createdAt)]))
        .watch();
  }

  Future<List<DailyFoodLog>> getFoodLogsForDate(String dateKey) {
    return (db.select(db.dailyFoodLogs)
          ..where((f) => f.dateKey.equals(dateKey))
          ..orderBy([(f) => OrderingTerm.asc(f.createdAt)]))
        .get();
  }

  Future<String> logFoodItem({
    required String dateKey,
    required String mealCategory,
    String? foodPresetId,
    required String foodName,
    String quantityNote = '',
  }) async {
    final id = _uuid.v4();
    await db.into(db.dailyFoodLogs).insert(
          DailyFoodLogsCompanion.insert(
            id: id,
            dateKey: dateKey,
            mealCategory: mealCategory,
            foodPresetId: Value(foodPresetId),
            foodName: foodName.trim(),
            quantityNote: Value(quantityNote.trim()),
            createdAt: DateTime.now().toUtc(),
          ),
        );
    return id;
  }

  Future<void> removeFoodLog(String id) async {
    await (db.delete(db.dailyFoodLogs)..where((f) => f.id.equals(id))).go();
