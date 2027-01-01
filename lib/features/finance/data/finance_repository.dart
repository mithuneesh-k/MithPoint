import 'dart:math';

import 'package:csv/csv.dart';
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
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
    this.prefs,
    this.onImmediateSync,
  });

  final AppDatabase db;
  final ActivityRepository activityRepo;
  final SharedPreferences? prefs;
  final VoidCallback? onImmediateSync;
  static const _uuid = Uuid();
  static const _accountOrderKey = 'mithpoint_finance_account_order';

  List<FinancialAccount> sortAccounts(List<FinancialAccount> list) {
    final order = prefs?.getStringList(_accountOrderKey) ?? const [];
    if (order.isEmpty) return list;
    final rank = {for (var i = 0; i < order.length; i++) order[i]: i};
    final copy = List<FinancialAccount>.from(list);
    copy.sort((a, b) {
      if (a.isArchived != b.isArchived) return a.isArchived ? 1 : -1;
      final ra = rank[a.id];
      final rb = rank[b.id];
      if (ra != null && rb != null) return ra.compareTo(rb);
      if (ra != null) return -1;
      if (rb != null) return 1;
      if (a.isDefault != b.isDefault) return a.isDefault ? -1 : 1;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return copy;
  }

  Future<void> saveAccountOrder(List<String> orderedIds) async {
    await prefs?.setStringList(_accountOrderKey, orderedIds);
    if (orderedIds.isNotEmpty) {
      await (db.update(db.financialAccounts)
            ..where((a) => a.id.equals(orderedIds.first)))
          .write(FinancialAccountsCompanion(
        updatedAt: Value(DateTime.now().toUtc()),
      ));
    }
  }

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
    return q.watch().map(sortAccounts);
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
      }
      return balances;
    });
  }

  Future<String> addTransaction({
    required String accountId,
    String? categoryId,
    required int amountMinor,
    required String type,
    String? transferToAccountId,
    required String title,
    String note = '',
    String paymentMethod = 'UPI',
    required DateTime occurredAt,
    String recurrenceRule = 'none',
    bool isSubscription = false,
    String? goalId,
    String? contactId,
    String loanDirection = 'none',
    String decisionLeaf = 'none',
    String scheduleKind = 'none',
    String reminderFrequency = 'none',
    bool isActiveRecurring = true,
    String loanTerm = 'one_time',
    String locationName = '',
    double? latitude,
    double? longitude,
  }) async {
    final id = _uuid.v4();
    final now = DateTime.now().toUtc();
    final dateKey = TimezoneService.instance.dateKeyFor(occurredAt);
    final effectiveRule =
        recurrenceRule != 'none' ? recurrenceRule : (reminderFrequency != 'none' ? reminderFrequency : 'none');
    final nextOccurrence =
        effectiveRule == 'none' ? null : _computeNextOccurrence(occurredAt, effectiveRule);

    await db.transaction(() async {
      await db.into(db.transactions).insert(
            TransactionsCompanion.insert(
              id: id,
              accountId: accountId,
              categoryId: Value(categoryId),
              amountMinor: amountMinor,
              type: type,
              transferToAccountId: Value(transferToAccountId),
              title: title.trim(),
              note: Value(note.trim()),
              paymentMethod: Value(paymentMethod),
              occurredAt: occurredAt.toUtc(),
              dateKey: dateKey,
              recurrenceRule: Value(effectiveRule),
              isSubscription: Value(isSubscription || scheduleKind == 'subscription'),
              nextOccurrenceAt: Value(nextOccurrence?.toUtc()),
              goalId: Value(goalId),
              contactId: Value(contactId),
              loanDirection: Value(loanDirection),
              decisionLeaf: Value(decisionLeaf),
              scheduleKind: Value(scheduleKind),
              reminderFrequency: Value(reminderFrequency),
              isActiveRecurring: Value(isActiveRecurring),
              loanTerm: Value(loanTerm),
              locationName: Value(locationName.trim()),
              latitude: Value(latitude),
              longitude: Value(longitude),
              createdAt: now,
              updatedAt: now,
            ),
          );

      if (goalId != null) {
        final goal = await (db.select(db.savingsGoals)
              ..where((g) => g.id.equals(goalId)))
            .getSingleOrNull();
        if (goal != null) {
          final updated = goal.currentAmountMinor + amountMinor;
          await (db.update(db.savingsGoals)..where((g) => g.id.equals(goalId)))
              .write(SavingsGoalsCompanion(
            currentAmountMinor: Value(updated),
            isCompleted: Value(updated >= goal.targetAmountMinor),
          ));
        }
      }

      await activityRepo.recordEvent(
        type: _eventTypeFor(type),
        occurredAt: occurredAt,
        dateKey: dateKey,
        referenceId: id,
        metadata: {
          'amountMinor': amountMinor,
          'type': type,
          'categoryId': categoryId,
        },
      );
    });

    onImmediateSync?.call();
    return id;
  }

  Future<void> updateTransaction({
    required String id,
    required String accountId,
    String? categoryId,
    required int amountMinor,
    required String type,
    String? transferToAccountId,
    required String title,
    String note = '',
    String paymentMethod = 'UPI',
    required DateTime occurredAt,
    String recurrenceRule = 'none',
    bool isSubscription = false,
    String? contactId,
    String loanDirection = 'none',
    String decisionLeaf = 'none',
    String scheduleKind = 'none',
    String reminderFrequency = 'none',
    bool isActiveRecurring = true,
    String loanTerm = 'one_time',
    String locationName = '',
    double? latitude,
    double? longitude,
  }) async {
    final now = DateTime.now().toUtc();
    final dateKey = TimezoneService.instance.dateKeyFor(occurredAt);
    final effectiveRule =
        recurrenceRule != 'none' ? recurrenceRule : (reminderFrequency != 'none' ? reminderFrequency : 'none');

    await db.transaction(() async {
      await (db.update(db.transactions)..where((t) => t.id.equals(id))).write(
        TransactionsCompanion(
          accountId: Value(accountId),
          categoryId: Value(categoryId),
          amountMinor: Value(amountMinor),
          type: Value(type),
          transferToAccountId: Value(transferToAccountId),
          title: Value(title.trim()),
          note: Value(note.trim()),
          paymentMethod: Value(paymentMethod),
          occurredAt: Value(occurredAt.toUtc()),
          dateKey: Value(dateKey),
          recurrenceRule: Value(effectiveRule),
          isSubscription: Value(isSubscription || scheduleKind == 'subscription'),
          contactId: Value(contactId),
          loanDirection: Value(loanDirection),
          decisionLeaf: Value(decisionLeaf),
          scheduleKind: Value(scheduleKind),
          reminderFrequency: Value(reminderFrequency),
          isActiveRecurring: Value(isActiveRecurring),
          loanTerm: Value(loanTerm),
          locationName: Value(locationName.trim()),
          latitude: Value(latitude),
          longitude: Value(longitude),
          updatedAt: Value(now),
        ),
      );

      for (final oldType in [
        ActivityEventType.financeExpense,
        ActivityEventType.financeIncome,
        ActivityEventType.financeTransfer,
      ]) {
        if (oldType != _eventTypeFor(type)) {
          await activityRepo.deleteByReference(oldType, id);
        }
      }

      await activityRepo.recordEvent(
        type: _eventTypeFor(type),
        occurredAt: occurredAt,
        dateKey: dateKey,
        referenceId: id,
        metadata: {
          'amountMinor': amountMinor,
          'type': type,
          'categoryId': categoryId,
        },
      );
    });
    onImmediateSync?.call();
  }

  Future<void> deleteTransaction(String id) async {
    await db.transaction(() async {
      await (db.delete(db.transactions)..where((t) => t.id.equals(id))).go();
      await activityRepo.deleteByReference(ActivityEventType.financeExpense, id);
      await activityRepo.deleteByReference(ActivityEventType.financeIncome, id);
      await activityRepo.deleteByReference(ActivityEventType.financeTransfer, id);
    });
    onImmediateSync?.call();
  }

  Future<int> processDueRecurringTransactions() async {
    final now = DateTime.now().toUtc();
    final due = await (db.select(db.transactions)
          ..where((t) =>
              t.recurrenceRule.equals('none').not() &
              t.nextOccurrenceAt.isSmallerOrEqualValue(now)))
        .get();

    var created = 0;
    for (final tx in due) {
      var next = tx.nextOccurrenceAt!;
      while (!next.isAfter(now)) {
        await addTransaction(
          accountId: tx.accountId,
          categoryId: tx.categoryId,
          amountMinor: tx.amountMinor,
          type: tx.type,
          transferToAccountId: tx.transferToAccountId,
          title: tx.title,
          note: tx.note,
          occurredAt: next,
          recurrenceRule: 'none',
          isSubscription: tx.isSubscription,
        );
        created++;
        next = _computeNextOccurrence(next, tx.recurrenceRule);
      }
      await (db.update(db.transactions)..where((t) => t.id.equals(tx.id)))
          .write(TransactionsCompanion(nextOccurrenceAt: Value(next.toUtc())));
    }
    return created;
  }

  Future<String> createAccount({
    required String name,
    required String accountType,
    String currencyCode = 'INR',
    String currencySymbol = '₹',
    int initialBalanceMinor = 0,
    String colorHex = '#1565C0',
    String iconName = 'account_balance_wallet',
  }) async {
    final id = _uuid.v4();
    final now = DateTime.now().toUtc();
    await db.into(db.financialAccounts).insert(
          FinancialAccountsCompanion.insert(
            id: id,
            name: name.trim(),
            accountType: Value(accountType),
            currencyCode: Value(currencyCode),
            currencySymbol: Value(currencySymbol),
            initialBalanceMinor: Value(initialBalanceMinor),
            colorHex: Value(colorHex),
            iconName: Value(iconName),
            createdAt: now,
            updatedAt: now,
          ),
        );
    return id;
  }

  Future<void> updateAccount({
    required String id,
    required String name,
    required String accountType,
    required String currencyCode,
    required String currencySymbol,
    required int initialBalanceMinor,
    required String colorHex,
    required String iconName,
  }) async {
    await (db.update(db.financialAccounts)..where((a) => a.id.equals(id)))
        .write(
      FinancialAccountsCompanion(
        name: Value(name.trim()),
        accountType: Value(accountType),
        currencyCode: Value(currencyCode),
        currencySymbol: Value(currencySymbol),
        initialBalanceMinor: Value(initialBalanceMinor),
        colorHex: Value(colorHex),
        iconName: Value(iconName),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
  }

  Future<void> archiveAccount(String id, bool archived) async {
    await (db.update(db.financialAccounts)..where((a) => a.id.equals(id)))
        .write(
      FinancialAccountsCompanion(
        isArchived: Value(archived),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
  }

  /// Adjusts an account's live balance to [targetBalanceMinor] by recording
  /// an auditable 'Balance Adjustment' income or expense transaction.
  Future<bool> adjustAccountBalance({
    required String accountId,
    required int targetBalanceMinor,
    String note = '',
  }) async {
    final balances = await watchAccountBalances().first;
    final acc = await (db.select(db.financialAccounts)
          ..where((a) => a.id.equals(accountId)))
        .getSingleOrNull();
    if (acc == null) return false;
    final currentMinor = balances[accountId] ?? acc.initialBalanceMinor;
    final diffMinor = targetBalanceMinor - currentMinor;
    if (diffMinor == 0) return false;

    final targetFormatted =
        '${acc.currencySymbol}${(targetBalanceMinor / 100).toStringAsFixed(2)}';
    await addTransaction(
      accountId: accountId,
      amountMinor: diffMinor.abs(),
      type: diffMinor > 0 ? 'income' : 'expense',
      title: 'Balance Adjustment',
      note: note.trim().isEmpty
          ? 'Adjusted balance to $targetFormatted'
          : note.trim(),
      paymentMethod: 'Adjustment',
      occurredAt: DateTime.now(),
    );
    return true;
  }

  Future<int> countAccountTransactions(String accountId) async {
    final rows = await (db.select(db.transactions)
          ..where((t) =>
              t.accountId.equals(accountId) |
              t.transferToAccountId.equals(accountId)))
        .get();
    return rows.length;
  }

  Future<bool> deleteAccountSafely(String id) async {
    final txCount = await countAccountTransactions(id);
    if (txCount > 0) {
      await archiveAccount(id, true);
      return false; // Archived instead of deleted to preserve transactions
    }
    await (db.delete(db.financialAccounts)..where((a) => a.id.equals(id))).go();
    return true;
  }

  Future<String> createCategory({
    required String name,
    String? parentCategoryId,
    required bool isIncome,
    String iconName = 'category',
    String colorHex = '#1565C0',
  }) async {
    final id = _uuid.v4();
    final existing = await db.select(db.financeCategories).get();
    await db.into(db.financeCategories).insert(
          FinanceCategoriesCompanion.insert(
            id: id,
            name: name.trim(),
            parentCategoryId: Value(parentCategoryId),
            isIncome: Value(isIncome),
            iconName: Value(iconName),
            colorHex: Value(colorHex),
            sortOrder: Value(existing.length + 1),
            createdAt: DateTime.now().toUtc(),
          ),
        );
    onImmediateSync?.call();
    return id;
  }

  Future<void> updateCategory({
    required String id,
    required String name,
    String? iconName,
    String? colorHex,
    String? parentCategoryId,
    bool updateParent = false,
  }) async {
    await (db.update(db.financeCategories)..where((c) => c.id.equals(id)))
        .write(
      FinanceCategoriesCompanion(
        name: Value(name.trim()),
        iconName: iconName != null ? Value(iconName) : const Value.absent(),
        colorHex: colorHex != null ? Value(colorHex) : const Value.absent(),
        parentCategoryId: updateParent
            ? Value(parentCategoryId)
            : const Value.absent(),
      ),
    );
    onImmediateSync?.call();
  }

  Future<void> setCategoryHidden(String id, bool hidden) async {
    await (db.update(db.financeCategories)..where((c) => c.id.equals(id)))
        .write(FinanceCategoriesCompanion(isHidden: Value(hidden)));
  }

  Future<void> reorderCategories(List<FinanceCategory> ordered) async {
    await db.transaction(() async {
      for (var i = 0; i < ordered.length; i++) {
        await (db.update(db.financeCategories)
              ..where((c) => c.id.equals(ordered[i].id)))
            .write(FinanceCategoriesCompanion(sortOrder: Value(i + 1)));
      }
    });
  }

  Future<void> restoreDefaultCategories() async {
    await db.seedDefaultFinanceCategories();
    await (db.update(db.financeCategories)
          ..where((c) => c.isBuiltIn.equals(true)))
        .write(const FinanceCategoriesCompanion(isHidden: Value(false)));
  }

  Future<void> deleteCategory(String id) async {
    await (db.delete(db.financeCategories)..where((c) => c.id.equals(id))).go();
  }

  Stream<List<BudgetProgress>> watchBudgetsWithProgress() {
    return db.select(db.budgets).watch().asyncMap((budgets) async {
      final txs = await (db.select(db.transactions)
            ..where((t) => t.type.equals('expense')))
          .get();
      final cats = await db.select(db.financeCategories).get();
      final result = <BudgetProgress>[];

      for (final b in budgets) {
        Set<String>? allowedCategories;
        if (b.categoryId != null) {
          allowedCategories = {b.categoryId!};
          for (final c in cats) {
            if (c.parentCategoryId == b.categoryId) {
              allowedCategories.add(c.id);
            }
          }
        }
        var spent = 0;
        for (final tx in txs) {
          if (tx.occurredAt.isBefore(b.startDate) ||
              tx.occurredAt.isAfter(b.endDate)) {
            continue;
          }
          if (allowedCategories != null &&
              !allowedCategories.contains(tx.categoryId)) {
            continue;
          }
          spent += tx.amountMinor;
        }
        result.add(BudgetProgress(budget: b, spentMinor: spent));
      }
      return result;
    });
  }

  Stream<List<Budget>> watchBudgets() {
    return (db.select(db.budgets)
          ..orderBy([(b) => OrderingTerm.desc(b.createdAt)]))
        .watch();
  }

  Future<String> createBudget({
    required String name,
    required int amountMinor,
    required String periodType,
    required DateTime startDate,
    required DateTime endDate,
    String? categoryId,
    String budgetKind = 'expense',
    int periodCount = 1,
    String trackingMode = 'all',
    String categoryIdsJson = '[]',
    String selectedDaysJson = '[]',
    String colorHex = '#2563EB',
    String notes = '',
  }) async {
    final id = _uuid.v4();
    await db.into(db.budgets).insert(
          BudgetsCompanion.insert(
            id: id,
            name: name.trim(),
            amountMinor: amountMinor,
            periodType: Value(periodType),
            startDate: startDate.toUtc(),
            endDate: endDate.toUtc(),
            categoryId: Value(categoryId),
            colorHex: Value(colorHex),
            budgetKind: Value(budgetKind),
            periodCount: Value(periodCount),
            trackingMode: Value(trackingMode),
            categoryIdsJson: Value(categoryIdsJson),
            selectedDaysJson: Value(selectedDaysJson),
            notes: Value(notes.trim()),
            createdAt: DateTime.now().toUtc(),
          ),
        );
    onImmediateSync?.call();
    return id;
  }

  Future<void> deleteBudget(String id) async {
    await (db.delete(db.budgets)..where((b) => b.id.equals(id))).go();
    onImmediateSync?.call();
  }

  Stream<List<SavingsGoal>> watchSavingsGoals() {
    return (db.select(db.savingsGoals)
          ..orderBy([(g) => OrderingTerm.asc(g.isCompleted), (g) => OrderingTerm.desc(g.createdAt)]))
        .watch();
  }

  Future<String> createSavingsGoal({
    required String name,
    required int targetAmountMinor,
    int currentAmountMinor = 0,
    DateTime? targetDate,
    String piggySize = 'medium',
    bool hasDefiniteEnd = false,
    String purpose = '',
    String colorHex = '#2563EB',
  }) async {
    final id = _uuid.v4();
    await db.into(db.savingsGoals).insert(
          SavingsGoalsCompanion.insert(
            id: id,
            name: name.trim(),
            targetAmountMinor: targetAmountMinor,
            currentAmountMinor: Value(currentAmountMinor),
            targetDate: Value(targetDate?.toUtc()),
            piggySize: Value(piggySize),
            hasDefiniteEnd: Value(hasDefiniteEnd),
            purpose: Value(purpose.trim()),
            colorHex: Value(colorHex),
            createdAt: DateTime.now().toUtc(),
          ),
        );
    onImmediateSync?.call();
    return id;
  }

  Future<void> toggleRecurringActive(String id, bool active) async {
    await (db.update(db.transactions)..where((t) => t.id.equals(id))).write(
      TransactionsCompanion(
        isActiveRecurring: Value(active),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
    onImmediateSync?.call();
  }

  Future<void> payRecurringNow(Transaction t) async {
    final now = TimezoneService.instance.now();
    await addTransaction(
      accountId: t.accountId,
      categoryId: t.categoryId,
      amountMinor: t.amountMinor,
      type: t.type,
      transferToAccountId: t.transferToAccountId,
      title: t.title,
      note: t.note,
      paymentMethod: t.paymentMethod,
      occurredAt: now,
      decisionLeaf: t.decisionLeaf,
    );
    final nextOcc = _computeNextOccurrence(
      t.nextOccurrenceAt ?? now,
      t.recurrenceRule == 'none' ? 'monthly' : t.recurrenceRule,
    );
    await (db.update(db.transactions)..where((x) => x.id.equals(t.id))).write(
      TransactionsCompanion(
        nextOccurrenceAt: Value(nextOcc.toUtc()),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
    onImmediateSync?.call();
  }

  Future<void> contributeToGoal(String goalId, int deltaMinor) async {
    final goal = await (db.select(db.savingsGoals)
          ..where((g) => g.id.equals(goalId)))
        .getSingleOrNull();
    if (goal == null) return;
    final next = max(0, goal.currentAmountMinor + deltaMinor);
    await (db.update(db.savingsGoals)..where((g) => g.id.equals(goalId))).write(
      SavingsGoalsCompanion(
        currentAmountMinor: Value(next),
        isCompleted: Value(next >= goal.targetAmountMinor),
      ),
    );
  }

  Future<void> deleteSavingsGoal(String id) async {
    await (db.delete(db.savingsGoals)..where((g) => g.id.equals(id))).go();
  }

  FinanceSummary summarize(List<Transaction> txs) {
    var income = 0;
    var expense = 0;
    final byCategory = <String, int>{};
    for (final tx in txs) {
      if (tx.type == 'income') {
        income += tx.amountMinor;
      } else if (tx.type == 'expense') {
        expense += tx.amountMinor;
        final catKey = tx.categoryId ?? 'uncategorized';
        byCategory[catKey] = (byCategory[catKey] ?? 0) + tx.amountMinor;
      }
    }
    return FinanceSummary(
      incomeMinor: income,
      expenseMinor: expense,
      categoryTotalsMinor: byCategory,
    );
  }

  Future<String> exportTransactionsCsv() async {
    final txs = await (db.select(db.transactions)
          ..orderBy([(t) => OrderingTerm.desc(t.occurredAt)]))
        .get();
    final accounts = {
      for (final a in await db.select(db.financialAccounts).get()) a.id: a.name
    };
    final categories = {
      for (final c in await db.select(db.financeCategories).get()) c.id: c.name
    };

    final rows = <List<dynamic>>[
      ['id', 'date', 'type', 'title', 'amount', 'account', 'category', 'note'],
      for (final tx in txs)
        [
          tx.id,
          tx.occurredAt.toIso8601String(),
          tx.type,
          tx.title,
          (tx.amountMinor / 100).toStringAsFixed(2),
          accounts[tx.accountId] ?? tx.accountId,
          tx.categoryId != null ? (categories[tx.categoryId] ?? '') : '',
          tx.note,
        ],
    ];
    return const ListToCsvConverter().convert(rows);
  }

  Future<int> importTransactionsCsv(String csvContent) async {
    final rows = const CsvToListConverter(eol: '\n').convert(csvContent);
    if (rows.length < 2) return 0;

    final accounts = await db.select(db.financialAccounts).get();
    final categories = await db.select(db.financeCategories).get();
    final defaultAccId =
        accounts.isNotEmpty ? accounts.first.id : 'acc_main';

    var imported = 0;
    for (var i = 1; i < rows.length; i++) {
      final row = rows[i];
      if (row.length < 5) continue;
      final dateStr = row[1].toString().trim();
      final type = row[2].toString().trim().toLowerCase();
      final title = row[3].toString().trim();
      final amountDouble = double.tryParse(row[4].toString().trim());
      if (title.isEmpty || amountDouble == null) continue;
      if (type != 'expense' && type != 'income' && type != 'transfer') continue;

      final occurredAt = DateTime.tryParse(dateStr) ?? DateTime.now();
      final accName = row.length > 5 ? row[5].toString().trim() : '';
      final catName = row.length > 6 ? row[6].toString().trim() : '';
      final note = row.length > 7 ? row[7].toString().trim() : '';

      final acc = accounts.where((a) => a.name.toLowerCase() == accName.toLowerCase()).firstOrNull;
      final cat = categories.where((c) => c.name.toLowerCase() == catName.toLowerCase()).firstOrNull;

      await addTransaction(
        accountId: acc?.id ?? defaultAccId,
        categoryId: cat?.id,
        amountMinor: (amountDouble * 100).round().abs(),
        type: type,
        title: title,
        note: note,
        occurredAt: occurredAt,
      );
      imported++;
    }
    return imported;
  }

  ActivityEventType _eventTypeFor(String type) {
    return switch (type) {
      'income' => ActivityEventType.financeIncome,
      'transfer' => ActivityEventType.financeTransfer,
      _ => ActivityEventType.financeExpense,
    };
  }

  DateTime _computeNextOccurrence(DateTime from, String rule) =>
      computeNextOccurrence(from, rule);

  /// Computes the next occurrence for standard rules (`daily`, `weekly`,
  /// `monthly`, `yearly`) and custom day/time rules (`custom:1,3,5@09:30` or
  /// `daily@08:00`).
  static DateTime computeNextOccurrence(DateTime from, String rule) {
    final atParts = rule.split('@');
    final baseRule = atParts.first;
    int hour = from.hour;
    int minute = from.minute;
    if (atParts.length > 1) {
      final hm = atParts[1].split(':');
      if (hm.length == 2) {
        hour = int.tryParse(hm[0]) ?? hour;
        minute = int.tryParse(hm[1]) ?? minute;
      }
    }

    if (baseRule.startsWith('custom:')) {
      final daysStr = baseRule.substring('custom:'.length);
      final days = daysStr
          .split(',')
          .map((e) => int.tryParse(e.trim()))
          .whereType<int>()
          .where((d) => d >= 1 && d <= 7)
          .toSet();
      if (days.isNotEmpty) {
        for (var offset = 1; offset <= 7; offset++) {
          final candidate = from.add(Duration(days: offset));
          if (days.contains(candidate.weekday)) {
            return DateTime(
              candidate.year,
              candidate.month,
              candidate.day,
              hour,
              minute,
            );
          }
        }
      }
    }

    return switch (baseRule) {
      'daily' => DateTime(
          from.year,
          from.month,
          from.day + 1,
          hour,
          minute,
        ),
      'weekly' => DateTime(
          from.year,
          from.month,
          from.day + 7,
          hour,
          minute,
        ),
      'monthly' => DateTime(
          from.year,
          from.month + 1,
          from.day,
          hour,
          minute,
        ),
      'yearly' => DateTime(
          from.year + 1,
          from.month,
          from.day,
          hour,
          minute,
        ),
      _ => from,
    };
  }
}
