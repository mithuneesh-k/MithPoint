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
  TextColumn get locationName => text().withDefault(const Constant(''))();
  TextColumn get weatherSummary => text().withDefault(const Constant(''))();
  RealColumn get latitude => real().nullable()();
  RealColumn get longitude => real().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

class JournalAttachments extends Table {
  TextColumn get id => text()();
  TextColumn get entryId => text().references(JournalEntries, #id, onDelete: KeyAction.cascade)();
  TextColumn get filePath => text()();
  TextColumn get driveFileId => text().nullable()();
  TextColumn get fileName => text()();
  TextColumn get mimeType => text().withDefault(const Constant('application/octet-stream'))();
  IntColumn get fileSizeBytes => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

class JournalRevisions extends Table {
  TextColumn get id => text()();
  TextColumn get entryId =>
      text().references(JournalEntries, #id, onDelete: KeyAction.cascade)();
  TextColumn get contentMarkdown => text().withDefault(const Constant(''))();
  IntColumn get mood => integer().nullable()();
  IntColumn get energy => integer().nullable()();
  IntColumn get revisionNumber => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

class JournalTemplates extends Table {
  TextColumn get id => text()();
  TextColumn get name => text().withLength(min: 1, max: 100)();
  TextColumn get description => text().withDefault(const Constant(''))();
  TextColumn get titleTemplate => text().withDefault(const Constant(''))();
  TextColumn get bodyTemplate => text().withDefault(const Constant(''))();
  IntColumn get defaultMood => integer().nullable()();
  TextColumn get defaultTagsJson => text().withDefault(const Constant('[]'))();
  BoolColumn get isBuiltIn => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}
