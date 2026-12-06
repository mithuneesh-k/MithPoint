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
