import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/providers/module_providers.dart';
import '../../../core/utils/category_icons.dart';
import '../../../core/widgets/icon_color_picker.dart';
import '../../people/presentation/contact_profile_screen.dart';
import 'piggy_bank_widget.dart';
import 'transaction_form_sheet.dart';

class CashewBudgetsSheet extends ConsumerStatefulWidget {
  const CashewBudgetsSheet({super.key});

  @override
  ConsumerState<CashewBudgetsSheet> createState() => _CashewBudgetsSheetState();
}

class _CashewBudgetsSheetState extends ConsumerState<CashewBudgetsSheet> {
  static const _colors = [
    '#16A36A',
    '#0D9488',
    '#3B82F6',
    '#2563EB',
    '#7C3AED',
    '#EF4444',
    '#F97316',
    '#EAB308',
  ];

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(financeRepositoryProvider);
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      floatingActionButton: FloatingActionButton(
        onPressed: () => _openAddBudgetDialog(context),
        child: const Icon(LucideIcons.plus),
      ),
      body: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Budgets (Expense & Savings)',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: StreamBuilder<List<Budget>>(
                stream: repo.watchBudgets(),
                builder: (ctx, bSnap) {
                  final budgets = bSnap.data ?? const <Budget>[];
                  if (budgets.isEmpty) {
                    return Center(
                      child: Text(
                        'No budgets yet. Tap + to create an Expense or Savings budget.',
                        style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12.5),
                      ),
                    );
                  }
                  return StreamBuilder<List<Transaction>>(
                    stream: repo.watchTransactions(),
                    builder: (ctx, tSnap) {
                      final txs = tSnap.data ?? const <Transaction>[];
                      return ListView.separated(
                        padding: const EdgeInsets.only(bottom: 88),
                        itemCount: budgets.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (_, idx) {
                          final b = budgets[idx];
                          final isSavings = b.budgetKind == 'savings';
                          final catIds = (jsonDecode(b.categoryIdsJson) as List<dynamic>)
                              .map((e) => e.toString())
                              .toSet();
                          if (catIds.isEmpty && b.categoryId != null) {
                            catIds.add(b.categoryId!);
                          }
                          final actual = txs.where((t) {
                            if (t.occurredAt.isBefore(b.startDate) ||
                                t.occurredAt.isAfter(b.endDate)) {
                              return false;
                            }
                            if (catIds.isNotEmpty && !catIds.contains(t.categoryId)) {
                              return false;
                            }
                            return isSavings
                                ? (t.type == 'income' || t.type == 'transfer')
                                : t.type == 'expense';
                          }).fold<int>(0, (s, t) => s + t.amountMinor);
                          final ratio = b.amountMinor <= 0
                              ? 0.0
                              : (actual / b.amountMinor).clamp(0.0, 1.0);
                          final remain = (b.amountMinor - actual).clamp(0, b.amountMinor);
                          final color = CategoryIcons.parseHex(b.colorHex, cs.primary);
                          return Card(
                            child: InkWell(
                              borderRadius: BorderRadius.circular(16),
                              onTap: () => _openAddBudgetDialog(context, existing: b),
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 8, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: color,
                                            borderRadius: BorderRadius.circular(999),
                                          ),
                                          child: Text(
                                            isSavings ? 'Savings Budget' : 'Expense Budget',
                                            style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 10,
                                                fontWeight: FontWeight.w700),
                                          ),
                                        ),
                                        const Spacer(),
                                        IconButton(
                                          icon: const Icon(LucideIcons.trash, size: 16),
                                          onPressed: () => repo.deleteBudget(b.id),
                                        ),
                                      ],
                                    ),
                                    Text(b.name,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w800, fontSize: 15)),
                                    Text(
                                      '${DateFormat('dd-MM-yyyy').format(b.startDate)} – ${DateFormat('dd-MM-yyyy').format(b.endDate)} · ${b.periodCount} ${b.periodType}',
                                      style: TextStyle(
                                          fontSize: 11, color: cs.onSurfaceVariant),
                                    ),
                                    const SizedBox(height: 8),
                                    LinearProgressIndicator(
                                      value: ratio,
                                      color: color,
                                      minHeight: 8,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      '₹${(actual / 100).toStringAsFixed(0)} / ₹${(b.amountMinor / 100).toStringAsFixed(0)} (${(ratio * 100).round()}% · ₹${(remain / 100).toStringAsFixed(0)} left)',
                                      style: const TextStyle(
                                          fontSize: 12, fontWeight: FontWeight.w700),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openAddBudgetDialog(BuildContext context, {Budget? existing}) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final amtCtrl = TextEditingController(
      text: existing != null ? (existing.amountMinor / 100).toStringAsFixed(0) : '',
    );
    final countCtrl = TextEditingController(text: '${existing?.periodCount ?? 1}');
    String kind = existing?.budgetKind ?? 'expense';
    String periodType = existing?.periodType ?? 'month';
    String trackMode = existing?.trackingMode ?? 'all';
    String colorHex = existing?.colorHex ?? _colors[3];
    final start = existing?.startDate ?? DateTime.now();
    final selectedCats = <String>{
      if (existing != null)
        ...(jsonDecode(existing.categoryIdsJson) as List<dynamic>).map((e) => e.toString()),
    };
    final cats = await ref.read(financeRepositoryProvider).watchCategories().first;
    if (!context.mounted) return;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('Add Budget'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'expense', label: Text('Expense')),
                    ButtonSegment(value: 'savings', label: Text('Savings')),
                  ],
                  selected: {kind},
                  onSelectionChanged: (s) => setDlg(() => kind = s.first),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Budget Name'),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: amtCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Amount (₹)'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: countCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Every'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    DropdownButton<String>(
                      value: periodType,
                      items: const [
                        DropdownMenuItem(value: 'week', child: Text('Wk')),
                        DropdownMenuItem(value: 'month', child: Text('Mo')),
                        DropdownMenuItem(value: 'year', child: Text('Yr')),
                      ],
                      onChanged: (v) => setDlg(() => periodType = v ?? 'month'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final hex in _colors)
                      GestureDetector(
                        onTap: () => setDlg(() => colorHex = hex),
                        child: CircleAvatar(
                          radius: 12,
                          backgroundColor: CategoryIcons.parseHex(hex, Colors.blue),
                          child: colorHex == hex
                              ? const Icon(Icons.check, size: 14, color: Colors.white)
                              : null,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  children: [
                    ChoiceChip(
                      label: const Text('Added only'),
                      selected: trackMode == 'added_only',
                      onSelected: (_) => setDlg(() => trackMode = 'added_only'),
                    ),
                    ChoiceChip(
                      label: const Text('All transactions'),
                      selected: trackMode == 'all',
                      onSelected: (_) => setDlg(() => trackMode = 'all'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 4,
                  children: [
                    for (final c in cats.take(12))
                      FilterChip(
                        label: Text(c.name, style: const TextStyle(fontSize: 11)),
                        selected: selectedCats.contains(c.id),
                        onSelected: (sel) => setDlg(() {
                          if (sel) {
                            selectedCats.add(c.id);
                          } else {
                            selectedCats.remove(c.id);
                          }
                        }),
                      ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                final amt = double.tryParse(amtCtrl.text.trim()) ?? 0;
                if (nameCtrl.text.trim().isEmpty || amt <= 0) return;
                final count = (int.tryParse(countCtrl.text.trim()) ?? 1).clamp(1, 52);
                final end = periodType == 'week'
                    ? start.add(Duration(days: count * 7 - 1))
                    : (periodType == 'year'
                        ? DateTime(start.year + count, start.month, start.day)
                        : DateTime(start.year, start.month + count, start.day));
                await ref.read(financeRepositoryProvider).createBudget(
                      name: nameCtrl.text,
                      amountMinor: (amt * 100).round(),
                      periodType: periodType,
                      periodCount: count,
                      startDate: start,
                      endDate: end,
                      categoryId: selectedCats.isNotEmpty ? selectedCats.first : null,
                      budgetKind: kind,
                      trackingMode: trackMode,
                      categoryIdsJson: jsonEncode(selectedCats.toList()),
                      colorHex: colorHex,
                    );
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

class PiggyBanksSheet extends ConsumerStatefulWidget {
  const PiggyBanksSheet({super.key});

  @override
  ConsumerState<PiggyBanksSheet> createState() => _PiggyBanksSheetState();
}

class _PiggyBanksSheetState extends ConsumerState<PiggyBanksSheet> {
  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(financeRepositoryProvider);
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      floatingActionButton: FloatingActionButton(
        onPressed: () => _openAddPiggyDialog(context),
        child: const Icon(LucideIcons.plus),
      ),
      body: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Virtual Piggy Banks',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: StreamBuilder<List<SavingsGoal>>(
                stream: repo.watchSavingsGoals(),
                builder: (ctx, snap) {
                  final list = snap.data ?? const <SavingsGoal>[];
                  if (list.isEmpty) {
                    return Center(
                      child: Text(
                        'No piggy banks yet. Tap + to dedicate one!',
                        style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12.5),
                      ),
                    );
                  }
                  return ListView.separated(
                    padding: const EdgeInsets.only(bottom: 88),
                    itemCount: list.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (_, idx) {
                    final g = list[idx];
                    final color = CategoryIcons.parseHex(g.colorHex, cs.primary);
                    final pct = g.targetAmountMinor <= 0
                        ? 0.0
                        : (g.currentAmountMinor / g.targetAmountMinor).clamp(0.0, 1.0);
                    return Card(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () => _openPiggyLedgerSheet(context, g),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            children: [
                              PiggyBankGraphic(
                                color: color,
                                size: g.piggySize,
                                progress: pct,
                                isBroken: g.isCompleted,
                                label: '${(pct * 100).round()}%',
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(g.name,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 15.5)),
                                    if (g.purpose.isNotEmpty)
                                      Text(g.purpose,
                                          style: TextStyle(
                                              fontSize: 11.5,
                                              color: cs.onSurfaceVariant)),
                                    const SizedBox(height: 4),
                                    Text(
                                      '₹${(g.currentAmountMinor / 100).toStringAsFixed(0)} / ₹${(g.targetAmountMinor / 100).toStringAsFixed(0)}',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 13),
                                    ),
                                    Text(
                                      g.hasDefiniteEnd && g.targetDate != null
                                          ? 'Break Date: ${DateFormat('dd-MM-yyyy').format(g.targetDate!)}'
                                          : 'Open-ended saving',
                                      style: TextStyle(
                                          fontSize: 11,
                                          color: cs.onSurfaceVariant),
                                    ),
                                    const SizedBox(height: 6),
                                    Wrap(
                                      spacing: 6,
                                      children: [
                                        ActionChip(
                                          label: const Text('+ Drop Money'),
                                          visualDensity: VisualDensity.compact,
                                          onPressed: () =>
                                              _openPiggyLedgerSheet(context, g),
                                        ),
                                        IconButton(
                                          icon: const Icon(LucideIcons.trash,
                                              size: 16),
                                          onPressed: () =>
                                              repo.deleteSavingsGoal(g.id),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
      ),
    );
  }

  Future<void> _openPiggyLedgerSheet(BuildContext context, SavingsGoal initialGoal) async {
    final amtCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    final repo = ref.read(financeRepositoryProvider);
    final accounts = await repo.watchAccounts().first;
    var selectedAccId = accounts.firstOrNull?.id;
    if (!context.mounted) return;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 16,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.78,
            child: StreamBuilder<List<SavingsGoal>>(
              stream: repo.watchSavingsGoals(),
              builder: (_, gSnap) {
                final g = (gSnap.data ?? const <SavingsGoal>[])
                        .where((x) => x.id == initialGoal.id)
                        .firstOrNull ??
                    initialGoal;
                final color = CategoryIcons.parseHex(
                    g.colorHex, Theme.of(ctx).colorScheme.primary);
                final pct = g.targetAmountMinor <= 0
                    ? 0.0
                    : (g.currentAmountMinor / g.targetAmountMinor)
                        .clamp(0.0, 1.0);

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            g.name,
                            style: const TextStyle(
                                fontSize: 18, fontWeight: FontWeight.w800),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(LucideIcons.x),
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            color.withValues(alpha: 0.12),
                            Colors.amber.withValues(alpha: 0.08),
                          ],
                        ),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: color.withValues(alpha: 0.25)),
                      ),
                      child: Row(
                        children: [
                          PiggyBankGraphic(
                            color: color,
                            size: 'large',
                            progress: pct,
                            isBroken: g.isCompleted,
                            label: '${(pct * 100).round()}%',
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '₹${(g.currentAmountMinor / 100).toStringAsFixed(0)} / ₹${(g.targetAmountMinor / 100).toStringAsFixed(0)}',
                                  style: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w900),
                                ),
                                if (g.purpose.isNotEmpty)
                                  Text(g.purpose,
                                      style: const TextStyle(fontSize: 12)),
                                Text(
                                  g.hasDefiniteEnd && g.targetDate != null
                                      ? 'Break Date: ${DateFormat('dd-MM-yyyy').format(g.targetDate!)}'
                                      : 'Open-ended saving',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: Theme.of(ctx)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      children: [
                        for (final preset in [50, 100, 200, 500])
                          ActionChip(
                            label: Text('+₹$preset'),
                            visualDensity: VisualDensity.compact,
                            onPressed: () => amtCtrl.text = '$preset',
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: TextField(
                            controller: amtCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              isDense: true,
                              labelText: 'Amount ₹',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          flex: 3,
                          child: TextField(
                            controller: noteCtrl,
                            decoration: const InputDecoration(
                              isDense: true,
                              labelText: 'Note',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        FilledButton(
                          onPressed: () async {
                            final amt = double.tryParse(amtCtrl.text.trim()) ?? 0;
                            if (amt <= 0) return;
                            final minor = (amt * 100).round();
                            if (selectedAccId != null) {
                              await repo.addTransaction(
                                accountId: selectedAccId,
                                categoryId: 'cat_savings',
                                amountMinor: minor,
                                type: 'transfer',
                                title: g.name,
                                note: noteCtrl.text.trim(),
                                paymentMethod: 'Piggy Bank',
                                occurredAt: DateTime.now(),
                                goalId: g.id,
                                decisionLeaf: 'good',
                              );
                            } else {
                              await repo.contributeToGoal(g.id, minor);
                            }
                            amtCtrl.clear();
                            noteCtrl.clear();
                          },
                          child: const Text('Drop'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'Deposits',
                      style:
                          TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 4),
                    Expanded(
                      child: StreamBuilder<List<Transaction>>(
                        stream: repo.watchTransactions(),
                        builder: (_, tSnap) {
                          final entries = (tSnap.data ?? const <Transaction>[])
                              .where((t) => t.goalId == g.id)
                              .toList();
                          if (entries.isEmpty) {
                            return const Center(
                              child: Text('No deposits recorded yet.',
                                  style: TextStyle(fontSize: 12)),
                            );
                          }
                          return ListView.builder(
                            itemCount: entries.length,
                            itemBuilder: (_, idx) {
                              final t = entries[idx];
                              return ListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                title: Text(t.note.isNotEmpty ? t.note : t.title),
                                subtitle: Text(DateFormat('dd-MM-yyyy').format(t.occurredAt)),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      '+₹${(t.amountMinor / 100).toStringAsFixed(0)}',
                                      style: const TextStyle(
                                          color: Color(0xFF16A36A),
                                          fontWeight: FontWeight.w800),
                                    ),
                                    IconButton(
                                      icon: const Icon(LucideIcons.trash, size: 15),
                                      onPressed: () async {
                                        await repo.deleteTransaction(t.id);
                                        await repo.contributeToGoal(g.id, -t.amountMinor);
                                      },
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
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openAddPiggyDialog(BuildContext context) async {
    final nameCtrl = TextEditingController();
    final purposeCtrl = TextEditingController();
    final targetCtrl = TextEditingController();
    String size = 'medium';
    String colorHex = '#2563EB';
    bool hasDefinite = false;
    DateTime? breakDate;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('New Piggy Bank'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Name (e.g. Next Sunscreen)'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: purposeCtrl,
                  decoration: const InputDecoration(labelText: 'Purpose / Item'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: targetCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Target (₹)'),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final s in ['small', 'medium', 'large'])
                      ChoiceChip(
                        label: Text(s),
                        selected: size == s,
                        onSelected: (_) => setDlg(() => size = s),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final hex in ['#2563EB', '#16A36A', '#EC4899', '#F59E0B', '#7C3AED'])
                      GestureDetector(
                        onTap: () => setDlg(() => colorHex = hex),
                        child: CircleAvatar(
                          radius: 12,
                          backgroundColor: CategoryIcons.parseHex(hex, Colors.blue),
                          child: colorHex == hex
                              ? const Icon(Icons.check, size: 14, color: Colors.white)
                              : null,
                        ),
                      ),
                    ActionChip(
                      label: const Text('Palette', style: TextStyle(fontSize: 11)),
                      visualDensity: VisualDensity.compact,
                      onPressed: () async {
                        final picked = await showColorPaletteSheet(
                          ctx,
                          currentHex: colorHex,
                        );
                        if (picked != null) setDlg(() => colorHex = picked);
                      },
                    ),
                  ],
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Definite Break Date', style: TextStyle(fontSize: 13)),
                  value: hasDefinite,
                  onChanged: (v) async {
                    setDlg(() => hasDefinite = v ?? false);
                    if (hasDefinite && breakDate == null) {
                      final picked = await showDatePicker(
                        context: ctx,
                        initialDate: DateTime.now().add(const Duration(days: 30)),
                        firstDate: DateTime.now(),
                        lastDate: DateTime(2040),
                      );
                      if (picked != null) setDlg(() => breakDate = picked);
                    }
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                final target = double.tryParse(targetCtrl.text.trim()) ?? 0;
                if (nameCtrl.text.trim().isEmpty || target <= 0) return;
                await ref.read(financeRepositoryProvider).createSavingsGoal(
                      name: nameCtrl.text,
                      targetAmountMinor: (target * 100).round(),
                      targetDate: hasDefinite ? breakDate : null,
                      piggySize: size,
                      hasDefiniteEnd: hasDefinite,
                      purpose: purposeCtrl.text,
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

class LoansManagerSheet extends ConsumerStatefulWidget {
  const LoansManagerSheet({super.key});

  @override
  ConsumerState<LoansManagerSheet> createState() => _LoansManagerSheetState();
}

class _LoansManagerSheetState extends ConsumerState<LoansManagerSheet> {
  String _term = 'one_time';
  String _dir = 'all';

  void _openAddLending(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => TransactionFormSheet(
        initialType: _dir == 'borrowed' ? 'income' : 'expense',
        initialLoanDirection: _dir == 'borrowed' ? 'borrowed' : 'lent',
        initialLoanTerm: _term,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(financeRepositoryProvider);
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      floatingActionButton: FloatingActionButton(
        onPressed: () => _openAddLending(context),
        child: const Icon(LucideIcons.plus),
      ),
      body: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Lending & Borrowing',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                ),
                FilledButton.icon(
                  onPressed: () => _openAddLending(context),
                  icon: const Icon(LucideIcons.plus, size: 16),
                  label: const Text('Add'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'one_time', label: Text('One Time')),
                ButtonSegment(value: 'long_term', label: Text('Long Term')),
              ],
              selected: {_term},
              onSelectionChanged: (s) => setState(() => _term = s.first),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              children: [
                for (final d in [('all', 'All'), ('lent', 'Lent'), ('borrowed', 'Borrowed')])
                  ChoiceChip(
                    label: Text(d.$2),
                    selected: _dir == d.$1,
                    onSelected: (_) => setState(() => _dir = d.$1),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Expanded(
              child: StreamBuilder<List<Contact>>(
                stream: ref.watch(appDatabaseProvider).select(ref.watch(appDatabaseProvider).contacts).watch(),
                builder: (_, cSnap) {
                  final contactMap = {
                    for (final c in (cSnap.data ?? const <Contact>[])) c.id: c,
                  };
                  return StreamBuilder<List<Transaction>>(
                    stream: repo.watchTransactions(),
                    builder: (_, snap) {
                      final loans = (snap.data ?? const <Transaction>[]).where((t) {
                        if (t.loanDirection == 'none') return false;
                        if (t.loanTerm != _term) return false;
                        if (_dir == 'lent' && !t.loanDirection.contains('lent')) return false;
                        if (_dir == 'borrowed' && !t.loanDirection.contains('borrowed')) return false;
                        return true;
                      }).toList();
                      if (loans.isEmpty) {
                        return Center(
                          child: Text(
                            'No lending or borrowing records yet. Tap + to add one.',
                            style: TextStyle(color: cs.onSurfaceVariant),
                          ),
                        );
                      }
                      return ListView.builder(
                        padding: const EdgeInsets.only(bottom: 88),
                        itemCount: loans.length,
                        itemBuilder: (_, idx) {
                          final t = loans[idx];
                          final isLent = t.loanDirection.contains('lent');
                          final person = t.contactId != null ? contactMap[t.contactId!] : null;
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            onTap: () {
                              showModalBottomSheet(
                                context: context,
                                isScrollControlled: true,
                                builder: (_) => TransactionFormSheet(existing: t),
                              );
                            },
                            title: Row(
                              children: [
                                Expanded(child: Text(t.title)),
                                DecisionLeafBadge(decision: t.decisionLeaf, size: 15),
                              ],
                            ),
                            subtitle: Wrap(
                              spacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text('${isLent ? "Lent" : "Borrowed"} • ${DateFormat('dd-MM-yyyy').format(t.occurredAt)}'),
                                if (person != null)
                                  ActionChip(
                                    visualDensity: VisualDensity.compact,
                                    padding: EdgeInsets.zero,
                                    avatar: const Icon(LucideIcons.user, size: 12),
                                    label: Text(person.fullName, style: const TextStyle(fontSize: 11)),
                                    onPressed: () {
                                      Navigator.of(context).push(
                                        MaterialPageRoute(
                                          builder: (_) => ContactProfileScreen(contactId: person.id),
                                        ),
                                      );
                                    },
                                  )
                                else
                                  Text(
                                    'Tap to link person',
                                    style: TextStyle(fontSize: 11, color: cs.primary),
                                  ),
                              ],
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '₹${(t.amountMinor / 100).toStringAsFixed(0)}',
                                  style: const TextStyle(fontWeight: FontWeight.w800),
                                ),
                                TextButton(
                                  onPressed: () => repo.addTransaction(
                                    accountId: t.accountId,
                                    categoryId: t.categoryId,
                                    amountMinor: t.amountMinor,
                                    type: isLent ? 'income' : 'expense',
                                    title: 'Settled: ${t.title}',
                                    paymentMethod: t.paymentMethod,
                                    occurredAt: DateTime.now(),
                                    contactId: t.contactId,
                                    loanDirection: 'none',
                                  ),
                                  child: const Text('Settle'),
                                ),
                              ],
                            ),
                          );
                        },
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class RecurringBillsManagerSheet extends ConsumerStatefulWidget {
  const RecurringBillsManagerSheet({super.key});

  @override
  ConsumerState<RecurringBillsManagerSheet> createState() =>
      _RecurringBillsManagerSheetState();
}

class _RecurringBillsManagerSheetState
    extends ConsumerState<RecurringBillsManagerSheet> {
  String _kind = 'all';

  void _openAddRecurring(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => TransactionFormSheet(
        initialType: 'expense',
        initialScheduleKind: _kind == 'all' ? 'subscription' : _kind,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(financeRepositoryProvider);
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      floatingActionButton: FloatingActionButton(
        onPressed: () => _openAddRecurring(context),
        child: const Icon(LucideIcons.plus),
      ),
      body: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Subscriptions, Recurring & Bills',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                ),
                FilledButton.icon(
                  onPressed: () => _openAddRecurring(context),
                  icon: const Icon(LucideIcons.plus, size: 16),
                  label: const Text('Add'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final k in [
                    ('all', 'All'),
                    ('subscription', 'Subscriptions'),
                    ('recurring', 'Recurring'),
                    ('scheduled_bill', 'Scheduled Bills'),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text(k.$2),
                        selected: _kind == k.$1,
                        onSelected: (_) => setState(() => _kind = k.$1),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: StreamBuilder<List<Transaction>>(
                stream: repo.watchTransactions(),
                builder: (_, snap) {
                  final items = (snap.data ?? const <Transaction>[]).where((t) {
                    final sk = t.scheduleKind != 'none'
                        ? t.scheduleKind
                        : (t.isSubscription ? 'subscription' : 'none');
                    final isRec = t.isSubscription || t.recurrenceRule != 'none' || sk != 'none';
                    if (!isRec) return false;
                    if (_kind != 'all' && sk != _kind) return false;
                    return true;
                  }).toList();
                  if (items.isEmpty) {
                    return Center(
                      child: Text(
                        'No subscriptions or bills yet. Tap + to add one.',
                        style: TextStyle(color: cs.onSurfaceVariant),
                      ),
                    );
                  }
                  return ListView.builder(
                    padding: const EdgeInsets.only(bottom: 88),
                    itemCount: items.length,
                    itemBuilder: (_, idx) {
                      final t = items[idx];
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(t.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text(
                          '${t.recurrenceRule} • Due ${t.nextOccurrenceAt != null ? DateFormat('dd-MM-yyyy').format(t.nextOccurrenceAt!) : DateFormat('dd-MM-yyyy').format(t.occurredAt)}',
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            TextButton(
                              onPressed: () => repo.payRecurringNow(t),
                              child: const Text('Pay'),
                            ),
                            IconButton(
                              icon: Icon(
                                t.isActiveRecurring ? LucideIcons.pause : LucideIcons.play,
                                size: 16,
                              ),
                              onPressed: () =>
                                  repo.toggleRecurringActive(t.id, !t.isActiveRecurring),
                            ),
                            IconButton(
                              icon: const Icon(LucideIcons.trash, size: 16),
                              onPressed: () => repo.deleteTransaction(t.id),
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
      ),
    );
  }
}
