import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/providers/module_providers.dart';
import '../../../core/services/timezone_service.dart';

class ReportsScreen extends ConsumerWidget {
  const ReportsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final financeRepo = ref.watch(financeRepositoryProvider);
    final habitsRepo = ref.watch(habitsRepositoryProvider);
    final focusRepo = ref.watch(focusRepositoryProvider);
    final journalRepo = ref.watch(journalRepositoryProvider);
    final todayKey = ref.watch(selectedDateKeyProvider);
    final now = TimezoneService.instance.now();
    final monthStart = DateTime(now.year, now.month, 1);

    return Scaffold(
      appBar: AppBar(title: const Text('Cross-Module Reports')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          StreamBuilder<List<Transaction>>(
            stream: financeRepo.watchTransactions(start: monthStart),
            builder: (context, snap) {
              final s = financeRepo.summarize(snap.data ?? const []);
              return _ReportCard(
                icon: Icons.account_balance_wallet_rounded,
                title: 'This Month\'s Finance',
                metrics: [
                  ('Income', '₹${(s.incomeMinor / 100).toStringAsFixed(0)}'),
                  ('Expense', '₹${(s.expenseMinor / 100).toStringAsFixed(0)}'),
                  ('Net', '₹${(s.netMinor / 100).toStringAsFixed(0)}'),
                ],
              );
            },
          ),
          const SizedBox(height: 12),
          StreamBuilder(
