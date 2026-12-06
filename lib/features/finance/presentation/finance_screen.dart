import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/module_providers.dart';
import '../../../core/services/timezone_service.dart';
import '../../../core/utils/category_icons.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/section_header.dart';
import '../../calendar/presentation/calendar_screen.dart';
import 'finance_management_sheets.dart';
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
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Finance'),
        actions: [
          IconButton(
            tooltip: 'Finance Calendar',
            icon: const Icon(Icons.calendar_month_rounded),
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
            icon: const Icon(Icons.more_vert_rounded),
            onSelected: (v) async {
              if (v == 'export') {
                await _exportCsv(context);
              } else if (v == 'import') {
                await _importCsv(context);
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'export', child: Text('Export CSV')),
              PopupMenuItem(value: 'import', child: Text('Import CSV')),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openForm(context),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Transaction'),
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

              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                children: [
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          cs.primary,
                          Color.lerp(cs.primary, const Color(0xFF0D47A1), 0.35)!,
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Net Balance',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.82),
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '₹${(summary.netMinor / 100).toStringAsFixed(0)}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 30,
                            fontWeight: FontWeight.w800,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 10),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Income',
                                      style: TextStyle(
                                        color:
                                            Colors.white.withValues(alpha: 0.8),
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '+₹${(summary.incomeMinor / 100).toStringAsFixed(0)}',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 16,
                                        fontWeight: FontWeight.w800,
                                        fontFeatures: [
                                          FontFeature.tabularFigures()
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 10),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Expense',
                                      style: TextStyle(
                                        color:
                                            Colors.white.withValues(alpha: 0.8),
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '-₹${(summary.expenseMinor / 100).toStringAsFixed(0)}',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 16,
                                        fontWeight: FontWeight.w800,
                                        fontFeatures: [
                                          FontFeature.tabularFigures()
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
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
                                                '₹${(kv.value / 100).toStringAsFixed(0)}',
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
                              Icons.account_balance_wallet_rounded,
                              size: 16),
                          label: const Text('Accounts'),
                          onPressed: () => _openSheet(
                              context, const AccountsManagerSheet()),
                        ),
                        const SizedBox(width: 8),
                        ActionChip(
                          avatar: const Icon(Icons.pie_chart_rounded, size: 16),
                          label: const Text('Budgets'),
                          onPressed: () =>
                              _openSheet(context, const BudgetsManagerSheet()),
                        ),
                        const SizedBox(width: 8),
                        ActionChip(
                          avatar: const Icon(Icons.savings_rounded, size: 16),
                          label: const Text('Goals'),
                          onPressed: () =>
                              _openSheet(context, const GoalsManagerSheet()),
                        ),
                        const SizedBox(width: 8),
                        ActionChip(
                          avatar: const Icon(Icons.category_rounded, size: 16),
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
                      prefixIcon: Icon(Icons.search_rounded),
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
                              avatar: const Icon(Icons.person_outline, size: 16),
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
