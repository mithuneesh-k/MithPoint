import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/module_providers.dart';
import '../../../core/utils/category_icons.dart';
import '../data/finance_repository.dart';

class AccountsManagerSheet extends ConsumerStatefulWidget {
  const AccountsManagerSheet({super.key});

  @override
  ConsumerState<AccountsManagerSheet> createState() =>
      _AccountsManagerSheetState();
}

class _AccountsManagerSheetState extends ConsumerState<AccountsManagerSheet> {
  String _search = '';

  static const _accountColors = [
    '#1565C0',
    '#2E7D32',
    '#00897B',
    '#6A1B9A',
    '#E65100',
    '#455A64',
  ];

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(financeRepositoryProvider);
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      child: StreamBuilder<List<FinancialAccount>>(
        stream: repo.watchAccounts(includeArchived: true),
        builder: (context, accSnap) {
          final allAccounts = accSnap.data ?? const [];
          final q = _search.trim().toLowerCase();
          final accounts = q.isEmpty
              ? allAccounts
              : allAccounts
                  .where((a) =>
                      a.name.toLowerCase().contains(q) ||
                      a.accountType.toLowerCase().contains(q))
                  .toList();
          return StreamBuilder<Map<String, int>>(
            stream: repo.watchAccountBalances(),
            builder: (context, balSnap) {
              final balances = balSnap.data ?? const {};
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Financial Accounts',
                          style: Theme.of(context)
                              .textTheme
                              .titleLarge
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: () => _showAccountDialog(context, repo),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('Add'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    decoration: const InputDecoration(
                      hintText: 'Search accounts...',
                      prefixIcon: Icon(Icons.search_rounded, size: 18),
                      isDense: true,
                    ),
                    onChanged: (v) => setState(() => _search = v),
                  ),
                  const SizedBox(height: 10),
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: accounts.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (context, i) {
                        final acc = accounts[i];
                        final bal = balances[acc.id] ?? acc.initialBalanceMinor;
                        final color = _parseHex(acc.colorHex, cs.primary);
                        return Card(
                          color: acc.isArchived
                              ? cs.surfaceContainerHighest.withValues(alpha: 0.4)
                              : null,
                          child: ListTile(
                            onTap: () => _showAccountDialog(
                              context,
                              repo,
                              existing: acc,
                            ),
                            leading: CircleAvatar(
                              backgroundColor: color.withValues(alpha: 0.16),
                              child: Icon(
                                _iconForAccount(acc.iconName),
                                color: color,
                              ),
                            ),
                            title: Text(
                              acc.name,
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                decoration: acc.isArchived
                                    ? TextDecoration.lineThrough
                                    : null,
                              ),
                            ),
                            subtitle: Text(
                              '${acc.accountType.toUpperCase()} • ${acc.currencyCode}${acc.isArchived ? ' • Archived' : ''}',
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '${acc.currencySymbol}${(bal / 100).toStringAsFixed(2)}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 15),
                                ),
                                IconButton(
                                  tooltip: 'Edit Account',
                                  icon:
                                      const Icon(Icons.edit_outlined, size: 18),
                                  onPressed: () => _showAccountDialog(
                                    context,
                                    repo,
                                    existing: acc,
                                    currentBalanceMinor: bal,
                                  ),
                                ),
                                PopupMenuButton<String>(
                                  onSelected: (v) async {
                                    if (v == 'edit') {
                                      await _showAccountDialog(
                                        context,
                                        repo,
                                        existing: acc,
                                        currentBalanceMinor: bal,
                                      );
                                    } else if (v == 'adjust') {
                                      await showAdjustBalanceDialog(
                                        context,
                                        repo,
                                        initialAccount: acc,
                                      );
                                    } else if (v == 'archive') {
                                      await repo.archiveAccount(
                                          acc.id, !acc.isArchived);
                                    } else if (v == 'delete') {
                                      final deleted =
                                          await repo.deleteAccountSafely(acc.id);
                                      if (context.mounted && !deleted) {
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                          const SnackBar(
                                            content: Text(
                                              'Account has transactions, so it was archived safely to preserve history.',
                                            ),
                                          ),
                                        );
                                      }
                                    }
                                  },
                                  itemBuilder: (_) => [
                                    const PopupMenuItem(
                                      value: 'edit',
                                      child: Text('Edit Account'),
                                    ),
                                    const PopupMenuItem(
                                      value: 'adjust',
                                      child: Text('Adjust Balance'),
                                    ),
                                    PopupMenuItem(
                                      value: 'archive',
                                      child: Text(acc.isArchived
                                          ? 'Restore Account'
                                          : 'Archive Account'),
                                    ),
                                    if (accounts.length > 1)
                                      const PopupMenuItem(
                                        value: 'delete',
                                        child: Text('Delete'),
                                      ),
                                  ],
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

  Future<void> _showAccountDialog(
    BuildContext context,
    FinanceRepository repo, {
    FinancialAccount? existing,
    int? currentBalanceMinor,
  }) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final displayBalMinor =
        currentBalanceMinor ?? existing?.initialBalanceMinor ?? 0;
    final balCtrl = TextEditingController(
      text: existing != null
          ? (displayBalMinor / 100).toStringAsFixed(2)
          : '0',
    );
    final symbolCtrl =
        TextEditingController(text: existing?.currencySymbol ?? '₹');
    var type = existing?.accountType ?? 'bank';
    var colorHex = existing?.colorHex ?? '#1565C0';
    var iconName = existing?.iconName ?? 'account_balance_wallet';

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(existing == null ? 'Add Account' : 'Edit Account'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Account Name'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: type,
                  decoration: const InputDecoration(labelText: 'Type'),
                  items: const [
                    DropdownMenuItem(value: 'bank', child: Text('Bank')),
                    DropdownMenuItem(value: 'cash', child: Text('Cash')),
                    DropdownMenuItem(value: 'upi', child: Text('UPI')),
                    DropdownMenuItem(value: 'card', child: Text('Card')),
                    DropdownMenuItem(value: 'savings', child: Text('Savings')),
                  ],
                  onChanged: (v) => setState(() => type = v ?? 'bank'),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    SizedBox(
                      width: 80,
                      child: TextField(
                        controller: symbolCtrl,
                        decoration:
                            const InputDecoration(labelText: 'Symbol'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: balCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            signed: true, decimal: true),
                        decoration: InputDecoration(
                          labelText: existing == null
                              ? 'Initial Balance'
                              : 'Current Balance',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final entry in const [
                      ('account_balance_wallet', Icons.account_balance_wallet_rounded),
                      ('account_balance', Icons.account_balance_rounded),
                      ('payments', Icons.payments_rounded),
                      ('credit_card', Icons.credit_card_rounded),
                      ('savings', Icons.savings_rounded),
                    ])
                      ChoiceChip(
                        label: Icon(entry.$2, size: 18),
                        selected: iconName == entry.$1,
                        onSelected: (_) => setState(() => iconName = entry.$1),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    const Text('Colour', style: TextStyle(fontSize: 12.5)),
                    const Spacer(),
                    for (final hex in _accountColors)
                      GestureDetector(
                        onTap: () => setState(() => colorHex = hex),
                        child: Container(
                          width: 24,
                          height: 24,
                          margin: const EdgeInsets.only(left: 6),
                          decoration: BoxDecoration(
                            color: _parseHex(hex, Colors.blue),
                            shape: BoxShape.circle,
                            border: colorHex == hex
                                ? Border.all(
                                    color: Theme.of(ctx).colorScheme.onSurface,
                                    width: 2.5,
                                  )
                                : null,
                          ),
                        ),
                      ),
                  ],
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
                final minor =
                    ((double.tryParse(balCtrl.text.trim()) ?? 0) * 100).round();
                final sym = symbolCtrl.text.trim().isEmpty
                    ? '₹'
                    : symbolCtrl.text.trim();
                if (existing == null) {
                  await repo.createAccount(
                    name: nameCtrl.text,
                    accountType: type,
                    currencySymbol: sym,
                    initialBalanceMinor: minor,
                    colorHex: colorHex,
                    iconName: iconName,
                  );
                } else {
                  await repo.updateAccount(
                    id: existing.id,
                    name: nameCtrl.text,
                    accountType: type,
                    currencyCode: existing.currencyCode,
                    currencySymbol: sym,
                    initialBalanceMinor: existing.initialBalanceMinor,
                    colorHex: colorHex,
                    iconName: iconName,
                  );
                  if (minor != displayBalMinor) {
                    await repo.adjustAccountBalance(
                      accountId: existing.id,
                      targetBalanceMinor: minor,
                    );
                  }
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

  static Color _parseHex(String hex, Color fallback) {
    try {
      return Color(int.parse('0xFF${hex.replaceAll('#', '')}'));
    } catch (_) {
      return fallback;
    }
  }

  static IconData _iconForAccount(String name) {
    return switch (name) {
      'account_balance' => Icons.account_balance_rounded,
      'payments' => Icons.payments_rounded,
      'credit_card' => Icons.credit_card_rounded,
      'savings' => Icons.savings_rounded,
      _ => Icons.account_balance_wallet_rounded,
    };
  }
}

class BudgetsManagerSheet extends ConsumerStatefulWidget {
  const BudgetsManagerSheet({super.key});

  @override
  ConsumerState<BudgetsManagerSheet> createState() =>
      _BudgetsManagerSheetState();
}

class _BudgetsManagerSheetState extends ConsumerState<BudgetsManagerSheet> {
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(financeRepositoryProvider);
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      child: StreamBuilder<List<BudgetProgress>>(
        stream: repo.watchBudgetsWithProgress(),
        builder: (context, snap) {
          final allBudgets = snap.data ?? const [];
          final q = _search.trim().toLowerCase();
          final budgets = q.isEmpty
              ? allBudgets
              : allBudgets
                  .where((b) => b.budget.name.toLowerCase().contains(q))
                  .toList();
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Budgets',
                      style: Theme.of(context)
                          .textTheme
                          .titleLarge
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: () => _showAddBudget(context, repo),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('New Budget'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                decoration: const InputDecoration(
                  hintText: 'Search budgets...',
                  prefixIcon: Icon(Icons.search_rounded, size: 18),
                  isDense: true,
                ),
                onChanged: (v) => setState(() => _search = v),
              ),
              const SizedBox(height: 10),
              if (budgets.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Text(
                    'No budgets yet. Create a monthly, weekly, or custom period budget.',
                    textAlign: TextAlign.center,
                  ),
                )
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: budgets.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, i) {
                      final bp = budgets[i];
                      final over = bp.spentMinor > bp.budget.amountMinor;
                      return Card(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      bp.budget.name,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700),
                                    ),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.delete_outline,
                                        size: 18),
                                    onPressed: () =>
                                        repo.deleteBudget(bp.budget.id),
                                  ),
                                ],
                              ),
                              LinearProgressIndicator(
                                value: bp.ratio.clamp(0.0, 1.0),
                                color: over ? cs.error : cs.primary,
                                borderRadius: BorderRadius.circular(8),
                                minHeight: 8,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                '₹${(bp.spentMinor / 100).toStringAsFixed(0)} spent of ₹${(bp.budget.amountMinor / 100).toStringAsFixed(0)} (${bp.budget.periodType})',
                                style: TextStyle(
                                    color: over ? cs.error : cs.onSurfaceVariant,
                                    fontSize: 12.5),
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
      ),
    );
  }

  Future<void> _showAddBudget(
      BuildContext context, FinanceRepository repo) async {
    final nameCtrl = TextEditingController();
    final amountCtrl = TextEditingController();
    var period = 'monthly';
    String? catId;
    final now = DateTime.now();
    var start = DateTime(now.year, now.month, 1);
    var end = DateTime(now.year, now.month + 1, 0, 23, 59);

    final cats = await repo.watchCategories().first;
    final expenseCats = cats.where((c) => !c.isIncome).toList();

    if (!context.mounted) return;
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('New Budget'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Budget Name'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: amountCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Limit (₹)'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String?>(
                  value: catId,
                  decoration:
                      const InputDecoration(labelText: 'Category (Optional)'),
                  items: [
                    const DropdownMenuItem<String?>(
                        value: null, child: Text('All Categories')),
                    ...expenseCats.map((c) => DropdownMenuItem<String?>(
                        value: c.id, child: Text(c.name))),
                  ],
                  onChanged: (v) => setState(() => catId = v),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: period,
                  decoration: const InputDecoration(labelText: 'Period'),
                  items: const [
                    DropdownMenuItem(value: 'weekly', child: Text('Weekly')),
                    DropdownMenuItem(value: 'monthly', child: Text('Monthly')),
                    DropdownMenuItem(value: 'yearly', child: Text('Yearly')),
                    DropdownMenuItem(value: 'custom', child: Text('Custom')),
                  ],
                  onChanged: (v) {
                    setState(() {
                      period = v ?? 'monthly';
                      if (period == 'weekly') {
                        start = now.subtract(Duration(days: now.weekday - 1));
                        end = start.add(const Duration(days: 6, hours: 23));
                      } else if (period == 'monthly') {
                        start = DateTime(now.year, now.month, 1);
                        end = DateTime(now.year, now.month + 1, 0, 23, 59);
                      } else if (period == 'yearly') {
                        start = DateTime(now.year, 1, 1);
                        end = DateTime(now.year, 12, 31, 23, 59);
                      }
                    });
                  },
                ),
                if (period == 'custom') ...[
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () async {
                      final range = await showDateRangePicker(
                        context: ctx,
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2035),
                        initialDateRange: DateTimeRange(start: start, end: end),
                      );
                      if (range != null) {
                        setState(() {
                          start = range.start;
                          end = range.end;
                        });
                      }
                    },
                    child: Text(
                      '${DateFormat('d MMM').format(start)} – ${DateFormat('d MMM').format(end)}',
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                final limit =
                    ((double.tryParse(amountCtrl.text.trim()) ?? 0) * 100)
                        .round();
                if (nameCtrl.text.trim().isEmpty || limit <= 0) return;
                await repo.createBudget(
                  name: nameCtrl.text,
                  amountMinor: limit,
                  periodType: period,
                  startDate: start,
                  endDate: end,
                  categoryId: catId,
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

class GoalsManagerSheet extends ConsumerStatefulWidget {
  const GoalsManagerSheet({super.key});

  @override
  ConsumerState<GoalsManagerSheet> createState() => _GoalsManagerSheetState();
}

class _GoalsManagerSheetState extends ConsumerState<GoalsManagerSheet> {
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(financeRepositoryProvider);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      child: StreamBuilder<List<SavingsGoal>>(
        stream: repo.watchSavingsGoals(),
        builder: (context, snap) {
          final allGoals = snap.data ?? const [];
          final q = _search.trim().toLowerCase();
          final goals = q.isEmpty
              ? allGoals
              : allGoals
                  .where((g) => g.name.toLowerCase().contains(q))
                  .toList();
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Savings Goals',
                      style: Theme.of(context)
                          .textTheme
                          .titleLarge
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: () => _showAddGoal(context, repo),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Add Goal'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                decoration: const InputDecoration(
                  hintText: 'Search savings goals...',
                  prefixIcon: Icon(Icons.search_rounded, size: 18),
                  isDense: true,
                ),
                onChanged: (v) => setState(() => _search = v),
              ),
              const SizedBox(height: 10),
              if (goals.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Text('No savings goals yet.', textAlign: TextAlign.center),
                )
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: goals.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, i) {
                      final g = goals[i];
                      final ratio = g.targetAmountMinor <= 0
                          ? 0.0
                          : (g.currentAmountMinor / g.targetAmountMinor)
                              .clamp(0.0, 1.0);
                      return Card(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(g.name,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w700)),
                                  ),
                                  TextButton(
                                    onPressed: () =>
                                        repo.contributeToGoal(g.id, 50000),
                                    child: const Text('+₹500'),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.delete_outline,
                                        size: 18),
                                    onPressed: () =>
                                        repo.deleteSavingsGoal(g.id),
                                  ),
                                ],
                              ),
                              LinearProgressIndicator(
                                value: ratio,
                                borderRadius: BorderRadius.circular(8),
                                minHeight: 8,
                              ),
                              const SizedBox(height: 6),
                              Text(
                                '₹${(g.currentAmountMinor / 100).toStringAsFixed(0)} / ₹${(g.targetAmountMinor / 100).toStringAsFixed(0)}',
                                style: Theme.of(context).textTheme.bodySmall,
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
      ),
    );
  }

  Future<void> _showAddGoal(
      BuildContext context, FinanceRepository repo) async {
    final nameCtrl = TextEditingController();
    final targetCtrl = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New Savings Goal'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Goal Name'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: targetCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Target Amount (₹)'),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              final target =
                  ((double.tryParse(targetCtrl.text.trim()) ?? 0) * 100)
                      .round();
              if (nameCtrl.text.trim().isEmpty || target <= 0) return;
              await repo.createSavingsGoal(
                  name: nameCtrl.text, targetAmountMinor: target);
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }
}

class CategoriesManagerSheet extends ConsumerStatefulWidget {
  const CategoriesManagerSheet({super.key});

  @override
  ConsumerState<CategoriesManagerSheet> createState() =>
      _CategoriesManagerSheetState();
}

class _CategoriesManagerSheetState extends ConsumerState<CategoriesManagerSheet> {
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(financeRepositoryProvider);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      child: StreamBuilder<List<FinanceCategory>>(
        stream: repo.watchCategories(includeHidden: true),
        builder: (context, snap) {
          final allCats = snap.data ?? const [];
          final q = _search.trim().toLowerCase();
          final cats = q.isEmpty
              ? allCats
              : allCats
                  .where((c) => c.name.toLowerCase().contains(q))
                  .toList();
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Categories',
                      style: Theme.of(context)
                          .textTheme
                          .titleLarge
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  TextButton(
                    onPressed: () async {
                      await repo.restoreDefaultCategories();
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                              content: Text('Default categories restored')),
                        );
                      }
                    },
                    child: const Text('Restore'),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: () => _showAddCategory(context, repo, cats),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Add'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                decoration: const InputDecoration(
                  hintText: 'Search categories...',
                  prefixIcon: Icon(Icons.search_rounded, size: 18),
                  isDense: true,
                ),
                onChanged: (v) => setState(() => _search = v),
              ),
              const SizedBox(height: 10),
              Flexible(
                child: ReorderableListView.builder(
                  shrinkWrap: true,
                  itemCount: cats.length,
                  onReorder: (oldIdx, newIdx) async {
                    if (newIdx > oldIdx) newIdx--;
                    final copy = List<FinanceCategory>.from(cats);
                    final moved = copy.removeAt(oldIdx);
                    copy.insert(newIdx, moved);
                    await repo.reorderCategories(copy);
                  },
                  itemBuilder: (context, i) {
                    final c = cats[i];
                    final color = CategoryIcons.parseHex(c.colorHex, Colors.blue);
                    return ListTile(
                      key: ValueKey(c.id),
                      leading: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.drag_handle_rounded, size: 18),
                          const SizedBox(width: 8),
                          CircleAvatar(
                            radius: 16,
                            backgroundColor: color.withValues(alpha: 0.14),
                            child: Icon(
                              CategoryIcons.forName(c.iconName),
                              size: 16,
                              color: color,
                            ),
                          ),
                        ],
                      ),
                      title: Text(
                        c.parentCategoryId != null ? '↳ ${c.name}' : c.name,
                        style: TextStyle(
                          decoration:
                              c.isHidden ? TextDecoration.lineThrough : null,
                        ),
                      ),
                      subtitle: Text(
                          '${c.isIncome ? 'Income' : 'Expense'}${c.isHidden ? ' • Hidden' : ''}'),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Rename',
                            icon: const Icon(Icons.edit_outlined, size: 18),
                            onPressed: () =>
                                _showRenameCategory(context, repo, c),
                          ),
                          IconButton(
                            tooltip: c.isHidden ? 'Unhide' : 'Hide',
                            icon: Icon(
                              c.isHidden
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                              size: 18,
                            ),
                            onPressed: () =>
                                repo.setCategoryHidden(c.id, !c.isHidden),
                          ),
                          if (!c.isBuiltIn)
                            IconButton(
                              icon:
                                  const Icon(Icons.delete_outline, size: 18),
                              onPressed: () => repo.deleteCategory(c.id),
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _showRenameCategory(
    BuildContext context,
    FinanceRepository repo,
    FinanceCategory c,
  ) async {
    final ctrl = TextEditingController(text: c.name);
    var iconName = c.iconName;
    var colorHex = c.colorHex;
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Edit Category'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: ctrl,
                  decoration: const InputDecoration(labelText: 'Category Name'),
                ),
                const SizedBox(height: 12),
                const Text('Icon', style: TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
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
                const SizedBox(height: 12),
                const Text('Color',
                    style: TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: CategoryIcons.selectableColors.map((hex) {
                    final color = CategoryIcons.parseHex(hex, Colors.blue);
                    return GestureDetector(
                      onTap: () => setState(() => colorHex = hex),
                      child: CircleAvatar(
                        radius: 14,
                        backgroundColor: color,
                        child: colorHex == hex
                            ? const Icon(Icons.check,
                                size: 14, color: Colors.white)
                            : null,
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
                if (ctrl.text.trim().isEmpty) return;
                await repo.updateCategory(
                  id: c.id,
                  name: ctrl.text,
                  iconName: iconName,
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

  Future<void> _showAddCategory(
    BuildContext context,
    FinanceRepository repo,
    List<FinanceCategory> existing,
  ) async {
    final nameCtrl = TextEditingController();
    var isIncome = false;
    String? parentId;
    var iconName = CategoryIcons.selectableIconNames.first;
    var colorHex = CategoryIcons.selectableColors.first;
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Add Category'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Category Name'),
                ),
                const SizedBox(height: 10),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Income Category'),
                  value: isIncome,
                  onChanged: (v) => setState(() {
                    isIncome = v;
                    parentId = null;
                  }),
                ),
                DropdownButtonFormField<String?>(
                  value: parentId,
                  decoration: const InputDecoration(
                      labelText: 'Parent Category (Optional)'),
                  items: [
                    const DropdownMenuItem<String?>(
                        value: null, child: Text('None (Top-level)')),
                    ...existing
                        .where((c) =>
                            c.isIncome == isIncome && c.parentCategoryId == null)
                        .map((c) => DropdownMenuItem<String?>(
                            value: c.id, child: Text(c.name))),
                  ],
                  onChanged: (v) => setState(() => parentId = v),
                ),
                const SizedBox(height: 12),
                const Text('Icon', style: TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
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
                const SizedBox(height: 12),
                const Text('Color',
                    style: TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: CategoryIcons.selectableColors.map((hex) {
                    final color = CategoryIcons.parseHex(hex, Colors.blue);
                    return GestureDetector(
                      onTap: () => setState(() => colorHex = hex),
                      child: CircleAvatar(
                        radius: 14,
                        backgroundColor: color,
                        child: colorHex == hex
                            ? const Icon(Icons.check,
                                size: 14, color: Colors.white)
                            : null,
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
                  isIncome: isIncome,
                  iconName: iconName,
                  colorHex: colorHex,
                );
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Add'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Opens a quick dialog to reconcile an account's balance to the exact real amount.
Future<void> showAdjustBalanceDialog(
  BuildContext context,
  FinanceRepository repo, {
  FinancialAccount? initialAccount,
}) async {
  final accounts = await repo.watchAccounts().first;
  if (accounts.isEmpty || !context.mounted) return;
  final balances = await repo.watchAccountBalances().first;
  if (!context.mounted) return;

  var selectedId = initialAccount?.id ?? accounts.first.id;
  if (!accounts.any((a) => a.id == selectedId)) {
    selectedId = accounts.first.id;
  }

  FinancialAccount currentAcc() =>
      accounts.firstWhere((a) => a.id == selectedId);
  int currentBalMinor() =>
      balances[selectedId] ?? currentAcc().initialBalanceMinor;

  final amountCtrl = TextEditingController(
    text: (currentBalMinor() / 100).toStringAsFixed(2),
  );
  final noteCtrl = TextEditingController();

  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialogState) {
        final acc = currentAcc();
        final curMinor = currentBalMinor();
        final parsed = double.tryParse(amountCtrl.text.trim());
        final targetMinor = parsed != null ? (parsed * 100).round() : curMinor;
        final diffMinor = targetMinor - curMinor;

        return AlertDialog(
          title: const Text('Adjust Account Balance'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (accounts.length > 1) ...[
                  DropdownButtonFormField<String>(
                    value: selectedId,
                    decoration: const InputDecoration(
                      labelText: 'Account',
                      isDense: true,
                    ),
                    items: accounts
                        .map((a) => DropdownMenuItem(
                              value: a.id,
                              child: Text(a.name),
                            ))
                        .toList(),
                    onChanged: (v) {
                      if (v == null) return;
                      setDialogState(() {
                        selectedId = v;
                        amountCtrl.text =
                            (currentBalMinor() / 100).toStringAsFixed(2);
                      });
                    },
                  ),
                  const SizedBox(height: 12),
                ],
                Text(
                  'Recorded balance: ${acc.currencySymbol}${(curMinor / 100).toStringAsFixed(2)}',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: amountCtrl,
                  autofocus: true,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: 'Actual Balance (${acc.currencySymbol})',
                    hintText: '0.00',
                    prefixIcon: const Icon(Icons.tune_rounded),
                  ),
                  onChanged: (_) => setDialogState(() {}),
                ),
                const SizedBox(height: 8),
                Text(
                  diffMinor == 0
                      ? 'No difference to adjust'
                      : diffMinor > 0
                          ? 'Will add +${acc.currencySymbol}${(diffMinor / 100).toStringAsFixed(2)} (Income adjustment)'
                          : 'Will deduct -${acc.currencySymbol}${(diffMinor.abs() / 100).toStringAsFixed(2)} (Expense adjustment)',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: diffMinor == 0
                        ? Theme.of(ctx).colorScheme.onSurfaceVariant
                        : diffMinor > 0
                            ? const Color(0xFF16A34A)
                            : Theme.of(ctx).colorScheme.error,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: noteCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Note (Optional)',
                    hintText: 'e.g. Cash count / missed small expenses',
                  ),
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
              onPressed: diffMinor == 0 || parsed == null
                  ? null
                  : () async {
                      await repo.adjustAccountBalance(
                        accountId: selectedId,
                        targetBalanceMinor: targetMinor,
                        note: noteCtrl.text,
                      );
                      if (ctx.mounted) Navigator.pop(ctx);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              '${acc.name} adjusted to ${acc.currencySymbol}${(targetMinor / 100).toStringAsFixed(2)}',
                            ),
                          ),
                        );
                      }
                    },
              child: const Text('Adjust Balance'),
            ),
          ],
        );
      },
    ),
  );
}
