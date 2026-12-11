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
