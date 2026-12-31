import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/providers/module_providers.dart';
import '../../../core/services/location_weather_service.dart';
import '../../../core/services/timezone_service.dart';
import '../../../core/utils/category_icons.dart';
import '../../people/presentation/contact_form_sheet.dart';
import 'category_picker_sheet.dart';

class TransactionFormSheet extends ConsumerStatefulWidget {
  const TransactionFormSheet({
    super.key,
    this.existing,
    this.initialType,
    this.initialLoanDirection,
    this.initialLoanTerm,
    this.initialScheduleKind,
  });

  final Transaction? existing;
  final String? initialType;
  final String? initialLoanDirection;
  final String? initialLoanTerm;
  final String? initialScheduleKind;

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
  late TextEditingController _locationCtrl;
  double? _latitude;
  double? _longitude;
  String? _accountId;
  String? _transferToId;
  String? _categoryId;
  String? _goalId;
  String? _contactId;
  late String _loanDirection;
  late String _loanTerm;
  late String _decisionLeaf; // 'none', 'good', 'bad'
  late String _scheduleKind; // 'none', 'subscription', 'recurring', 'scheduled_bill'
  late String _reminderFrequency; // 'none', 'monthly', 'yearly'
  late DateTime _occurredAt;
  late String _recurrence;
  late Set<int> _recurrenceDays;
  late TimeOfDay _recurrenceTime;
  late bool _isSubscription;
  late String _paymentMethod;
  bool _saving = false;
  late bool _detailsExpanded;
  List<Transaction> _recentTransactions = const [];

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _type = e?.type ?? widget.initialType ?? 'expense';
    _titleCtrl = TextEditingController(text: e?.title ?? '');
    _amountCtrl = TextEditingController(
      text: e != null
          ? (e.amountMinor % 100 == 0
              ? (e.amountMinor ~/ 100).toString()
              : (e.amountMinor / 100).toStringAsFixed(2))
          : '',
    );
    _noteCtrl = TextEditingController(text: e?.note ?? '');
    _locationCtrl = TextEditingController(text: e?.locationName ?? '');
    _latitude = e?.latitude;
    _longitude = e?.longitude;
    _accountId = e?.accountId;
    _transferToId = e?.transferToAccountId;
    _categoryId = e?.categoryId;
    _goalId = e?.goalId;
    _contactId = e?.contactId;
    _loanDirection = e?.loanDirection ?? widget.initialLoanDirection ?? 'none';
    _occurredAt = e != null
        ? TimezoneService.instance.toLocal(e.occurredAt)
        : TimezoneService.instance.now();

    final rawRule = e?.recurrenceRule ?? 'none';
    final atParts = rawRule.split('@');
    final baseRule = atParts.first;
    if (baseRule.startsWith('custom:')) {
      _recurrence = 'custom';
      _recurrenceDays = baseRule
          .substring('custom:'.length)
          .split(',')
          .map((d) => int.tryParse(d.trim()))
          .whereType<int>()
          .toSet();
      if (_recurrenceDays.isEmpty) _recurrenceDays = {_occurredAt.weekday};
    } else {
      _recurrence = baseRule;
      _recurrenceDays = {_occurredAt.weekday};
    }
    if (atParts.length > 1) {
      final hm = atParts[1].split(':');
      _recurrenceTime = TimeOfDay(
        hour: int.tryParse(hm[0]) ?? _occurredAt.hour,
        minute: hm.length > 1 ? (int.tryParse(hm[1]) ?? _occurredAt.minute) : 0,
      );
    } else {
      _recurrenceTime = TimeOfDay.fromDateTime(_occurredAt);
    }

