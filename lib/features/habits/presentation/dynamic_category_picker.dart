import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/module_providers.dart';
import '../../../core/utils/category_icons.dart';
import '../../../core/widgets/icon_color_picker.dart';

class DynamicCategoryPicker extends ConsumerWidget {
  const DynamicCategoryPicker({
    super.key,
    required this.selectedCategory,
    required this.onSelected,
    this.label = 'Category',
  });

  final String selectedCategory;
  final ValueChanged<String> onSelected;
  final String label;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catRepo = ref.watch(categoryRepositoryProvider);
    final cs = Theme.of(context).colorScheme;

    return StreamBuilder<List<LifeCategory>>(
      stream: catRepo.watchCategories(),
      builder: (context, snap) {
        final categories = snap.data ?? const [];
        final matched = categories.cast<LifeCategory?>().firstWhere(
              (c) => c!.name.toLowerCase() == selectedCategory.toLowerCase(),
              orElse: () => null,
            );
        final catColor = matched != null
            ? CategoryIcons.parseHex(matched.colorHex, cs.primary)
            : cs.primary;
        final catIcon = matched != null
            ? CategoryIcons.forName(matched.iconName)
            : LucideIcons.shapes;

        return InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => _openCategorySheet(context, ref),
          child: InputDecorator(
            decoration: InputDecoration(
              labelText: label,
              prefixIcon: Icon(catIcon, color: catColor, size: 20),
              suffixIcon: const Icon(LucideIcons.chevron_down),
              isDense: true,
            ),
            child: Text(
              selectedCategory.trim().isEmpty ? 'General' : selectedCategory,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
            ),
          ),
        );
      },
    );
  }

  Future<void> _openCategorySheet(BuildContext context, WidgetRef ref) async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => _LifeCategoryManagerSheet(
        selectedCategory: selectedCategory,
      ),
    );
    if (picked != null && picked.isNotEmpty) {
      onSelected(picked);
    }
  }
}

class _LifeCategoryManagerSheet extends ConsumerStatefulWidget {
  const _LifeCategoryManagerSheet({required this.selectedCategory});

  final String selectedCategory;

  @override
  ConsumerState<_LifeCategoryManagerSheet> createState() =>
      _LifeCategoryManagerSheetState();
}

class _LifeCategoryManagerSheetState
    extends ConsumerState<_LifeCategoryManagerSheet> {
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final catRepo = ref.watch(categoryRepositoryProvider);
    final cs = Theme.of(context).colorScheme;
    final q = _search.trim().toLowerCase();

    return DraggableScrollableSheet(
      initialChildSize: 0.7,
      minChildSize: 0.45,
      maxChildSize: 0.92,
      expand: false,
      builder: (ctx, scrollCtrl) {
        return StreamBuilder<List<LifeCategory>>(
          stream: catRepo.watchCategories(),
          builder: (context, snap) {
            final all = snap.data ?? const [];
            final filtered = q.isEmpty
                ? all
                : all
                    .where((c) => c.name.toLowerCase().contains(q))
                    .toList();

            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Select or Manage Category',
                          style: Theme.of(context)
                              .textTheme
                              .titleLarge
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: () => _showCategoryDialog(context, ref),
                        icon: const Icon(LucideIcons.plus, size: 18),
                        label: const Text('New'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    decoration: const InputDecoration(
                      hintText: 'Search categories...',
                      prefixIcon: Icon(LucideIcons.search, size: 20),
                      isDense: true,
                    ),
                    onChanged: (v) => setState(() => _search = v),
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: filtered.isEmpty
                        ? Center(
                            child: Text(
                              'No categories found',
                              style: TextStyle(color: cs.onSurfaceVariant),
                            ),
                          )
                        : ListView.separated(
                            controller: scrollCtrl,
                            itemCount: filtered.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 4),
                            itemBuilder: (_, i) {
                              final cat = filtered[i];
                              final color = CategoryIcons.parseHex(
                                  cat.colorHex, cs.primary);
                              final isSelected = cat.name.toLowerCase() ==
                                  widget.selectedCategory.toLowerCase();
                              return ListTile(
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                selected: isSelected,
                                selectedTileColor:
                                    color.withValues(alpha: 0.12),
                                leading: CircleAvatar(
                                  radius: 18,
                                  backgroundColor:
                                      color.withValues(alpha: 0.16),
                                  child: Icon(
                                    CategoryIcons.forName(cat.iconName),
                                    color: color,
                                    size: 18,
                                  ),
                                ),
                                title: Text(
                                  cat.name,
                                  style: TextStyle(
                                    fontWeight: isSelected
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                  ),
                                ),
                                onTap: () => Navigator.of(context).pop(cat.name),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      tooltip: 'Edit category',
                                      icon: const Icon(LucideIcons.pencil,
                                          size: 18),
                                      onPressed: () => _showCategoryDialog(
                                        context,
                                        ref,
                                        existing: cat,
                                      ),
                                    ),
                                    if (cat.name.toLowerCase() != 'general')
                                      IconButton(
                                        tooltip: 'Delete category',
                                        icon: const Icon(
                                            LucideIcons.trash,
                                            size: 18),
                                        onPressed: () =>
                                            catRepo.deleteCategory(cat.id),
                                      ),
                                  ],
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _showCategoryDialog(
    BuildContext context,
    WidgetRef ref, {
    LifeCategory? existing,
  }) async {
    final ctrl = TextEditingController(text: existing?.name ?? '');
    var iconName = existing?.iconName ?? 'category';
    var colorHex = existing?.colorHex ?? '#2563EB';

    final savedName = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(existing == null ? 'New Category' : 'Edit Category'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: ctrl,
                  autofocus: true,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Category Name',
                    hintText: 'e.g. Coding, Reading, Social',
                  ),
                ),
                const SizedBox(height: 14),
                IconAndColorSelectorRow(
                  iconName: iconName,
                  colorHex: colorHex,
                  onIconChanged: (v) => setState(() => iconName = v),
                  onColorChanged: (v) => setState(() => colorHex = v),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                final name = ctrl.text.trim();
                if (name.isEmpty) return;
                final repo = ref.read(categoryRepositoryProvider);
                if (existing == null) {
                  final canonical = await repo.ensureCategory(
                    name,
                    iconName: iconName,
                    colorHex: colorHex,
                  );
                  if (ctx.mounted) Navigator.pop(ctx, canonical);
                } else {
                  await repo.updateCategory(
                    id: existing.id,
                    name: name,
                    iconName: iconName,
                    colorHex: colorHex,
                    linkedFinanceCategoryId: existing.linkedFinanceCategoryId,
                  );
                  if (ctx.mounted) Navigator.pop(ctx, name);
                }
              },
              child: Text(existing == null ? 'Create' : 'Save'),
            ),
          ],
        ),
      ),
    );

    if (savedName != null && savedName.isNotEmpty && existing == null && mounted) {
      Navigator.of(context).pop(savedName);
    }
  }
}
