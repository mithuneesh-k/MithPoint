import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/module_providers.dart';
import '../../../core/utils/category_icons.dart';
import '../data/finance_repository.dart';

class CategoryPickerSheet extends ConsumerStatefulWidget {
  const CategoryPickerSheet({
    super.key,
    required this.isIncome,
    this.selectedCategoryId,
  });

  final bool isIncome;
  final String? selectedCategoryId;

  @override
  ConsumerState<CategoryPickerSheet> createState() =>
      _CategoryPickerSheetState();
}

class _CategoryPickerSheetState extends ConsumerState<CategoryPickerSheet> {
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(financeRepositoryProvider);
    final cs = Theme.of(context).colorScheme;

    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 6,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: StreamBuilder<List<FinanceCategory>>(
        stream: repo.watchCategories(),
        builder: (context, catSnap) {
          final allCats = (catSnap.data ?? const [])
              .where((c) => c.isIncome == widget.isIncome)
              .toList();

          return StreamBuilder<List<Transaction>>(
            stream: repo.watchTransactions(
              type: widget.isIncome ? 'income' : 'expense',
            ),
            builder: (context, txSnap) {
              final txs = txSnap.data ?? const [];
              final freq = <String, int>{};
              for (final t in txs.take(80)) {
                if (t.categoryId != null) {
                  freq[t.categoryId!] = (freq[t.categoryId!] ?? 0) + 1;
                }
              }
              final catById = {for (final c in allCats) c.id: c};
              final frequentIds = freq.entries.toList()
                ..sort((a, b) => b.value.compareTo(a.value));
              final frequentCats = frequentIds
                  .map((e) => catById[e.key])
                  .whereType<FinanceCategory>()
                  .take(4)
                  .toList();

              final q = _search.trim().toLowerCase();
              final filtered = q.isEmpty
                  ? allCats
                  : allCats
                      .where((c) => c.name.toLowerCase().contains(q))
                      .toList();

              final topLevel = filtered
                  .where((c) => c.parentCategoryId == null || q.isNotEmpty)
                  .toList();
              final subsByParent = <String, List<FinanceCategory>>{};
              for (final c in filtered) {
                if (c.parentCategoryId != null) {
                  subsByParent
                      .putIfAbsent(c.parentCategoryId!, () => [])
                      .add(c);
                }
              }

              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          widget.isIncome
                              ? 'Select Income Category'
                              : 'Select Expense Category',
                          style: Theme.of(context)
                              .textTheme
                              .titleLarge
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () =>
                            _quickAddCategory(context, repo, allCats),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('New'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    decoration: const InputDecoration(
                      hintText: 'Search categories...',
                      prefixIcon: Icon(Icons.search_rounded),
                      isDense: true,
                    ),
                    onChanged: (v) => setState(() => _search = v),
                  ),
                  if (frequentCats.isNotEmpty && q.isEmpty) ...[
                    const SizedBox(height: 12),
                    Text(
                      'Frequently Used',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: frequentCats.map((c) {
                        final color = CategoryIcons.parseHex(
                            c.colorHex, cs.primary);
                        final selected = c.id == widget.selectedCategoryId;
                        return ActionChip(
                          avatar: Icon(
                            CategoryIcons.forName(c.iconName),
                            size: 16,
                            color: selected ? cs.onPrimary : color,
                          ),
                          backgroundColor: selected
                              ? cs.primary
                              : color.withValues(alpha: 0.10),
                          label: Text(
                            c.name,
                            style: TextStyle(
                              color: selected ? cs.onPrimary : null,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          onPressed: () => Navigator.of(context).pop(c),
                        );
                      }).toList(),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Flexible(
                    child: GridView.builder(
                      shrinkWrap: true,
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 3,
                        mainAxisSpacing: 10,
                        crossAxisSpacing: 10,
                        childAspectRatio: 1.08,
                      ),
                      itemCount: topLevel.length,
                      itemBuilder: (context, i) {
                        final c = topLevel[i];
                        final color = CategoryIcons.parseHex(
                            c.colorHex, cs.primary);
                        final selected = c.id == widget.selectedCategoryId;
                        final subs = q.isEmpty
                            ? (subsByParent[c.id] ?? const <FinanceCategory>[])
                            : const <FinanceCategory>[];

                        return InkWell(
                          borderRadius: BorderRadius.circular(18),
                          onTap: () {
                            if (subs.isEmpty) {
                              Navigator.of(context).pop(c);
                            } else {
                              _pickParentOrSub(context, c, subs);
                            }
                          },
                          child: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: selected
                                  ? color.withValues(alpha: 0.18)
                                  : cs.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: selected
                                    ? color
                                    : cs.outlineVariant.withValues(alpha: 0.4),
                                width: selected ? 1.8 : 0.8,
                              ),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                CircleAvatar(
                                  radius: 20,
                                  backgroundColor:
                                      color.withValues(alpha: 0.15),
                                  child: Icon(
                                    CategoryIcons.forName(c.iconName),
                                    color: color,
                                    size: 20,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  c.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                if (subs.isNotEmpty)
                                  Text(
                                    '+${subs.length} sub',
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: cs.onSurfaceVariant,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _pickParentOrSub(
    BuildContext context,
    FinanceCategory parent,
    List<FinanceCategory> subs,
  ) async {
    final chosen = await showModalBottomSheet<FinanceCategory>(
      context: context,
      builder: (ctx) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.all(16),
        children: [
          ListTile(
            leading: Icon(CategoryIcons.forName(parent.iconName)),
            title: Text(parent.name,
                style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: const Text('Use main category'),
            onTap: () => Navigator.pop(ctx, parent),
          ),
          const Divider(),
          for (final s in subs)
            ListTile(
              leading: Icon(CategoryIcons.forName(s.iconName)),
              title: Text(s.name),
              onTap: () => Navigator.pop(ctx, s),
            ),
        ],
      ),
    );
    if (chosen != null && context.mounted) {
      Navigator.of(context).pop(chosen);
    }
  }

  Future<void> _quickAddCategory(
    BuildContext context,
    FinanceRepository repo,
    List<FinanceCategory> existing,
  ) async {
    final nameCtrl = TextEditingController();
    var iconName = CategoryIcons.selectableIconNames.first;
    var colorHex = CategoryIcons.selectableColors.first;
    String? parentId;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(
              widget.isIncome ? 'New Income Category' : 'New Expense Category'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  autofocus: true,
                  decoration:
                      const InputDecoration(labelText: 'Category Name'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String?>(
                  value: parentId,
                  decoration: const InputDecoration(
                      labelText: 'Parent Category (Optional)'),
                  items: [
                    const DropdownMenuItem<String?>(
                        value: null, child: Text('Top-level Category')),
                    ...existing
                        .where((c) => c.parentCategoryId == null)
                        .map((c) => DropdownMenuItem<String?>(
                            value: c.id, child: Text(c.name))),
                  ],
                  onChanged: (v) => setState(() => parentId = v),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: CategoryIcons.selectableIconNames.map((name) {
                    return ChoiceChip(
                      label: Icon(CategoryIcons.forName(name), size: 18),
                      selected: iconName == name,
                      onSelected: (_) => setState(() => iconName = name),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  children: CategoryIcons.selectableColors.map((hex) {
                    final color = CategoryIcons.parseHex(hex, Colors.blue);
                    return GestureDetector(
                      onTap: () => setState(() => colorHex = hex),
                      child: Container(
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                          border: colorHex == hex
                              ? Border.all(
                                  color: Theme.of(ctx).colorScheme.onSurface,
                                  width: 2.5,
                                )
                              : null,
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                if (nameCtrl.text.trim().isEmpty) return;
                await repo.createCategory(
                  name: nameCtrl.text,
                  parentCategoryId: parentId,
                  isIncome: widget.isIncome,
                  iconName: iconName,
                  colorHex: colorHex,
                );
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Create'),
            ),
          ],
        ),
      ),
    );
  }
}