    _isSubscription = e?.isSubscription ?? (widget.initialScheduleKind == 'subscription');
    _decisionLeaf = e?.decisionLeaf ?? 'none';
    _scheduleKind = e?.scheduleKind ??
        widget.initialScheduleKind ??
        (_isSubscription ? 'subscription' : 'none');
    _reminderFrequency = e?.reminderFrequency ??
        ((_scheduleKind != 'none') ? 'monthly' : 'none');
    _loanTerm = e?.loanTerm ?? widget.initialLoanTerm ?? 'one_time';
    _paymentMethod = e?.paymentMethod ?? 'UPI';
    _detailsExpanded = (e != null &&
            ((e.note.isNotEmpty) ||
                e.contactId != null ||
                e.recurrenceRule != 'none' ||
                e.goalId != null ||
                e.locationName.isNotEmpty)) ||
        (widget.initialLoanDirection != null && widget.initialLoanDirection != 'none') ||
        (widget.initialScheduleKind != null && widget.initialScheduleKind != 'none');
    if (e == null) {
      Future.microtask(_captureLocation);
    }
    Future.microtask(() async {
      final txs =
          await ref.read(financeRepositoryProvider).watchTransactions().first;
      if (mounted) setState(() => _recentTransactions = txs);
    });
  }

  String _buildRecurrenceRule() {
    if (_recurrence == 'none') return 'none';
    final hh = _recurrenceTime.hour.toString().padLeft(2, '0');
    final mm = _recurrenceTime.minute.toString().padLeft(2, '0');
    if (_recurrence == 'custom') {
      final days = (_recurrenceDays.isEmpty
              ? [_occurredAt.weekday]
              : (_recurrenceDays.toList()..sort()))
          .join(',');
      return 'custom:$days@$hh:$mm';
    }
    return '$_recurrence@$hh:$mm';
  }

  Future<void> _pickContactSearchable(
    BuildContext context,
    List<Contact> contacts,
  ) async {
    String query = '';
    final picked = await showModalBottomSheet<String?>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final q = query.trim().toLowerCase();
          final filtered = q.isEmpty
              ? contacts
              : contacts
                  .where((c) =>
                      c.fullName.toLowerCase().contains(q) ||
                      c.organisation.toLowerCase().contains(q))
                  .toList();
          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.65,
            maxChildSize: 0.9,
            builder: (_, scrollCtrl) => Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          autofocus: true,
                          decoration: const InputDecoration(
                            hintText: 'Search contacts...',
                            prefixIcon: Icon(LucideIcons.search, size: 18),
                            isDense: true,
                          ),
                          onChanged: (v) => setModalState(() => query = v),
                        ),
                      ),
                      const SizedBox(width: 8),
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, ''),
                        child: const Text('Clear'),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: filtered.isEmpty
                      ? const Center(child: Text('No matching contacts'))
                      : ListView.builder(
                          controller: scrollCtrl,
                          itemCount: filtered.length,
                          itemBuilder: (_, i) {
                            final c = filtered[i];
                            return ListTile(
                              leading: CircleAvatar(
                                child: Text(
                                  c.fullName.isNotEmpty
                                      ? c.fullName[0].toUpperCase()
                                      : '?',
                                ),
                              ),
                              title: Text(c.fullName),
                              subtitle: c.organisation.isNotEmpty
                                  ? Text(c.organisation)
                                  : null,
                              trailing: c.id == _contactId
                                  ? Icon(LucideIcons.check,
                                      color: Theme.of(ctx).colorScheme.primary)
                                  : null,
                              onTap: () => Navigator.pop(ctx, c.id),
                            );
                          },
                        ),
                ),
              ],
            ),
          );
        },
      ),
    );
    if (picked != null && mounted) {
      setState(() => _contactId = picked.isEmpty ? null : picked);
    }
  }

  Future<void> _captureLocation() async {
    final snap = await LocationWeatherService.instance
        .fetchCurrentLocationAndWeather(includeWeather: false);
    if (snap != null && mounted && _locationCtrl.text.trim().isEmpty) {
      setState(() {
        _locationCtrl.text = snap.locationName;
        _latitude = snap.latitude;
        _longitude = snap.longitude;
      });
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    _locationCtrl.dispose();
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
                                icon: const Icon(LucideIcons.x),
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
                                icon: Icon(LucideIcons.arrow_up, size: 17),
                              ),
                              ButtonSegment(
                                value: 'income',
                                label: Text('Income'),
                                icon:
                                    Icon(LucideIcons.arrow_down, size: 17),
                              ),
                              ButtonSegment(
                                value: 'transfer',
                                label: Text('Transfer'),
                                icon: Icon(LucideIcons.arrow_left_right, size: 17),
                              ),
                            ],
                            selected: {_type},
                            onSelectionChanged: (s) {
                              setState(() {
                                _type = s.first;
                                _categoryId = null;
                              });
                            },
                          ),
                          if (widget.existing == null) ...[
                            const SizedBox(height: 10),
                            Builder(builder: (context) {
                              final prefs =
                                  ref.watch(preferencesServiceProvider);
                              final presets = prefs.transactionPresets;
                              return SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Row(
                                  children: [
                                    for (final p in presets)
                                      Padding(
                                        padding:
                                            const EdgeInsets.only(right: 6),
                                        child: InputChip(
                                          avatar: const Icon(
                                              LucideIcons.zap,
                                              size: 16),
                                          label: Text(
                                            '${p['title']} • ₹${((p['amountMinor'] as int? ?? 0) / 100).toStringAsFixed(0)}',
                                          ),
                                          onPressed: () {
                                            setState(() {
                                              _type = (p['type'] as String?) ??
                                                  'expense';
                                              _titleCtrl.text =
                                                  (p['title'] as String?) ?? '';
                                              final amt =
                                                  (p['amountMinor'] as int?) ??
                                                      0;
                                              if (amt > 0) {
                                                _amountCtrl.text =
                                                    (amt / 100).toStringAsFixed(
                                                        amt % 100 == 0 ? 0 : 2);
                                              }
                                              _categoryId =
                                                  p['categoryId'] as String?;
                                              if (p['accountId'] != null) {
                                                _accountId =
                                                    p['accountId'] as String?;
                                              }
                                              if (p['paymentMethod'] != null) {
                                                _paymentMethod =
                                                    p['paymentMethod']
                                                        as String;
                                              }
                                            });
                                          },
                                          onDeleted: () async {
                                            await prefs.deleteTransactionPreset(
                                                p['id'] as String? ?? '');
                                            if (mounted) setState(() {});
                                          },
                                        ),
                                      ),
                                    ActionChip(
                                      avatar: const Icon(
                                          LucideIcons.bookmark_plus,
                                          size: 16),
                                      label: const Text('Save Preset'),
                                      onPressed: () async {
                                        final t = _titleCtrl.text.trim();
                                        final amt = double.tryParse(
                                            _amountCtrl.text.trim());
                                        if (t.isEmpty ||
                                            amt == null ||
                                            amt <= 0) {
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(
                                            const SnackBar(
                                              content: Text(
                                                  'Enter title and amount first to save a preset'),
                                            ),
                                          );
                                          return;
                                        }
                                        await prefs.saveTransactionPreset({
                                          'id':
                                              'preset_${DateTime.now().millisecondsSinceEpoch}',
                                          'title': t,
                                          'amountMinor': (amt * 100).round(),
                                          'type': _type,
                                          'categoryId': _categoryId,
                                          'accountId': _accountId,
                                          'paymentMethod': _paymentMethod,
                                        });
                                        if (mounted) setState(() {});
                                      },
                                    ),
                                  ],
                                ),
                              );
                            }),
                          ],
                          const SizedBox(height: 12),
                          // Cashew-style Hero Amount Input
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 10),
                            decoration: BoxDecoration(
                              color: cs.primaryContainer.withValues(alpha: 0.28),
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: cs.primary.withValues(alpha: 0.25),
                              ),
                            ),
                            child: TextFormField(
                              controller: _amountCtrl,
                              autofocus: widget.existing == null,
                              textAlign: TextAlign.center,
                              style: tt.headlineMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: cs.primary,
                              ),
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                      decimal: true),
                              decoration: InputDecoration(
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                fillColor: Colors.transparent,
                                prefixText: '₹ ',
                                prefixStyle: tt.headlineMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: cs.primary.withValues(alpha: 0.7),
                                ),
                                hintText: '0',
                                hintStyle: tt.headlineMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: cs.onSurfaceVariant
                                      .withValues(alpha: 0.4),
                                ),
                              ),
                              validator: (v) {
                                final parsed =
                                    double.tryParse((v ?? '').trim());
                                if (parsed == null || parsed <= 0) {
                                  return 'Enter an amount greater than 0';
                                }
                                return null;
                              },
                            ),
                          ),
                          const SizedBox(height: 12),
                          // Visual Category Picker Pill + Quick Chips
                          if (_type != 'transfer') ...[
                            InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () => _pickCategory(context),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 14, vertical: 12),
                                decoration: BoxDecoration(
                                  color: cs.surface,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: selectedCategory != null
                                        ? CategoryIcons.parseHex(
                                            selectedCategory.colorHex,
                                            cs.primary,
                                          ).withValues(alpha: 0.6)
                                        : cs.outlineVariant,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 38,
                                      height: 38,
                                      decoration: BoxDecoration(
                                        color: (selectedCategory != null
                                                ? CategoryIcons.parseHex(
                                                    selectedCategory.colorHex,
                                                    cs.primary,
                                                  )
                                                : cs.primary)
                                            .withValues(alpha: 0.14),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Icon(
                                        selectedCategory != null
                                            ? CategoryIcons.forName(
                                                selectedCategory.iconName)
                                            : LucideIcons.layout_grid,
                                        size: 20,
                                        color: selectedCategory != null
                                            ? CategoryIcons.parseHex(
                                                selectedCategory.colorHex,
                                                cs.primary,
                                              )
                                            : cs.primary,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            selectedCategory?.name ??
                                                'Select Category',
                                            style: tt.titleSmall?.copyWith(
                                              fontWeight: FontWeight.w700,
                                              color: selectedCategory == null
                                                  ? cs.onSurfaceVariant
                                                  : cs.onSurface,
                                            ),
                                          ),
                                          Text(
                                            selectedCategory == null
                                                ? 'Tap to browse icons & subcategories'
                                                : 'Tap to change category',
                                            style: tt.bodySmall?.copyWith(
                                              color: cs.onSurfaceVariant,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Icon(
                                      LucideIcons.chevron_right,
                                      color: cs.onSurfaceVariant,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            if (quickCats.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              SizedBox(
                                height: 38,
                                child: ListView.separated(
                                  scrollDirection: Axis.horizontal,
                                  itemCount: quickCats.length,
                                  separatorBuilder: (_, __) =>
                                      const SizedBox(width: 8),
                                  itemBuilder: (_, i) {
                                    final c = quickCats[i];
                                    final color = CategoryIcons.parseHex(
                                        c.colorHex, cs.primary);
                                    final selected = _categoryId == c.id;
                                    return FilterChip(
                                      selected: selected,
                                      showCheckmark: false,
                                      avatar: Icon(
                                        CategoryIcons.forName(c.iconName),
                                        size: 16,
                                        color: selected ? Colors.white : color,
                                      ),
                                      label: Text(c.name),
                                      selectedColor: color,
                                      labelStyle: TextStyle(
                                        color: selected
                                            ? Colors.white
                                            : cs.onSurface,
                                        fontWeight: FontWeight.w600,
                                        fontSize: 12,
                                      ),
                                      onSelected: (_) {
                                        setState(() {
                                          _categoryId = c.id;
                                        });
                                      },
                                    );
                                  },
                                ),
                              ),
                            ],
                            const SizedBox(height: 12),
                          ],
                          TextFormField(
                            controller: _titleCtrl,
                            onChanged: (_) => setState(() {}),
                            decoration: InputDecoration(
                              labelText: 'Title (Optional)',
                              hintText: selectedCategory != null
                                  ? 'Defaults to "${selectedCategory.name}"'
                                  : 'e.g. Lunch, Salary, Metro',
                              prefixIcon: const Icon(LucideIcons.notebook_pen),
                            ),
                          ),
                          if (widget.existing == null &&
                              _titleCtrl.text.trim().isNotEmpty) ...[
                            Builder(builder: (context) {
                              final q = _titleCtrl.text.trim().toLowerCase();
                              final seen = <String>{};
                              final matches = <Transaction>[];
                              for (final tx in _recentTransactions) {
                                final key = tx.title.trim().toLowerCase();
                                if (key.contains(q) &&
                                    key != q &&
                                    seen.add(key)) {
                                  matches.add(tx);
                                  if (matches.length >= 4) break;
                                }
                              }
                              if (matches.isEmpty) {
                                return const SizedBox.shrink();
                              }
                              return Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: [
                                    for (final m in matches)
                                      ActionChip(
                                        avatar: const Icon(
                                            LucideIcons.clock_arrow_down,
                                            size: 15),
                                        label: Text(
                                          '${m.title} • ₹${(m.amountMinor / 100).toStringAsFixed(m.amountMinor % 100 == 0 ? 0 : 2)}',
                                          style:
                                              const TextStyle(fontSize: 12),
                                        ),
                                        onPressed: () {
                                          setState(() {
                                            _titleCtrl.text = m.title;
                                            _type = m.type;
                                            _categoryId = m.categoryId;
                                            _accountId = m.accountId;
                                            _paymentMethod = m.paymentMethod;
                                            if (_amountCtrl.text
                                                .trim()
                                                .isEmpty) {
                                              _amountCtrl.text = (m
                                                          .amountMinor /
                                                      100)
                                                  .toStringAsFixed(
                                                      m.amountMinor % 100 == 0
                                                          ? 0
                                                          : 2);
                                            }
                                          });
                                        },
                                      ),
                                  ],
                                ),
                              );
                            }),
                          ],
                          const SizedBox(height: 12),
                          // Compact Account + Date + Time row
                          if (accounts.isNotEmpty)
                            DropdownButtonFormField<String>(
                              value: accounts.any((a) => a.id == _accountId)
                                  ? _accountId
                                  : accounts.first.id,
                              decoration: InputDecoration(
                                labelText: _type == 'transfer'
                                    ? 'From Account'
                                    : 'Account',
                                prefixIcon: const Icon(
                                    LucideIcons.wallet),
                              ),
                              items: accounts
                                  .map((a) => DropdownMenuItem(
                                        value: a.id,
                                        child: Text(a.name),
                                      ))
                                  .toList(),
                              onChanged: (v) => setState(() => _accountId = v),
                            ),
                          if (_type == 'transfer' && accounts.length > 1) ...[
                            const SizedBox(height: 12),
                            DropdownButtonFormField<String>(
                              value: accounts.any((a) => a.id == _transferToId)
                                  ? _transferToId
                                  : accounts
                                      .firstWhere((a) => a.id != _accountId,
                                          orElse: () => accounts.first)
                                      .id,
                              decoration: const InputDecoration(
                                labelText: 'To Account',
                                prefixIcon: Icon(LucideIcons.arrow_left_right),
                              ),
                              items: accounts
                                  .where((a) => a.id != _accountId)
                                  .map((a) => DropdownMenuItem(
                                        value: a.id,
                                        child: Text(a.name),
                                      ))
                                  .toList(),
                              onChanged: (v) =>
                                  setState(() => _transferToId = v),
                            ),
                          ],
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: () async {
                                    final picked = await showDatePicker(
                                      context: context,
                                      initialDate: _occurredAt,
                                      firstDate: DateTime(2015),
                                      lastDate: DateTime(2035),
                                    );
                                    if (picked != null) {
                                      setState(() {
                                        _occurredAt = DateTime(
                                          picked.year,
                                          picked.month,
                                          picked.day,
                                          _occurredAt.hour,
                                          _occurredAt.minute,
                                        );
                                      });
                                    }
                                  },
                                  icon: const Icon(LucideIcons.calendar_1,
                                      size: 16),
                                  label: Text(DateFormat('dd-MM-yyyy')
                                      .format(_occurredAt)),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: () async {
                                    final t = await showTimePicker(
                                      context: context,
                                      initialTime:
                                          TimeOfDay.fromDateTime(_occurredAt),
                                    );
                                    if (t != null) {
                                      setState(() {
                                        _occurredAt = DateTime(
                                          _occurredAt.year,
                                          _occurredAt.month,
                                          _occurredAt.day,
                                          t.hour,
                                          t.minute,
                                        );
                                      });
                                    }
                                  },
                                  icon: const Icon(LucideIcons.clock,
                                      size: 16),
                                  label: Text(
                                      DateFormat('h:mm a').format(_occurredAt)),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Theme(
                            data: Theme.of(context)
                                .copyWith(dividerColor: Colors.transparent),
                            child: ExpansionTile(
                              initiallyExpanded: _detailsExpanded,
                              tilePadding: EdgeInsets.zero,
                              onExpansionChanged: (v) =>
                                  setState(() => _detailsExpanded = v),
                              title: Text(
                                'More Details',
                                style: tt.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: cs.primary,
                                ),
                              ),
                              subtitle: Text(
                                'Payment method, person, recurrence, notes',
                                style: tt.bodySmall?.copyWith(
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                              children: [
                                const SizedBox(height: 8),
                                DropdownButtonFormField<String>(
                                  value: _paymentMethod,
                                  decoration: const InputDecoration(
                                      labelText: 'Payment Method'),
                                  items: const [
                                    DropdownMenuItem(
                                        value: 'UPI', child: Text('UPI')),
                                    DropdownMenuItem(
                                        value: 'Cash', child: Text('Cash')),
                                    DropdownMenuItem(
                                        value: 'Card', child: Text('Card')),
                                    DropdownMenuItem(
                                        value: 'Bank Transfer',
                                        child: Text('Bank Transfer')),
                                    DropdownMenuItem(
                                        value: 'Other', child: Text('Other')),
                                  ],
                                  onChanged: (v) => setState(
                                      () => _paymentMethod = v ?? 'UPI'),
                                ),
                                const SizedBox(height: 12),
                                DropdownButtonFormField<String>(
                                  value: _recurrence,
                                  decoration: const InputDecoration(
                                    labelText: 'Recurrence',
                                  ),
                                  items: const [
                                    DropdownMenuItem(
                                        value: 'none',
                                        child: Text('One-time')),
                                    DropdownMenuItem(
                                        value: 'daily', child: Text('Daily')),
                                    DropdownMenuItem(
                                        value: 'weekly', child: Text('Weekly')),
                                    DropdownMenuItem(
                                        value: 'monthly',
                                        child: Text('Monthly')),
                                    DropdownMenuItem(
                                        value: 'yearly', child: Text('Yearly')),
                                    DropdownMenuItem(
                                        value: 'custom',
                                        child: Text('Custom Days & Time')),
                                  ],
                                  onChanged: (v) => setState(
                                      () => _recurrence = v ?? 'none'),
                                ),
                                if (_recurrence == 'custom') ...[
                                  const SizedBox(height: 10),
                                  Wrap(
                                    spacing: 6,
                                    children: [
                                      for (final entry in const [
                                        (1, 'Mon'),
                                        (2, 'Tue'),
                                        (3, 'Wed'),
                                        (4, 'Thu'),
                                        (5, 'Fri'),
                                        (6, 'Sat'),
                                        (7, 'Sun'),
                                      ])
                                        FilterChip(
                                          label: Text(entry.$2),
                                          selected:
                                              _recurrenceDays.contains(entry.$1),
                                          onSelected: (sel) {
                                            setState(() {
                                              if (sel) {
                                                _recurrenceDays.add(entry.$1);
                                              } else if (_recurrenceDays.length >
                                                  1) {
                                                _recurrenceDays
                                                    .remove(entry.$1);
                                              }
                                            });
                                          },
                                        ),
                                    ],
                                  ),
                                ],
                                if (_recurrence != 'none') ...[
                                  ListTile(
                                    contentPadding: EdgeInsets.zero,
                                    leading:
                                        const Icon(LucideIcons.clock),
                                    title: const Text('Recurrence Time'),
                                    trailing: Text(
                                      _recurrenceTime.format(context),
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700),
                                    ),
                                    onTap: () async {
                                      final picked = await showTimePicker(
                                        context: context,
                                        initialTime: _recurrenceTime,
                                      );
                                      if (picked != null && mounted) {
                                        setState(
                                            () => _recurrenceTime = picked);
                                      }
                                    },
                                  ),
                                  SwitchListTile(
                                    contentPadding: EdgeInsets.zero,
                                    title:
                                        const Text('Track as Subscription'),
                                    value: _isSubscription,
                                    onChanged: (v) => setState(() {
                                      _isSubscription = v;
                                      if (v && _scheduleKind == 'none') {
                                        _scheduleKind = 'subscription';
                                      }
                                    }),
                                  ),
                                ],
                                const SizedBox(height: 10),
                                Row(
                                  children: [
                                    InkWell(
                                      borderRadius: BorderRadius.circular(12),
                                      onTap: () => setState(() =>
                                          _decisionLeaf = _decisionLeaf == 'good' ? 'none' : 'good'),
                                      child: Container(
                                        padding: const EdgeInsets.all(10),
                                        decoration: BoxDecoration(
                                          color: _decisionLeaf == 'good'
                                              ? const Color(0xFF16A36A).withValues(alpha: 0.14)
                                              : Theme.of(context).colorScheme.surfaceContainerLow,
                                          borderRadius: BorderRadius.circular(12),
                                          border: Border.all(
                                            color: _decisionLeaf == 'good'
                                                ? const Color(0xFF16A36A)
                                                : Theme.of(context).colorScheme.outlineVariant,
                                          ),
                                        ),
                                        child: const Icon(
                                          Icons.eco_rounded,
                                          size: 20,
                                          color: Color(0xFF16A36A),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    InkWell(
                                      borderRadius: BorderRadius.circular(12),
                                      onTap: () => setState(() =>
                                          _decisionLeaf = _decisionLeaf == 'bad' ? 'none' : 'bad'),
                                      child: Container(
                                        padding: const EdgeInsets.all(10),
                                        decoration: BoxDecoration(
                                          color: _decisionLeaf == 'bad'
                                              ? const Color(0xFF92400E).withValues(alpha: 0.14)
                                              : Theme.of(context).colorScheme.surfaceContainerLow,
                                          borderRadius: BorderRadius.circular(12),
                                          border: Border.all(
                                            color: _decisionLeaf == 'bad'
                                                ? const Color(0xFF92400E)
                                                : Theme.of(context).colorScheme.outlineVariant,
                                          ),
                                        ),
                                        child: const Icon(
                                          Icons.eco_rounded,
                                          size: 20,
                                          color: Color(0xFF92400E),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: DropdownButtonFormField<String>(
                                        isExpanded: true,
                                        value: _reminderFrequency,
                                        decoration: const InputDecoration(
                                          isDense: true,
                                          labelText: 'Reminder',
                                          border: OutlineInputBorder(),
                                        ),
                                        items: const [
                                          DropdownMenuItem(value: 'none', child: Text('No Reminder')),
                                          DropdownMenuItem(value: 'monthly', child: Text('Monthly')),
                                          DropdownMenuItem(value: 'yearly', child: Text('Yearly')),
                                        ],
                                        onChanged: (v) => setState(() => _reminderFrequency = v ?? 'none'),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Row(
                                  children: [
                                    Expanded(
                                      child: DropdownButtonFormField<String>(
                                        isExpanded: true,
                                        value: _scheduleKind,
                                        decoration: const InputDecoration(
                                          isDense: true,
                                          labelText: 'Schedule Type',
                                          border: OutlineInputBorder(),
                                        ),
                                        items: const [
                                          DropdownMenuItem(value: 'none', child: Text('One-time')),
                                          DropdownMenuItem(value: 'subscription', child: Text('Subscription')),
                                          DropdownMenuItem(value: 'recurring', child: Text('Recurring')),
                                          DropdownMenuItem(value: 'scheduled_bill', child: Text('Scheduled Bill')),
                                        ],
                                        onChanged: (v) => setState(() {
                                          _scheduleKind = v ?? 'none';
                                          _isSubscription = _scheduleKind == 'subscription';
                                        }),
                                      ),
                                    ),
                                    if (_loanDirection != 'none') ...[
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: DropdownButtonFormField<String>(
                                          isExpanded: true,
                                          value: _loanTerm,
                                          decoration: const InputDecoration(
                                            isDense: true,
                                            labelText: 'Term',
                                            border: OutlineInputBorder(),
                                          ),
                                          items: const [
                                            DropdownMenuItem(value: 'one_time', child: Text('One Time')),
                                            DropdownMenuItem(value: 'long_term', child: Text('Long Term')),
                                          ],
                                          onChanged: (v) => setState(() => _loanTerm = v ?? 'one_time'),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                if (goals.isNotEmpty) ...[
                                  const SizedBox(height: 12),
                                  DropdownButtonFormField<String?>(
                                    isExpanded: true,
                                    value: _goalId,
                                    decoration: const InputDecoration(
                                      labelText:
                                          'Piggy Bank (Optional)',
                                    ),
                                    items: [
                                      const DropdownMenuItem<String?>(
                                          value: null, child: Text('None')),
                                      ...goals
                                          .map((g) => DropdownMenuItem<String?>(
                                                value: g.id,
                                                child: Text(g.name),
                                              )),
                                    ],
                                    onChanged: (v) =>
                                        setState(() => _goalId = v),
                                  ),
                                ],
                                const SizedBox(height: 12),
                                StreamBuilder<List<Contact>>(
                                  stream: ref
                                      .read(peopleRepositoryProvider)
                                      .watchContacts(),
                                  builder: (context, cSnap) {
                                    final contacts = cSnap.data ?? const [];
                                    final selectedContact = contacts
                                        .cast<Contact?>()
                                        .firstWhere(
                                            (c) => c?.id == _contactId,
                                            orElse: () => null);
                                    return Row(
                                      children: [
                                        Expanded(
                                          child: InkWell(
                                            borderRadius:
                                                BorderRadius.circular(14),
                                            onTap: () => _pickContactSearchable(
                                                context, contacts),
                                            child: InputDecorator(
                                              decoration: const InputDecoration(
                                                labelText: 'Person (Optional)',
                                                prefixIcon: Icon(Icons
                                                    .person_outline_rounded),
                                              ),
                                              child: Row(
                                                children: [
                                                  Expanded(
                                                    child: Text(
                                                      selectedContact
                                                              ?.fullName ??
                                                          'Tap to search contacts',
                                                      style: TextStyle(
                                                        color: selectedContact ==
                                                                null
                                                            ? cs.onSurfaceVariant
                                                            : cs.onSurface,
                                                      ),
                                                    ),
                                                  ),
                                                  const Icon(
                                                    LucideIcons.search,
                                                    size: 18,
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                        if (_contactId != null)
                                          IconButton(
                                            tooltip: 'Clear Person',
                                            icon: const Icon(
                                                LucideIcons.x,
                                                size: 18),
                                            onPressed: () => setState(
                                                () => _contactId = null),
                                          ),
                                        IconButton(
                                          tooltip: 'New Contact',
                                          icon: const Icon(
                                              LucideIcons.user_plus),
                                          onPressed: () async {
                                            final newId =
                                                await showModalBottomSheet<
                                                    String>(
                                              context: context,
                                              isScrollControlled: true,
                                              builder: (_) =>
                                                  const ContactFormSheet(),
                                            );
                                            if (newId != null && mounted) {
                                              setState(
                                                  () => _contactId = newId);
                                            }
                                          },
                                        ),
                                      ],
                                    );
                                  },
                                ),
                                const SizedBox(height: 12),
                                DropdownButtonFormField<String>(
                                  value: _loanDirection,
                                  decoration: const InputDecoration(
                                    labelText:
                                        'Lending & Borrowing (Optional)',
                                  ),
                                  items: const [
                                    DropdownMenuItem(
                                        value: 'none',
                                        child:
                                            Text('Standard Payment / Receipt')),
                                    DropdownMenuItem(
                                        value: 'lent',
                                        child: Text('Lent Money')),
                                    DropdownMenuItem(
                                        value: 'borrowed',
                                        child: Text('Borrowed Money')),
                                    DropdownMenuItem(
                                        value: 'repayment_received',
                                        child: Text('Repayment Received')),
                                    DropdownMenuItem(
                                        value: 'repayment_paid',
                                        child: Text('Repayment Paid')),
                                  ],
                                  onChanged: (v) => setState(
                                      () => _loanDirection = v ?? 'none'),
                                ),
                                const SizedBox(height: 12),
                                TextFormField(
                                  controller: _noteCtrl,
                                  maxLines: 2,
                                  decoration: const InputDecoration(
                                    labelText: 'Notes (Optional)',
                                  ),
                                ),
                                const SizedBox(height: 12),
                                TextFormField(
                                  controller: _locationCtrl,
                                  decoration: InputDecoration(
                                    labelText: 'Location (Optional)',
                                    prefixIcon: const Icon(
                                        LucideIcons.map_pin),
                                    suffixIcon: IconButton(
                                      tooltip: 'Detect Current Location',
                                      icon: const Icon(
                                          LucideIcons.locate_fixed),
                                      onPressed: () async {
                                        final snap =
                                            await LocationWeatherService
                                                .instance
                                                .fetchCurrentLocationAndWeather(
                                                    includeWeather: false);
                                        if (snap != null && mounted) {
                                          setState(() {
                                            _locationCtrl.text =
                                                snap.locationName;
                                            _latitude = snap.latitude;
                                            _longitude = snap.longitude;
                                          });
                                        }
                                      },
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 8),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                          FilledButton(
                            onPressed: _saving || _accountId == null
                                ? null
                                : () => _submit(accounts, cats),
                            child: Text(_saving
                                ? 'Saving...'
                                : (widget.existing == null
                                    ? 'Save Transaction'
                                    : 'Update Transaction')),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _pickCategory(BuildContext context) async {
    final picked = await showModalBottomSheet<FinanceCategory>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => CategoryPickerSheet(
        isIncome: _type == 'income',
        selectedCategoryId: _categoryId,
      ),
    );
    if (picked != null && mounted) {
      setState(() => _categoryId = picked.id);
    }
  }

  Future<void> _submit(
    List<FinancialAccount> accounts,
    List<FinanceCategory> cats,
  ) async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);

    final repo = ref.read(financeRepositoryProvider);
    final amountMinor =
        (double.parse(_amountCtrl.text.trim()) * 100).round().abs();
    final transferTo = _type == 'transfer'
        ? (_transferToId ??
            accounts
                .firstWhere((a) => a.id != _accountId,
                    orElse: () => accounts.first)
                .id)
        : null;

    var resolvedTitle = _titleCtrl.text.trim();
    if (resolvedTitle.isEmpty) {
      if (_type == 'transfer') {
        resolvedTitle = 'Transfer';
      } else {
        final cat = cats.cast<FinanceCategory?>().firstWhere(
              (c) => c?.id == _categoryId,
              orElse: () => null,
            );
        resolvedTitle = cat?.name ??
            (_type == 'income' ? 'Income' : 'Expense');
      }
    }

    if (widget.existing == null) {
      await repo.addTransaction(
        accountId: _accountId!,
        categoryId: _type == 'transfer' ? null : _categoryId,
        amountMinor: amountMinor,
        type: _type,
        transferToAccountId: transferTo,
        title: resolvedTitle,
        note: _noteCtrl.text,
        paymentMethod: _paymentMethod,
        occurredAt: _occurredAt,
        recurrenceRule: _buildRecurrenceRule(),
        isSubscription: _isSubscription,
        goalId: _goalId,
        contactId: _contactId,
        loanDirection: _loanDirection,
        decisionLeaf: _decisionLeaf,
        scheduleKind: _scheduleKind,
        reminderFrequency: _reminderFrequency,
        loanTerm: _loanTerm,
        locationName: _locationCtrl.text,
        latitude: _latitude,
        longitude: _longitude,
      );
    } else {
      await repo.updateTransaction(
        id: widget.existing!.id,
        accountId: _accountId!,
        categoryId: _type == 'transfer' ? null : _categoryId,
        amountMinor: amountMinor,
        type: _type,
        transferToAccountId: transferTo,
        title: resolvedTitle,
        note: _noteCtrl.text,
        paymentMethod: _paymentMethod,
        occurredAt: _occurredAt,
        recurrenceRule: _buildRecurrenceRule(),
        isSubscription: _isSubscription,
        contactId: _contactId,
        loanDirection: _loanDirection,
        decisionLeaf: _decisionLeaf,
        scheduleKind: _scheduleKind,
        reminderFrequency: _reminderFrequency,
        loanTerm: _loanTerm,
        locationName: _locationCtrl.text,
        latitude: _latitude,
        longitude: _longitude,
      );
    }

    if (mounted) Navigator.of(context).pop();
  }
}
