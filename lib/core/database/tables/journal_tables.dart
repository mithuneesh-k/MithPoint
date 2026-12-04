import 'package:drift/drift.dart';

@TableIndex(name: 'idx_journal_entries_date_key', columns: {#dateKey})
class JournalEntries extends Table {
  TextColumn get id => text()();
  TextColumn get dateKey => text().withLength(min: 10, max: 10)(); // YYYY-MM-DD
  TextColumn get title => text().withDefault(const Constant(''))();
  TextColumn get contentMarkdown => text().withDefault(const Constant(''))();
  TextColumn get highlightsJson => text().withDefault(const Constant('[]'))();
  TextColumn get learningsJson => text().withDefault(const Constant('[]'))();
  IntColumn get wakeUpTimeMinutes => integer().nullable()();
  IntColumn get sleepTimeMinutes => integer().nullable()();
  IntColumn get mood => integer().nullable()(); // 1..10
  IntColumn get energy => integer().nullable()(); // 1..10
  TextColumn get tagsJson => text().withDefault(const Constant('[]'))();
  TextColumn get templateId => text().nullable()();
  BoolColumn get isDailyReflection => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

class JournalAttachments extends Table {
