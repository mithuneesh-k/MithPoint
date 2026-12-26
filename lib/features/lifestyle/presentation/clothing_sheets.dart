import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/module_providers.dart';
import '../data/lifestyle_repository.dart';

class ClothingLibrarySheet extends ConsumerStatefulWidget {
  const ClothingLibrarySheet({
    super.key,
    this.selectForDateKey,
    this.initialCollection = 'tops',
  });

  final String? selectForDateKey;
  final String initialCollection;

  @override
  ConsumerState<ClothingLibrarySheet> createState() =>
      _ClothingLibrarySheetState();
}

class _ClothingLibrarySheetState extends ConsumerState<ClothingLibrarySheet> {
  late String _collection;
  String _search = '';

  @override
  void initState() {
    super.initState();
    _collection = widget.initialCollection;
  }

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
                  widget.selectForDateKey != null
                      ? 'Select Outfit'
                      : 'Clothing Library',
                  style: Theme.of(context)
                      .textTheme
                      .titleLarge
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              FilledButton.tonalIcon(
                onPressed: () => _editItemDialog(context, repo),
                icon: const Icon(LucideIcons.plus, size: 18),
                label: const Text('Add Item'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(
                value: 'tops',
                label: Text('TOPS'),
                icon: Icon(LucideIcons.shirt, size: 18),
              ),
              ButtonSegment(
                value: 'bottoms',
                label: Text('BOTTOMS'),
                icon: Icon(LucideIcons.stretch_horizontal, size: 18),
              ),
            ],
            selected: {_collection},
            onSelectionChanged: (s) => setState(() => _collection = s.first),
          ),
          const SizedBox(height: 10),
          TextField(
            decoration: const InputDecoration(
              hintText: 'Search clothes...',
              prefixIcon: Icon(LucideIcons.search, size: 18),
              isDense: true,
            ),
            onChanged: (v) => setState(() => _search = v),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: StreamBuilder<List<ClothingItem>>(
              stream: repo.watchClothingItems(collection: _collection),
              builder: (context, itemsSnap) {
                final rawItems = itemsSnap.data ?? const [];
                final q = _search.trim().toLowerCase();
                final items = q.isEmpty
                    ? rawItems
                    : rawItems
                        .where((c) =>
                            c.name.toLowerCase().contains(q) ||
                            c.subCategory.toLowerCase().contains(q) ||
                            c.colorName.toLowerCase().contains(q))
                        .toList();
                if (items.isEmpty) {
                  return Center(
                    child: Text('No $_collection saved yet.'),
                  );
                }

                if (widget.selectForDateKey == null) {
                  return _buildList(context, repo, items, const {}, cs);
                }

                return StreamBuilder<List<ClothingItem>>(
                  stream:
                      repo.watchWornClothingForDate(widget.selectForDateKey!),
                  builder: (context, wornSnap) {
                    final wornIds =
                        (wornSnap.data ?? const []).map((c) => c.id).toSet();
                    return _buildList(context, repo, items, wornIds, cs);
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildList(
    BuildContext context,
    LifestyleRepository repo,
    List<ClothingItem> items,
    Set<String> wornIds,
    ColorScheme cs,
  ) {
    return ListView.separated(
      itemCount: items.length,
      separatorBuilder: (_, __) => const SizedBox(height: 6),
      itemBuilder: (context, i) {
        final item = items[i];
        final isWorn = wornIds.contains(item.id);
        final hasImage =
            item.imagePath != null && File(item.imagePath!).existsSync();

        return Card(
          color: isWorn ? cs.primaryContainer.withValues(alpha: 0.45) : null,
          child: ListTile(
            onTap: widget.selectForDateKey != null
                ? () => repo.toggleClothingWorn(
                      dateKey: widget.selectForDateKey!,
                      item: item,
                    )
                : null,
            leading: hasImage
                ? ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.file(
                      File(item.imagePath!),
                      width: 44,
                      height: 44,
                      fit: BoxFit.cover,
                    ),
                  )
                : CircleAvatar(
                    backgroundColor: isWorn
                        ? cs.primary
                        : cs.surfaceContainerHighest,
                    child: Icon(
                      isWorn ? LucideIcons.check : LucideIcons.shirt,
                      color: isWorn ? cs.onPrimary : cs.onSurfaceVariant,
                      size: 20,
                    ),
                  ),
            title: Text(item.name,
                style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text(
              [
                item.subCategory,
                if (item.colorName.isNotEmpty) item.colorName,
                if (item.description.isNotEmpty) item.description,
              ].join(' • '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: const Icon(LucideIcons.pencil, size: 18),
                  onPressed: () =>
                      _editItemDialog(context, repo, existing: item),
                ),
                IconButton(
                  icon: const Icon(LucideIcons.trash, size: 18),
                  onPressed: () => repo.deleteClothingItem(item.id),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _editItemDialog(
    BuildContext context,
    LifestyleRepository repo, {
    ClothingItem? existing,
  }) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final colorCtrl = TextEditingController(text: existing?.colorName ?? '');
    final descCtrl = TextEditingController(text: existing?.description ?? '');
    var collection = existing?.collection ?? _collection;
    var subCat = existing?.subCategory ??
        (collection == 'tops' ? 'Shirts' : 'Jeans');
    String? imagePath = existing?.imagePath;

    final topSubs = ['Shirts', 'T-shirts', 'Other tops'];
    final bottomSubs = ['Jeans', 'Trousers', 'Shorts', 'Other bottoms'];

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) {
          final subs = collection == 'tops' ? topSubs : bottomSubs;
          if (!subs.contains(subCat)) subCat = subs.first;
          return AlertDialog(
            title:
                Text(existing == null ? 'Add Clothing Item' : 'Edit Clothing'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(labelText: 'Item Name'),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    value: collection,
                    decoration: const InputDecoration(labelText: 'Collection'),
                    items: const [
                      DropdownMenuItem(value: 'tops', child: Text('Tops')),
                      DropdownMenuItem(
                          value: 'bottoms', child: Text('Bottoms')),
                    ],
                    onChanged: (v) =>
                        setState(() => collection = v ?? 'tops'),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    value: subCat,
                    decoration: const InputDecoration(labelText: 'Type'),
                    items: subs
                        .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                        .toList(),
                    onChanged: (v) => setState(() => subCat = v ?? subs.first),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: colorCtrl,
                    decoration:
                        const InputDecoration(labelText: 'Colour (Optional)'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: descCtrl,
                    decoration: const InputDecoration(
                        labelText: 'Description (Optional)'),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final picked = await ImagePicker()
                          .pickImage(source: ImageSource.gallery);
                      if (picked != null) {
                        setState(() => imagePath = picked.path);
                      }
                    },
                    icon: const Icon(LucideIcons.image, size: 18),
                    label: Text(
                        imagePath != null ? 'Photo Attached' : 'Attach Photo'),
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
                  if (existing == null) {
                    await repo.addClothingItem(
                      name: nameCtrl.text,
                      collection: collection,
                      subCategory: subCat,
                      colorName: colorCtrl.text,
                      description: descCtrl.text,
                      imagePath: imagePath,
                    );
                  } else {
                    await repo.updateClothingItem(
                      id: existing.id,
                      name: nameCtrl.text,
                      collection: collection,
                      subCategory: subCat,
                      colorName: colorCtrl.text,
                      description: descCtrl.text,
                      imagePath: imagePath,
                    );
                  }
                  if (ctx.mounted) Navigator.pop(ctx);
                },
                child: const Text('Save'),
              ),
            ],
          );
        },
      ),
    );
  }
}
