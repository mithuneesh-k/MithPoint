import 'package:drift/drift.dart';
import 'crm_tables.dart';

class FinancialAccounts extends Table {
  TextColumn get id => text()();
  TextColumn get name => text().withLength(min: 1, max: 100)();
  TextColumn get accountType => text().withDefault(const Constant('bank'))(); // cash, bank, card, upi, savings
  TextColumn get currencyCode => text().withDefault(const Constant('INR'))();
  TextColumn get currencySymbol => text().withDefault(const Constant('₹'))();
  IntColumn get initialBalanceMinor => integer().withDefault(const Constant(0))();
  TextColumn get colorHex => text().withDefault(const Constant('#2E7D32'))();
  TextColumn get iconName => text().withDefault(const Constant('account_balance_wallet'))();
  BoolColumn get isDefault => boolean().withDefault(const Constant(false))();
  BoolColumn get isArchived => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

class FinanceCategories extends Table {
  TextColumn get id => text()();
  TextColumn get name => text().withLength(min: 1, max: 80)();
  TextColumn get parentCategoryId => text().nullable().references(FinanceCategories, #id, onDelete: KeyAction.setNull)();
  BoolColumn get isIncome => boolean().withDefault(const Constant(false))();
  TextColumn get iconName => text().withDefault(const Constant('category'))();
  TextColumn get colorHex => text().withDefault(const Constant('#1976D2'))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  BoolColumn get isHidden => boolean().withDefault(const Constant(false))();
  BoolColumn get isBuiltIn => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

class SavingsGoals extends Table {
  TextColumn get id => text()();
  TextColumn get name => text().withLength(min: 1, max: 120)();
  IntColumn get targetAmountMinor => integer()();
  IntColumn get currentAmountMinor => integer().withDefault(const Constant(0))();
  DateTimeColumn get targetDate => dateTime().nullable()();
  TextColumn get colorHex => text().withDefault(const Constant('#00897B'))();
  TextColumn get iconName => text().withDefault(const Constant('savings'))();
  BoolColumn get isCompleted => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();
