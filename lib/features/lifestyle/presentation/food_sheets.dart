import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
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
  String _search = '';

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
          final q = _search.trim().toLowerCase();
          final filtered = q.isEmpty
              ? all
              : all
                  .where((f) =>
                      f.name.toLowerCase().contains(q) ||
                      f.mealCategory.toLowerCase().contains(q))
                  .toList();
          final forMeal = filtered
              .where((f) => f.mealCategory == widget.mealCategory)
              .toList();
          final others = filtered
              .where((f) => f.mealCategory != widget.mealCategory)
              .toList();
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
                    icon: const Icon(LucideIcons.plus, size: 18),
                    label: const Text('Custom'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                decoration: const InputDecoration(
                  hintText: 'Search food presets...',
                  prefixIcon: Icon(LucideIcons.search, size: 18),
                  isDense: true,
                ),
                onChanged: (v) => setState(() => _search = v),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: ListView.builder(
                  itemCount: ordered.length,
                  itemBuilder: (context, i) {
                    final f = ordered[i];
                    final selected = _selectedIds.contains(f.id);
                    final ctrl = _qtyCtrls.putIfAbsent(
                      f.id,
                      () => TextEditingController(text: f.defaultPortion),
                    );
                    return CheckboxListTile(
                      value: selected,
                      onChanged: (v) {
                        setState(() {
                          if (v == true) {
                            _selectedIds.add(f.id);
                          } else {
                            _selectedIds.remove(f.id);
                          }
                        });
                      },
                      secondary: IconButton(
                        tooltip: 'Delete preset',
                        icon: const Icon(LucideIcons.trash, size: 16),
                        onPressed: () async {
                          _selectedIds.remove(f.id);
                          await repo.deleteFoodPreset(f.id);
                        },
                      ),
                      title: Text(f.name,
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: selected
                          ? Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: TextField(
                                controller: ctrl,
                                decoration: const InputDecoration(
                                  hintText: 'Quantity / portion (optional)',
                                  isDense: true,
                                ),
                              ),
                            )
                          : Text(
                              '${f.mealCategory}${f.defaultPortion.isNotEmpty ? ' • ${f.defaultPortion}' : ''}',
                              style: TextStyle(color: cs.onSurfaceVariant),
                            ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 10),
              FilledButton(
                onPressed: _selectedIds.isEmpty
                    ? null
                    : () async {
                        final selectedPresets = ordered
                            .where((f) => _selectedIds.contains(f.id))
                            .toList();
                        for (final f in selectedPresets) {
                          await repo.logFoodItem(
                            dateKey: widget.dateKey,
                            mealCategory: widget.mealCategory,
                            foodPresetId: f.id,
                            foodName: f.name,
                            quantityNote: _qtyCtrls[f.id]?.text ?? '',
                            healthImpact: f.healthImpact,
                            calories: f.calories,
                            proteinG: f.proteinG,
                            healthNote: f.healthNote,
                          );
                        }
                        if (context.mounted) Navigator.pop(context);
                      },
                child: Text(
                    'Add ${_selectedIds.isEmpty ? '' : '(${_selectedIds.length}) '}Selected'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _showAddCustomFood(
      BuildContext context, LifestyleRepository repo) async {
    final nameCtrl = TextEditingController();
    final portionCtrl = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Custom Food'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Food Name'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: portionCtrl,
              decoration: const InputDecoration(
                  labelText: 'Default Portion (Optional)'),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              if (nameCtrl.text.trim().isEmpty) return;
              final id = await repo.addFoodPreset(
                name: nameCtrl.text,
                mealCategory: widget.mealCategory,
                defaultPortion: portionCtrl.text,
              );
              setState(() => _selectedIds.add(id));
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }
}

class FoodLibrarySheet extends ConsumerStatefulWidget {
  const FoodLibrarySheet({super.key});

  @override
  ConsumerState<FoodLibrarySheet> createState() => _FoodLibrarySheetState();
}

class _FoodLibrarySheetState extends ConsumerState<FoodLibrarySheet> {
  String _mealFilter = 'breakfast';
  String _search = '';
  bool _selectMode = false;
  final Set<String> _selectedIds = {};

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(lifestyleRepositoryProvider);
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Food Preset Library',
                  style: Theme.of(context)
                      .textTheme
                      .titleLarge
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              IconButton(
                tooltip: _selectMode ? 'Cancel Select' : 'Select Multiple',
                icon: Icon(
                  _selectMode ? LucideIcons.x : LucideIcons.list_checks,
                  size: 19,
                ),
                onPressed: () => setState(() {
                  _selectMode = !_selectMode;
                  _selectedIds.clear();
                }),
              ),
              if (_selectMode)
                FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(
                    foregroundColor: cs.error,
                  ),
                  onPressed: _selectedIds.isEmpty
                      ? null
                      : () async {
                          for (final id in _selectedIds.toList()) {
                            await repo.deleteFoodPreset(id);
                          }
                          if (mounted) {
                            setState(() {
                              _selectedIds.clear();
                              _selectMode = false;
                            });
                          }
                        },
                  icon: const Icon(LucideIcons.trash, size: 16),
                  label: Text('Delete (${_selectedIds.length})'),
                )
              else
                FilledButton.tonalIcon(
                  onPressed: () => _editPresetDialog(context, repo),
                  icon: const Icon(LucideIcons.plus, size: 18),
                  label: const Text('Add'),
                ),
            ],
          ),
          const SizedBox(height: 10),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'breakfast', label: Text('Breakfast')),
              ButtonSegment(value: 'lunch', label: Text('Lunch')),
              ButtonSegment(value: 'dinner', label: Text('Dinner')),
              ButtonSegment(value: 'snacks', label: Text('Snacks')),
            ],
            selected: {_mealFilter},
            onSelectionChanged: (s) => setState(() => _mealFilter = s.first),
          ),
          const SizedBox(height: 10),
          TextField(
            decoration: const InputDecoration(
              hintText: 'Search food presets...',
              prefixIcon: Icon(LucideIcons.search, size: 18),
              isDense: true,
            ),
            onChanged: (v) => setState(() => _search = v),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: StreamBuilder<List<FoodPreset>>(
              stream: repo.watchFoodPresets(mealCategory: _mealFilter),
              builder: (context, snap) {
                final raw = snap.data ?? const [];
                final q = _search.trim().toLowerCase();
                final items = q.isEmpty
                    ? raw
                    : raw
                        .where((f) => f.name.toLowerCase().contains(q))
                        .toList();
                if (items.isEmpty) {
                  return const Center(
                    child: Text('No food presets in this meal category.'),
                  );
                }
                return ReorderableListView.builder(
                  itemCount: items.length,
                  onReorder: (oldIndex, newIndex) async {
                    if (newIndex > oldIndex) newIndex--;
                    final copy = List<FoodPreset>.from(items);
                    final moved = copy.removeAt(oldIndex);
                    copy.insert(newIndex, moved);
                    await repo.reorderFoodPresets(copy);
                  },
                  itemBuilder: (context, i) {
                    final f = items[i];
                    return ListTile(
                      key: ValueKey(f.id),
                      leading: _selectMode
                          ? Checkbox(
                              value: _selectedIds.contains(f.id),
                              onChanged: (v) => setState(() {
                                if (v == true) {
                                  _selectedIds.add(f.id);
                                } else {
                                  _selectedIds.remove(f.id);
                                }
                              }),
                            )
                          : const Icon(LucideIcons.grip_horizontal),
                      onTap: _selectMode
                          ? () => setState(() {
                                if (_selectedIds.contains(f.id)) {
                                  _selectedIds.remove(f.id);
                                } else {
                                  _selectedIds.add(f.id);
                                }
                              })
                          : null,
                      title: Text(f.name,
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: f.defaultPortion.isNotEmpty
                          ? Text(f.defaultPortion)
                          : null,
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(LucideIcons.pencil, size: 18),
                            onPressed: () =>
                                _editPresetDialog(context, repo, existing: f),
                          ),
                          IconButton(
                            icon: const Icon(LucideIcons.trash, size: 18),
                            onPressed: () => repo.deleteFoodPreset(f.id),
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _editPresetDialog(
    BuildContext context,
    LifestyleRepository repo, {
    FoodPreset? existing,
  }) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final portionCtrl =
        TextEditingController(text: existing?.defaultPortion ?? '');
    var meal = existing?.mealCategory ?? _mealFilter;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(existing == null ? 'Add Food Preset' : 'Edit Food Preset'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'Food Name'),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                value: meal,
                decoration: const InputDecoration(labelText: 'Meal Category'),
                items: const [
                  DropdownMenuItem(value: 'breakfast', child: Text('Breakfast')),
                  DropdownMenuItem(value: 'lunch', child: Text('Lunch')),
                  DropdownMenuItem(value: 'dinner', child: Text('Dinner')),
                  DropdownMenuItem(value: 'snacks', child: Text('Snacks')),
                ],
                onChanged: (v) => setState(() => meal = v ?? 'breakfast'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: portionCtrl,
                decoration: const InputDecoration(
                    labelText: 'Default Portion (Optional)'),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                if (nameCtrl.text.trim().isEmpty) return;
                if (existing == null) {
                  await repo.addFoodPreset(
                    name: nameCtrl.text,
                    mealCategory: meal,
                    defaultPortion: portionCtrl.text,
                  );
                } else {
                  await repo.updateFoodPreset(
                    id: existing.id,
                    name: nameCtrl.text,
                    mealCategory: meal,
                    defaultPortion: portionCtrl.text,
                  );
                }
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }
}
