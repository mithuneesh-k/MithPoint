import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/module_providers.dart';
import '../../../core/utils/category_icons.dart';
import '../data/finance_repository.dart';

class AccountsManagerSheet extends ConsumerWidget {
  const AccountsManagerSheet({super.key});

  static const _accountColors = [
    '#1565C0',
    '#2E7D32',
    '#00897B',
    '#6A1B9A',
    '#E65100',
    '#455A64',
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.watch(financeRepositoryProvider);
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      child: StreamBuilder<List<FinancialAccount>>(
        stream: repo.watchAccounts(includeArchived: true),
        builder: (context, accSnap) {
          final accounts = accSnap.data ?? const [];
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
                  const SizedBox(height: 12),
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
                                  '${acc.currencySymbol}${(bal / 100).toStringAsFixed(0)}',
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
                                  ),
                                ),
                                PopupMenuButton<String>(
                                  onSelected: (v) async {
                                    if (v == 'archive') {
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
  }) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final balCtrl = TextEditingController(
      text: existing != null
          ? (existing.initialBalanceMinor / 100).toStringAsFixed(0)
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
