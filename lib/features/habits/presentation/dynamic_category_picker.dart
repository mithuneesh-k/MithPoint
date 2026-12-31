import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/module_providers.dart';
import '../../../core/utils/category_icons.dart';
import '../../../core/widgets/icon_color_picker.dart';
import '../../../core/widgets/mith_glossy_ui.dart';
import '../../../core/widgets/pillar_radar_card.dart';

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
        final resolvedPillar =
            PillarAnalyticsEngine.resolvePillar(selectedCategory, categories);
        final pillarMeta =
            resolvedPillar != null ? MithPillars.byName(resolvedPillar) : null;
        final catColor = pillarMeta != null
            ? (pillarMeta.name == 'Life' ? const Color(0xFF475569) : pillarMeta.color)
            : (matched != null
                ? CategoryIcons.parseHex(matched.colorHex, cs.primary)
                : cs.primary);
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
              resolvedPillar != null
                  ? '$resolvedPillar · ${selectedCategory.trim().isEmpty ? resolvedPillar : selectedCategory}'
                  : (selectedCategory.trim().isEmpty ? 'General' : selectedCategory),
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
  String _selectedPillar = 'Body';
  bool _initializedPillar = false;

  @override
  Widget build(BuildContext context) {
    final catRepo = ref.watch(categoryRepositoryProvider);
    final cs = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;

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
            if (!_initializedPillar && all.isNotEmpty) {
              _initializedPillar = true;
              _selectedPillar = PillarAnalyticsEngine.resolvePillar(
                    widget.selectedCategory,
                    all,
                  ) ??
                  'Body';
            }

            final filtered = all.where((c) {
              final p = c.pillar.trim().isNotEmpty
                  ? c.pillar.trim()
                  : (MithPillars.resolveFromName(c.name) ?? '');
              return p.toLowerCase() == _selectedPillar.toLowerCase();
            }).toList();

            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Life Pillar & Category',
                          style: Theme.of(context)
                              .textTheme
                              .titleLarge
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: () => _showCategoryDialog(
                          context,
                          ref,
                          defaultPillar: _selectedPillar,
                        ),
                        icon: const Icon(LucideIcons.plus, size: 18),
                        label: const Text('New'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  // ONLY the 5 Life Pillars
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: MithPillars.all.map((p) {
                      final active = p.name == _selectedPillar;
                      return ChoiceChip(
                        showCheckmark: false,
                        selected: active,
                        selectedColor: p.badgeBg(brightness),
                        backgroundColor: cs.surface,
                        side: BorderSide(
                          color: active
                              ? p.ringColor
                              : p.badgeBorder(brightness),
                          width: active ? 1.6 : 1.0,
                        ),
                        avatar: Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: p.dotColor,
                            shape: BoxShape.circle,
                            border: Border.all(color: p.ringColor, width: 1.2),
                          ),
                        ),
                        label: Text(
                          p.name,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: p.badgeText(brightness),
                          ),
                        ),
                        onSelected: (_) =>
                            setState(() => _selectedPillar = p.name),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: filtered.isEmpty
                        ? Center(
                            child: Text(
                              'No categories under $_selectedPillar',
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
                              final pm = MithPillars.byName(_selectedPillar);
                              final accent = pm.name == 'Life'
                                  ? const Color(0xFF475569)
                                  : pm.color;
                              final isSelected = cat.name.toLowerCase() ==
                                  widget.selectedCategory.toLowerCase();
                              return ListTile(
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                selected: isSelected,
                                selectedTileColor:
                                    pm.badgeBg(brightness),
                                leading: CircleAvatar(
                                  radius: 18,
                                  backgroundColor:
                                      pm.badgeBg(brightness),
                                  child: Icon(
                                    CategoryIcons.forName(cat.iconName),
                                    color: accent,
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
                                        defaultPillar: _selectedPillar,
                                      ),
                                    ),
                                    if (cat.name.toLowerCase() != 'general' &&
                                        cat.name.toLowerCase() !=
                                            _selectedPillar.toLowerCase())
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
    required String defaultPillar,
  }) async {
    final ctrl = TextEditingController(text: existing?.name ?? '');
    var pillar = existing != null && existing.pillar.trim().isNotEmpty
        ? existing.pillar.trim()
        : defaultPillar;
    var iconName = existing?.iconName ?? 'category';
    var colorHex = existing?.colorHex ?? MithPillars.hexFor(pillar);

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
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: MithPillars.all.any((p) => p.name == pillar)
                      ? pillar
                      : 'Body',
                  decoration: const InputDecoration(
                    labelText: 'Life Pillar',
                    isDense: true,
                  ),
                  items: [
                    for (final p in MithPillars.all)
                      DropdownMenuItem(value: p.name, child: Text(p.name)),
                  ],
                  onChanged: (v) {
                    if (v != null) {
                      setState(() {
                        pillar = v;
                        colorHex = MithPillars.hexFor(v);
                      });
                    }
                  },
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
                    pillar: pillar,
                  );
                  if (ctx.mounted) Navigator.pop(ctx, canonical);
                } else {
                  await repo.updateCategory(
                    id: existing.id,
                    name: name,
                    iconName: iconName,
                    colorHex: colorHex,
                    linkedFinanceCategoryId: existing.linkedFinanceCategoryId,
                    pillar: pillar,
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
