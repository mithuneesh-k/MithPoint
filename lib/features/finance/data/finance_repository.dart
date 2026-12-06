import 'dart:math';

import 'package:csv/csv.dart';
import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../../../core/events/activity_event_model.dart';
import '../../../core/events/activity_repository.dart';
import '../../../core/services/timezone_service.dart';

class FinanceSummary {
  const FinanceSummary({
    required this.incomeMinor,
    required this.expenseMinor,
    required this.categoryTotalsMinor,
  });

  final int incomeMinor;
  final int expenseMinor;
  final Map<String, int> categoryTotalsMinor;

  int get netMinor => incomeMinor - expenseMinor;
}

class BudgetProgress {
  const BudgetProgress({
    required this.budget,
    required this.spentMinor,
  });

  final Budget budget;
  final int spentMinor;

  double get ratio =>
      budget.amountMinor <= 0 ? 0 : (spentMinor / budget.amountMinor).clamp(0.0, 2.0);
  int get remainingMinor => budget.amountMinor - spentMinor;
}

class FinanceRepository {
  FinanceRepository({
    required this.db,
    required this.activityRepo,
  });

  final AppDatabase db;
  final ActivityRepository activityRepo;
  static const _uuid = Uuid();

  Stream<List<FinancialAccount>> watchAccounts({bool includeArchived = false}) {
    final q = db.select(db.financialAccounts);
    if (!includeArchived) {
      q.where((a) => a.isArchived.equals(false));
    }
    q.orderBy([
      (t) => OrderingTerm.asc(t.isArchived),
      (t) => OrderingTerm.desc(t.isDefault),
      (t) => OrderingTerm.asc(t.name),
    ]);
    return q.watch();
  }

  Stream<List<FinanceCategory>> watchCategories({bool includeHidden = false}) {
    final q = db.select(db.financeCategories);
    if (!includeHidden) {
      q.where((c) => c.isHidden.equals(false));
    }
    q.orderBy([
      (t) => OrderingTerm.asc(t.sortOrder),
      (t) => OrderingTerm.asc(t.name),
    ]);
    return q.watch();
  }

  Stream<List<Transaction>> watchTransactions({
    String? dateKey,
    DateTime? start,
    DateTime? end,
    String? type,
    String? accountId,
    String? categoryId,
    String? contactId,
    String? search,
  }) {
    final q = db.select(db.transactions);
    if (dateKey != null) {
      q.where((t) => t.dateKey.equals(dateKey));
    }
    if (start != null) {
      q.where((t) => t.occurredAt.isBiggerOrEqualValue(start.toUtc()));
    }
    if (end != null) {
      q.where((t) => t.occurredAt.isSmallerOrEqualValue(end.toUtc()));
    }
    if (type != null && type != 'all') {
      q.where((t) => t.type.equals(type));
    }
    if (accountId != null) {
      q.where((t) => t.accountId.equals(accountId) | t.transferToAccountId.equals(accountId));
    }
    if (categoryId != null) {
      q.where((t) => t.categoryId.equals(categoryId));
    }
    if (contactId != null) {
      q.where((t) => t.contactId.equals(contactId));
    }
    q.orderBy([(t) => OrderingTerm.desc(t.occurredAt)]);

    return q.watch().map((rows) {
      if (search == null || search.trim().isEmpty) return rows;
      final needle = search.trim().toLowerCase();
      return rows
          .where((r) =>
              r.title.toLowerCase().contains(needle) ||
              r.note.toLowerCase().contains(needle))
          .toList();
    });
  }

  Stream<Map<String, int>> watchAccountBalances() {
    return db.select(db.transactions).watch().asyncMap((txs) async {
      final accounts = await db.select(db.financialAccounts).get();
      final balances = <String, int>{
        for (final a in accounts) a.id: a.initialBalanceMinor,
      };
      for (final tx in txs) {
        if (tx.type == 'income') {
          balances[tx.accountId] = (balances[tx.accountId] ?? 0) + tx.amountMinor;
        } else if (tx.type == 'expense') {
          balances[tx.accountId] = (balances[tx.accountId] ?? 0) - tx.amountMinor;
        } else if (tx.type == 'transfer') {
          balances[tx.accountId] = (balances[tx.accountId] ?? 0) - tx.amountMinor;
          if (tx.transferToAccountId != null) {
            balances[tx.transferToAccountId!] =
                (balances[tx.transferToAccountId!] ?? 0) + tx.amountMinor;
          }
        }
