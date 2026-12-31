import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/providers/module_providers.dart';
import '../../../core/services/timezone_service.dart';
import '../../../core/utils/category_icons.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/section_header.dart';
import '../../calendar/presentation/calendar_screen.dart';
import '../../ai/presentation/ai_assistant_sheet.dart';
import 'cashew_finance_sheets.dart';
import 'finance_management_sheets.dart';
import 'piggy_bank_widget.dart';
import 'transaction_form_sheet.dart';

class FinanceScreen extends ConsumerStatefulWidget {
  const FinanceScreen({super.key});

  @override
  ConsumerState<FinanceScreen> createState() => _FinanceScreenState();
}

class _FinanceScreenState extends ConsumerState<FinanceScreen> {
  String _typeFilter = 'all';
  String? _contactFilterId;
  String _search = '';

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      ref.read(financeRepositoryProvider).processDueRecurringTransactions();
    });
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(financeRepositoryProvider);
    final floatingNav = ref.watch(navBarFloatingProvider);
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Finance'),
        actions: [
          IconButton(
            tooltip: 'AI Spending Insights',
            icon: const Icon(LucideIcons.sparkles),
            onPressed: () async {
              final txs = await repo.watchTransactions().first;
              final sum = repo.summarize(txs);
              if (!context.mounted) return;
              final ctx =
                  'Total Income: ₹${(sum.incomeMinor / 100).toStringAsFixed(0)}\n'
                  'Total Expense: ₹${(sum.expenseMinor / 100).toStringAsFixed(0)}\n'
                  'Net: ₹${(sum.netMinor / 100).toStringAsFixed(0)}\n'
                  'Recent items: ${txs.take(15).map((t) => '${t.title} (${t.type} ₹${(t.amountMinor / 100).toStringAsFixed(0)})').join(', ')}';
              showModalBottomSheet(
                context: context,
                isScrollControlled: true,
                builder: (_) => AiAssistantSheet(
                  title: 'AI Finance Insights',
                  contextData: ctx,
                  defaultPrompt:
                      'Analyze my spending pattern and give 3 practical savings tips.',
                ),
              );
            },
          ),
          IconButton(
            tooltip: 'Finance Calendar',
            icon: const Icon(LucideIcons.calendar_days),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => const CalendarScreen(
                  initialView: CalendarViewMode.month,
                  initialFilter: CalendarFilter.finance,
                ),
              ),
            ),
          ),
          PopupMenuButton<String>(
            icon: const Icon(LucideIcons.ellipsis_vertical),
            onSelected: (v) async {
              if (v == 'adjust') {
                await showAdjustBalanceDialog(context, repo);
              } else if (v == 'export') {
                await _exportCsv(context);
              } else if (v == 'import') {
                await _importCsv(context);
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'adjust', child: Text('Adjust Balance')),
              PopupMenuItem(value: 'export', child: Text('Export CSV')),
              PopupMenuItem(value: 'import', child: Text('Import CSV')),
            ],
          ),
        ],
      ),
      floatingActionButton: Padding(
        padding: EdgeInsets.only(bottom: floatingNav ? 88 : 0),
        child: FloatingActionButton.extended(
          onPressed: () => _openForm(context),
          icon: const Icon(LucideIcons.plus),
          label: const Text('Transaction'),
        ),
      ),
      body: StreamBuilder<List<FinanceCategory>>(
        stream: repo.watchCategories(),
        builder: (context, catSnap) {
          final cats = {
            for (final c in (catSnap.data ?? const <FinanceCategory>[]))
              c.id: c
          };
          return StreamBuilder<List<Transaction>>(
            stream: repo.watchTransactions(
              type: _typeFilter,
              contactId: _contactFilterId,
              search: _search,
            ),
            builder: (context, txSnap) {
              final txs = txSnap.data ?? const [];
              final summary = repo.summarize(txs);
              final todayKey = TimezoneService.instance.todayKey();
              final todayTxs =
                  txs.where((t) => t.dateKey == todayKey).toList();
              final todaySummary = repo.summarize(todayTxs);

              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 112),
                children: [
                  // Cashew-style 2-Half Hero Box: 1st Half = All Account Balances, 2nd Half = Today
                  StreamBuilder<List<FinancialAccount>>(
                    stream: repo.watchAccounts(),
                    builder: (context, accSnap) {
                      final accounts = accSnap.data ?? const [];
                      return StreamBuilder<Map<String, int>>(
                        stream: repo.watchAccountBalances(),
                        builder: (context, balSnap) {
                          final balances = balSnap.data ?? const {};
                          final totalBalMinor = accounts.fold<int>(
                            0,
                            (s, a) =>
                                s + (balances[a.id] ?? a.initialBalanceMinor),
                          );
                          return Container(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  cs.primary,
                                  Color.lerp(cs.primary,
                                      const Color(0xFF0D47A1), 0.35)!,
                                ],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              borderRadius: BorderRadius.circular(24),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                // 1st Half: Remaining Balances in All Accounts
                                Padding(
                                  padding:
                                      const EdgeInsets.fromLTRB(18, 18, 18, 14),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Text(
                                            'All Accounts Balance',
                                            style: TextStyle(
                                              color: Colors.white
                                                  .withValues(alpha: 0.85),
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          const Spacer(),
                                          InkWell(
                                            onTap: () =>
                                                showAdjustBalanceDialog(
                                                    context, repo),
                                            child: Text(
                                              'Adjust',
                                              style: TextStyle(
                                                color: Colors.white
                                                    .withValues(alpha: 0.9),
                                                fontSize: 12,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          InkWell(
                                            onTap: () => _openSheet(context,
                                                const AccountsManagerSheet()),
                                            child: Text(
                                              'Manage',
                                              style: TextStyle(
                                                color: Colors.white
                                                    .withValues(alpha: 0.9),
                                                fontSize: 12,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        '₹${(totalBalMinor / 100).toStringAsFixed(2)}',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 28,
                                          fontWeight: FontWeight.w800,
                                          fontFeatures: [
                                            FontFeature.tabularFigures()
                                          ],
                                        ),
                                      ),
                                      if (accounts.isNotEmpty) ...[
                                        const SizedBox(height: 10),
                                        SizedBox(
                                          height: 36,
                                          child: ListView.separated(
                                            scrollDirection: Axis.horizontal,
                                            itemCount: accounts.length,
                                            separatorBuilder: (_, __) =>
                                                const SizedBox(width: 8),
                                            itemBuilder: (_, i) {
                                              final acc = accounts[i];
                                              final b = balances[acc.id] ??
                                                  acc.initialBalanceMinor;
                                              return InkWell(
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                                onTap: () =>
                                                    showAdjustBalanceDialog(
                                                  context,
                                                  repo,
                                                  initialAccount: acc,
                                                ),
                                                child: Container(
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                      horizontal: 10,
                                                      vertical: 6),
                                                  decoration: BoxDecoration(
                                                    color: Colors.white
                                                        .withValues(
                                                            alpha: 0.16),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            10),
                                                  ),
                                                  child: Row(
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    children: [
                                                      Text(
                                                        acc.name,
                                                        style: TextStyle(
                                                          color: Colors.white
                                                              .withValues(
                                                                  alpha: 0.88),
                                                          fontSize: 12,
                                                          fontWeight:
                                                              FontWeight.w600,
                                                        ),
                                                      ),
                                                      const SizedBox(width: 6),
                                                      Text(
                                                        '${acc.currencySymbol}${(b / 100).toStringAsFixed(2)}',
                                                        style: const TextStyle(
                                                          color: Colors.white,
                                                          fontSize: 12.5,
                                                          fontWeight:
                                                              FontWeight.w800,
                                                          fontFeatures: [
                                                            FontFeature
                                                                .tabularFigures()
                                                          ],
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
                                    ],
                                  ),
                                ),
                                Divider(
                                  height: 1,
                                  color: Colors.white.withValues(alpha: 0.22),
                                ),
                                // 2nd Half: Today (Total Spending, Income, Expense)
                                Padding(
                                  padding:
                                      const EdgeInsets.fromLTRB(18, 12, 18, 16),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Today',
                                        style: TextStyle(
                                          color: Colors.white
                                              .withValues(alpha: 0.85),
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      Row(
                                        children: [
                                          Expanded(
                                            child: _HeroTodayStat(
                                              label: 'Total Spend',
                                              value:
                                                  '₹${(todaySummary.expenseMinor / 100).toStringAsFixed(2)}',
                                            ),
                                          ),
                                          Expanded(
                                            child: _HeroTodayStat(
                                              label: 'Income',
                                              value:
                                                  '+₹${(todaySummary.incomeMinor / 100).toStringAsFixed(2)}',
                                            ),
                                          ),
                                          Expanded(
                                            child: _HeroTodayStat(
                                              label: 'Expense',
                                              value:
                                                  '-₹${(todaySummary.expenseMinor / 100).toStringAsFixed(2)}',
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      );
                    },
                  ),
                  if (summary.categoryTotalsMinor.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Spending Breakdown',
                              style: TextStyle(
                                  fontWeight: FontWeight.w700, fontSize: 15),
                            ),
                            const SizedBox(height: 12),
                            SizedBox(
                              height: 160,
                              child: Row(
                                children: [
                                  Expanded(
                                    child: PieChart(
                                      PieChartData(
                                        sectionsSpace: 2,
                                        centerSpaceRadius: 32,
                                        sections: summary
                                            .categoryTotalsMinor.entries
                                            .take(6)
                                            .toList()
                                            .asMap()
                                            .entries
                                            .map((entry) {
                                          final idx = entry.key;
                                          final kv = entry.value;
                                          final color = _chartColors[
                                              idx % _chartColors.length];
                                          return PieChartSectionData(
                                            value: kv.value / 100,
                                            color: color,
                                            radius: 36,
                                            showTitle: false,
                                          );
                                        }).toList(),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: summary
                                          .categoryTotalsMinor.entries
                                          .take(5)
                                          .toList()
                                          .asMap()
                                          .entries
                                          .map((entry) {
                                        final idx = entry.key;
                                        final kv = entry.value;
                                        final catName =
                                            cats[kv.key]?.name ?? 'Other';
                                        final color = _chartColors[
                                            idx % _chartColors.length];
                                        return Padding(
                                          padding: const EdgeInsets.symmetric(
                                              vertical: 2),
                                          child: Row(
                                            children: [
                                              Container(
                                                width: 10,
                                                height: 10,
                                                decoration: BoxDecoration(
                                                  color: color,
                                                  shape: BoxShape.circle,
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                              Expanded(
                                                child: Text(
                                                  catName,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                      fontSize: 12),
                                                ),
                                              ),
                                              Text(
                                                '₹${(kv.value / 100).toStringAsFixed(2)}',
                                                style: const TextStyle(
                                                    fontWeight: FontWeight.w600,
                                                    fontSize: 12),
                                              ),
                                            ],
                                          ),
                                        );
                                      }).toList(),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        ActionChip(
                          avatar: const Icon(
                              LucideIcons.indian_rupee,
                              size: 16),
                          label: const Text('Accounts'),
                          onPressed: () => _openSheet(
                              context, const AccountsManagerSheet()),
                        ),
                        const SizedBox(width: 8),
                        ActionChip(
                          avatar: const Icon(LucideIcons.chart_pie, size: 16),
                          label: const Text('Budgets'),
                          onPressed: () =>
                              _openSheet(context, const CashewBudgetsSheet()),
                        ),
                        const SizedBox(width: 8),
                        ActionChip(
                          avatar: const Icon(LucideIcons.piggy_bank, size: 16),
                          label: const Text('Piggy Banks'),
                          onPressed: () =>
                              _openSheet(context, const PiggyBanksSheet()),
                        ),
                        const SizedBox(width: 8),
                        ActionChip(
                          avatar: const Icon(LucideIcons.hand_coins, size: 16),
                          label: const Text('Lending & Borrowing'),
                          onPressed: () =>
                              _openSheet(context, const LoansManagerSheet()),
                        ),
                        const SizedBox(width: 8),
                        ActionChip(
                          avatar: const Icon(LucideIcons.repeat, size: 16),
                          label: const Text('Subscriptions & Bills'),
                          onPressed: () => _openSheet(
                              context, const RecurringBillsManagerSheet()),
                        ),
                        const SizedBox(width: 8),
                        ActionChip(
                          avatar: const Icon(LucideIcons.shapes, size: 16),
                          label: const Text('Categories'),
                          onPressed: () => _openSheet(
                              context, const CategoriesManagerSheet()),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    decoration: const InputDecoration(
                      hintText: 'Search transactions...',
                      prefixIcon: Icon(LucideIcons.search),
                    ),
                    onChanged: (v) => setState(() => _search = v),
                  ),
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final f in [
                          ('all', 'All'),
                          ('expense', 'Expenses'),
                          ('income', 'Income'),
                          ('transfer', 'Transfers'),
                        ])
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: FilterChip(
                              label: Text(f.$2),
                              selected: _typeFilter == f.$1,
                              onSelected: (_) =>
                                  setState(() => _typeFilter = f.$1),
                            ),
                          ),
                        StreamBuilder<List<Contact>>(
                          stream:
                              ref.read(peopleRepositoryProvider).watchContacts(),
                          builder: (context, cSnap) {
                            final contacts = cSnap.data ?? const [];
                            if (contacts.isEmpty) {
                              return const SizedBox.shrink();
                            }
                            final active = contacts
                                .where((c) => c.id == _contactFilterId)
                                .firstOrNull;
                            return ActionChip(
                              avatar: const Icon(LucideIcons.user, size: 16),
                              label: Text(active?.fullName ?? 'Person'),
                              onPressed: () async {
                                final chosen =
                                    await showModalBottomSheet<String?>(
                                  context: context,
                                  builder: (ctx) => ListView(
                                    shrinkWrap: true,
                                    padding: const EdgeInsets.all(16),
                                    children: [
                                      ListTile(
                                        title: const Text('All People'),
                                        onTap: () => Navigator.pop(ctx, ''),
                                      ),
                                      for (final c in contacts)
                                        ListTile(
                                          title: Text(c.fullName),
                                          onTap: () =>
                                              Navigator.pop(ctx, c.id),
                                        ),
                                    ],
                                  ),
                                );
                                if (chosen != null) {
                                  setState(() => _contactFilterId =
                                      chosen.isEmpty ? null : chosen);
                                }
                              },
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  SectionHeader(
                    title: 'Transactions',
                    subtitle: '${txs.length} recorded',
                  ),
                  if (txs.isEmpty)
                    EmptyState(
                      icon: LucideIcons.receipt_text,
                      title: 'No transactions yet',
                      subtitle:
                          'Tap + Transaction to log an expense, income, or transfer.',
                    )
                  else
                    Card(
                      child: ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: txs.length,
                        separatorBuilder: (_, __) => Divider(
                          height: 1,
                          color: cs.outlineVariant.withValues(alpha: 0.35),
                        ),
                        itemBuilder: (context, i) {
                          final tx = txs[i];
                          final cat = tx.categoryId != null
                              ? cats[tx.categoryId]
                              : null;
                          final isExp = tx.type == 'expense';
                          final isInc = tx.type == 'income';
                          final color = isExp
                              ? cs.error
                              : isInc
                                  ? const Color(0xFF2E7D32)
                                  : cs.tertiary;
                          final sign = isExp
                              ? '-'
                              : isInc
                                  ? '+'
                                  : '⇄ ';
                          final catColor = cat != null
                              ? CategoryIcons.parseHex(cat.colorHex, color)
                              : color;
                          return ListTile(
                            onTap: () => _openForm(context, existing: tx),
                            leading: CircleAvatar(
                              backgroundColor: catColor.withValues(alpha: 0.14),
                              child: Icon(
                                cat != null
                                    ? CategoryIcons.forName(cat.iconName)
                                    : (isExp
                                        ? LucideIcons.arrow_up
                                        : isInc
                                            ? LucideIcons.arrow_down
                                            : LucideIcons.arrow_left_right),
                                color: catColor,
                                size: 20,
                              ),
                            ),
                            title: Row(
                              children: [
                                Expanded(
                                  child: Text(tx.title,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w600)),
                                ),
                                DecisionLeafBadge(
                                    decision: tx.decisionLeaf, size: 15),
                              ],
                            ),
                            subtitle: Text(
                              '${cat?.name ?? tx.type} • ${DateFormat('dd-MM-yyyy, h:mm a').format(TimezoneService.instance.toLocal(tx.occurredAt))}${tx.locationName.isNotEmpty ? ' • ${tx.locationName}' : ''}',
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '$sign₹${(tx.amountMinor / 100).toStringAsFixed(2)}',
                                  style: TextStyle(
                                    color: color,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(LucideIcons.trash,
                                      size: 18),
                                  onPressed: () =>
                                      repo.deleteTransaction(tx.id),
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
          );
        },
      ),
    );
  }

  void _openForm(BuildContext context, {Transaction? existing}) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => TransactionFormSheet(existing: existing),
    );
  }

  void _openSheet(BuildContext context, Widget sheet) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => SizedBox(
        height: MediaQuery.of(context).size.height * 0.7,
        child: sheet,
      ),
    );
  }

  Future<void> _exportCsv(BuildContext context) async {
    final csv =
        await ref.read(financeRepositoryProvider).exportTransactionsCsv();
    final dir = await getTemporaryDirectory();
    final file = File(p.join(dir.path, 'mithpoint_transactions.csv'));
    await file.writeAsString(csv);
    await Share.shareXFiles([XFile(file.path)], text: 'MithPoint Transactions');
  }

  Future<void> _importCsv(BuildContext context) async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['csv'],
    );
    if (picked == null || picked.files.single.path == null) return;
    final content = await File(picked.files.single.path!).readAsString();
    final count = await ref
        .read(financeRepositoryProvider)
        .importTransactionsCsv(content);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Imported $count transactions from CSV')),
      );
    }
  }

  static const _chartColors = [
    Color(0xFF2E6B5E),
    Color(0xFFE65100),
    Color(0xFF1565C0),
    Color(0xFF6A1B9A),
    Color(0xFFC62828),
    Color(0xFF00897B),
  ];
}

class _HeroTodayStat extends StatelessWidget {
  const _HeroTodayStat({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.78),
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 15.5,
            fontWeight: FontWeight.w800,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}
