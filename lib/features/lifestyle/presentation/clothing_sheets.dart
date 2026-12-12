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
