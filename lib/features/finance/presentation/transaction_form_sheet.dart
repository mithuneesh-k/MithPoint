import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/module_providers.dart';
import '../../../core/services/timezone_service.dart';
import '../../../core/utils/category_icons.dart';
import '../../people/presentation/contact_form_sheet.dart';
import 'category_picker_sheet.dart';

class TransactionFormSheet extends ConsumerStatefulWidget {
  const TransactionFormSheet({super.key, this.existing});

  final Transaction? existing;

  @override
  ConsumerState<TransactionFormSheet> createState() =>
      _TransactionFormSheetState();
}

class _TransactionFormSheetState extends ConsumerState<TransactionFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late String _type;
  late TextEditingController _titleCtrl;
  late TextEditingController _amountCtrl;
  late TextEditingController _noteCtrl;
  String? _accountId;
  String? _transferToId;
  String? _categoryId;
  String? _goalId;
  String? _contactId;
  late String _loanDirection;
  late DateTime _occurredAt;
  late String _recurrence;
  late bool _isSubscription;
  late String _paymentMethod;
  bool _saving = false;
  late bool _detailsExpanded;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _type = e?.type ?? 'expense';
    _titleCtrl = TextEditingController(text: e?.title ?? '');
    _amountCtrl = TextEditingController(
      text: e != null
          ? (e.amountMinor % 100 == 0
              ? (e.amountMinor ~/ 100).toString()
              : (e.amountMinor / 100).toStringAsFixed(2))
          : '',
    );
    _noteCtrl = TextEditingController(text: e?.note ?? '');
    _accountId = e?.accountId;
    _transferToId = e?.transferToAccountId;
    _categoryId = e?.categoryId;
    _goalId = e?.goalId;
    _contactId = e?.contactId;
    _loanDirection = e?.loanDirection ?? 'none';
    _occurredAt = e != null
        ? TimezoneService.instance.toLocal(e.occurredAt)
        : TimezoneService.instance.now();
    _recurrence = e?.recurrenceRule ?? 'none';
    _isSubscription = e?.isSubscription ?? false;
    _paymentMethod = e?.paymentMethod ?? 'UPI';
    _detailsExpanded = e != null &&
        ((e.note.isNotEmpty) ||
            e.contactId != null ||
            e.recurrenceRule != 'none' ||
            e.goalId != null);
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(financeRepositoryProvider);
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 4,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: StreamBuilder<List<FinancialAccount>>(
        stream: repo.watchAccounts(),
        builder: (context, accSnap) {
          final accounts = accSnap.data ?? const [];
          if (_accountId == null && accounts.isNotEmpty) {
            _accountId = accounts.first.id;
          }
          return StreamBuilder<List<FinanceCategory>>(
            stream: repo.watchCategories(),
            builder: (context, catSnap) {
              final allCats = catSnap.data ?? const [];
              final cats = allCats
                  .where((c) => _type == 'income' ? c.isIncome : !c.isIncome)
                  .toList();
              final selectedCategory = cats.cast<FinanceCategory?>().firstWhere(
                    (c) => c?.id == _categoryId,
                    orElse: () => null,
                  );
              final quickCats = cats
                  .where((c) => c.parentCategoryId == null)
                  .take(6)
                  .toList();

              return StreamBuilder<List<SavingsGoal>>(
                stream: repo.watchSavingsGoals(),
                builder: (context, goalSnap) {
                  final goals = goalSnap.data ?? const [];

                  return Form(
                    key: _formKey,
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  widget.existing == null
                                      ? 'Record Transaction'
                                      : 'Edit Transaction',
                                  style: tt.titleLarge?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              IconButton(
                                tooltip: 'Close',
                                icon: const Icon(Icons.close_rounded),
                                onPressed: () => Navigator.of(context).pop(),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          SegmentedButton<String>(
                            segments: const [
                              ButtonSegment(
                                value: 'expense',
                                label: Text('Expense'),
