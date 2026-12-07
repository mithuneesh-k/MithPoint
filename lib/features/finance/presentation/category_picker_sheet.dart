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
