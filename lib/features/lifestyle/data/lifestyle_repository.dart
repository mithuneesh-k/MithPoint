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
    String healthImpact = 'neutral',
    int? calories,
    int? proteinG,
    String healthNote = '',
  }) async {
    final id = _uuid.v4();
    final existing = await db.select(db.foodPresets).get();
    await db.into(db.foodPresets).insert(
          FoodPresetsCompanion.insert(
            id: id,
            name: name.trim(),
            mealCategory: Value(mealCategory),
            defaultPortion: Value(defaultPortion.trim()),
            healthImpact: Value(healthImpact),
            calories: Value(calories),
            proteinG: Value(proteinG),
            healthNote: Value(healthNote.trim()),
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
    String? healthImpact,
    int? calories,
    int? proteinG,
    String? healthNote,
  }) async {
    await (db.update(db.foodPresets)..where((f) => f.id.equals(id))).write(
      FoodPresetsCompanion(
        name: Value(name.trim()),
        mealCategory: Value(mealCategory),
        defaultPortion: Value(defaultPortion.trim()),
        healthImpact:
            healthImpact != null ? Value(healthImpact) : const Value.absent(),
        calories: calories != null ? Value(calories) : const Value.absent(),
        proteinG: proteinG != null ? Value(proteinG) : const Value.absent(),
        healthNote:
            healthNote != null ? Value(healthNote.trim()) : const Value.absent(),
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
    String healthImpact = '',
    int? calories,
    int? proteinG,
    String healthNote = '',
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
            healthImpact: Value(healthImpact),
            calories: Value(calories),
            proteinG: Value(proteinG),
            healthNote: Value(healthNote.trim()),
            createdAt: DateTime.now().toUtc(),
          ),
        );
    return id;
  }

  Future<void> updateFoodLogHealth({
    required String id,
    required String healthImpact,
    int? calories,
    int? proteinG,
    String healthNote = '',
  }) async {
    await (db.update(db.dailyFoodLogs)..where((f) => f.id.equals(id))).write(
      DailyFoodLogsCompanion(
        healthImpact: Value(healthImpact),
        calories: Value(calories),
        proteinG: Value(proteinG),
        healthNote: Value(healthNote.trim()),
      ),
    );
  }

  Future<void> removeFoodLog(String id) async {
    await (db.delete(db.dailyFoodLogs)..where((f) => f.id.equals(id))).go();
  }

  // ---- Clothing Library & Daily Clothing Logs ----

  Stream<List<ClothingItem>> watchClothingItems({String? collection}) {
    final q = db.select(db.clothingItems);
    if (collection != null) {
      q.where((c) => c.collection.equals(collection));
    }
    q.orderBy([
      (c) => OrderingTerm.asc(c.subCategory),
      (c) => OrderingTerm.asc(c.name),
    ]);
    return q.watch();
  }

  Future<String> addClothingItem({
    required String name,
    required String collection, // 'tops' | 'bottoms'
    required String subCategory,
    String colorName = '',
    String description = '',
    String? imagePath,
  }) async {
    final id = _uuid.v4();
    await db.into(db.clothingItems).insert(
          ClothingItemsCompanion.insert(
            id: id,
            name: name.trim(),
            collection: collection,
            subCategory: Value(subCategory),
            colorName: Value(colorName.trim()),
            description: Value(description.trim()),
            imagePath: Value(imagePath),
            createdAt: DateTime.now().toUtc(),
          ),
        );
    return id;
  }

  Future<void> updateClothingItem({
    required String id,
    required String name,
    required String collection,
    required String subCategory,
    String colorName = '',
    String description = '',
    String? imagePath,
  }) async {
    await (db.update(db.clothingItems)..where((c) => c.id.equals(id))).write(
      ClothingItemsCompanion(
        name: Value(name.trim()),
        collection: Value(collection),
        subCategory: Value(subCategory),
        colorName: Value(colorName.trim()),
        description: Value(description.trim()),
        imagePath: Value(imagePath),
      ),
    );
  }

  Future<void> deleteClothingItem(String id) async {
    await (db.delete(db.clothingItems)..where((c) => c.id.equals(id))).go();
  }

  Stream<List<ClothingItem>> watchWornClothingForDate(String dateKey) {
    return (db.select(db.dailyClothingLogs)
          ..where((l) => l.dateKey.equals(dateKey)))
        .watch()
        .asyncMap((logs) async {
      if (logs.isEmpty) return const [];
      final ids = logs.map((l) => l.clothingItemId).toList();
      return (db.select(db.clothingItems)..where((c) => c.id.isIn(ids))).get();
    });
  }

  Future<List<ClothingItem>> getWornClothingForDate(String dateKey) async {
    final logs = await (db.select(db.dailyClothingLogs)
          ..where((l) => l.dateKey.equals(dateKey)))
        .get();
    if (logs.isEmpty) return const [];
    final ids = logs.map((l) => l.clothingItemId).toList();
    return (db.select(db.clothingItems)..where((c) => c.id.isIn(ids))).get();
  }

  Future<void> toggleClothingWorn({
    required String dateKey,
    required ClothingItem item,
  }) async {
    final existing = await (db.select(db.dailyClothingLogs)
          ..where((l) =>
              l.dateKey.equals(dateKey) & l.clothingItemId.equals(item.id)))
        .getSingleOrNull();

    if (existing != null) {
      await (db.delete(db.dailyClothingLogs)
            ..where((l) => l.id.equals(existing.id)))
          .go();
    } else {
      await db.into(db.dailyClothingLogs).insert(
            DailyClothingLogsCompanion.insert(
              id: _uuid.v4(),
              dateKey: dateKey,
              clothingItemId: item.id,
              collection: item.collection,
              createdAt: DateTime.now().toUtc(),
            ),
          );
    }
  }
}
