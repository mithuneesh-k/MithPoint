import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/module_providers.dart';
import '../data/lifestyle_repository.dart';

class FoodMealPickerSheet extends ConsumerStatefulWidget {
  const FoodMealPickerSheet({
    super.key,
    required this.dateKey,
    required this.mealCategory,
  });

  final String dateKey;
  final String mealCategory;

  @override
  ConsumerState<FoodMealPickerSheet> createState() =>
      _FoodMealPickerSheetState();
}

class _FoodMealPickerSheetState extends ConsumerState<FoodMealPickerSheet> {
  final Set<String> _selectedIds = {};
  final Map<String, TextEditingController> _qtyCtrls = {};

  @override
  void dispose() {
    for (final c in _qtyCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(lifestyleRepositoryProvider);
    final cs = Theme.of(context).colorScheme;
    final mealTitle = widget.mealCategory[0].toUpperCase() +
        widget.mealCategory.substring(1);

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
      child: StreamBuilder<List<FoodPreset>>(
        stream: repo.watchFoodPresets(),
        builder: (context, snap) {
          final all = snap.data ?? const [];
          final forMeal =
              all.where((f) => f.mealCategory == widget.mealCategory).toList();
          final others =
              all.where((f) => f.mealCategory != widget.mealCategory).toList();
          final ordered = [...forMeal, ...others];

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Add to $mealTitle',
                      style: Theme.of(context)
                          .textTheme
                          .titleLarge
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () => _showAddCustomFood(context, repo),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Custom'),
                  ),
                ],
