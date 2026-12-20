import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/module_providers.dart';
import '../../../core/utils/category_icons.dart';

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
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: cs.onSurfaceVariant,
                  ),
                ),
                const Spacer(),
                TextButton.icon(
                  onPressed: () => _promptNewCategory(context, ref),
                  icon: const Icon(Icons.add_rounded, size: 16),
                  label: const Text('New Category'),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final cat in categories)
                  ChoiceChip(
                    avatar: Icon(
                      CategoryIcons.forName(cat.iconName),
                      size: 16,
                      color: selectedCategory.toLowerCase() ==
                              cat.name.toLowerCase()
                          ? cs.onSecondaryContainer
                          : CategoryIcons.parseHex(cat.colorHex, cs.primary),
                    ),
                    label: Text(cat.name),
                    selected: selectedCategory.toLowerCase() ==
                        cat.name.toLowerCase(),
                    onSelected: (_) => onSelected(cat.name),
                  ),
                if (selectedCategory.trim().isNotEmpty &&
                    !categories.any((c) =>
                        c.name.toLowerCase() ==
                        selectedCategory.trim().toLowerCase()))
                  ChoiceChip(
                    label: Text(selectedCategory),
                    selected: true,
                    onSelected: (_) {},
                  ),
              ],
            ),
          ],
        );
      },
    );
  }

  Future<void> _promptNewCategory(BuildContext context, WidgetRef ref) async {
    final ctrl = TextEditingController();
    final created = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New Dynamic Category'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            labelText: 'Category Name',
            hintText: 'e.g. Coding, Reading, Social',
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
              final canonical = await ref
                  .read(categoryRepositoryProvider)
                  .ensureCategory(name);
              if (ctx.mounted) Navigator.pop(ctx, canonical);
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
    if (created != null && created.isNotEmpty) {
      onSelected(created);
    }
  }
}
