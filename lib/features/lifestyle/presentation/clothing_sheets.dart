import 'dart:io';

import 'package:flutter/material.dart';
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
                icon: const Icon(Icons.add_rounded, size: 18),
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
                icon: Icon(Icons.checkroom_rounded, size: 18),
              ),
              ButtonSegment(
                value: 'bottoms',
                label: Text('BOTTOMS'),
                icon: Icon(Icons.accessibility_new_rounded, size: 18),
              ),
            ],
            selected: {_collection},
            onSelectionChanged: (s) => setState(() => _collection = s.first),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: StreamBuilder<List<ClothingItem>>(
              stream: repo.watchClothingItems(collection: _collection),
              builder: (context, itemsSnap) {
                final items = itemsSnap.data ?? const [];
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
