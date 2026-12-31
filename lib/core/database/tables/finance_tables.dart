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
  TextColumn get pillar => text().withDefault(const Constant(''))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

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
  TextColumn get piggySize => text().withDefault(const Constant('medium'))();
  BoolColumn get hasDefiniteEnd => boolean().withDefault(const Constant(false))();
  TextColumn get purpose => text().withDefault(const Constant(''))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

@TableIndex(name: 'idx_transactions_date_key', columns: {#dateKey})
@TableIndex(name: 'idx_transactions_account', columns: {#accountId})
@TableIndex(name: 'idx_transactions_category', columns: {#categoryId})
class Transactions extends Table {
  TextColumn get id => text()();
  TextColumn get accountId => text().references(FinancialAccounts, #id, onDelete: KeyAction.cascade)();
  TextColumn get categoryId => text().nullable().references(FinanceCategories, #id, onDelete: KeyAction.setNull)();
  IntColumn get amountMinor => integer()(); // Always >= 0 in minor units (paise)
  TextColumn get type => text()(); // 'expense', 'income', 'transfer'
  TextColumn get transferToAccountId => text().nullable().references(FinancialAccounts, #id, onDelete: KeyAction.setNull)();
  TextColumn get title => text().withLength(min: 1, max: 160)();
  TextColumn get note => text().withDefault(const Constant(''))();
  TextColumn get paymentMethod => text().withDefault(const Constant('UPI'))();
  DateTimeColumn get occurredAt => dateTime()();
  TextColumn get dateKey => text().withLength(min: 10, max: 10)(); // YYYY-MM-DD
  TextColumn get recurrenceRule => text().withDefault(const Constant('none'))(); // none, daily, weekly, monthly, yearly
  BoolColumn get isSubscription => boolean().withDefault(const Constant(false))();
  DateTimeColumn get nextOccurrenceAt => dateTime().nullable()();
  TextColumn get goalId => text().nullable().references(SavingsGoals, #id, onDelete: KeyAction.setNull)();
  TextColumn get contactId => text().nullable().references(Contacts, #id, onDelete: KeyAction.setNull)();
  TextColumn get loanDirection => text().withDefault(const Constant('none'))(); // none, lent, borrowed, repayment_received, repayment_paid
  TextColumn get decisionLeaf => text().withDefault(const Constant('none'))(); // good, bad, none
  TextColumn get scheduleKind => text().withDefault(const Constant('none'))(); // none, subscription, recurring, scheduled_bill
  TextColumn get reminderFrequency => text().withDefault(const Constant('none'))(); // none, monthly, yearly
  BoolColumn get isActiveRecurring => boolean().withDefault(const Constant(true))();
  TextColumn get loanTerm => text().withDefault(const Constant('one_time'))(); // one_time, long_term
  TextColumn get locationName => text().withDefault(const Constant(''))();
  RealColumn get latitude => real().nullable()();
  RealColumn get longitude => real().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

class Budgets extends Table {
  TextColumn get id => text()();
  TextColumn get name => text().withLength(min: 1, max: 120)();
  IntColumn get amountMinor => integer()();
  TextColumn get periodType => text().withDefault(const Constant('monthly'))(); // weekly, monthly, yearly, custom
  DateTimeColumn get startDate => dateTime()();
  DateTimeColumn get endDate => dateTime()();
  TextColumn get categoryId => text().nullable().references(FinanceCategories, #id, onDelete: KeyAction.cascade)();
  TextColumn get colorHex => text().withDefault(const Constant('#5E35B1'))();
  TextColumn get budgetKind => text().withDefault(const Constant('expense'))(); // expense, savings
  IntColumn get periodCount => integer().withDefault(const Constant(1))();
  TextColumn get trackingMode => text().withDefault(const Constant('all'))(); // added_only, all
  TextColumn get categoryIdsJson => text().withDefault(const Constant('[]'))();
  TextColumn get selectedDaysJson => text().withDefault(const Constant('[]'))();
  TextColumn get notes => text().withDefault(const Constant(''))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}
