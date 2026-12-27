import 'package:drift/drift.dart';

@TableIndex(name: 'idx_learning_resources_date', columns: {#dateKey})
@TableIndex(name: 'idx_learning_resources_url', columns: {#normalizedUrl})
class LearningResources extends Table {
  TextColumn get id => text()();
  TextColumn get url => text()();
  TextColumn get normalizedUrl => text()();
  TextColumn get title => text().withDefault(const Constant(''))();
  TextColumn get notes => text().withDefault(const Constant(''))();
  TextColumn get rawCaptureText => text().withDefault(const Constant(''))();
  TextColumn get takeaway => text().withDefault(const Constant(''))();
  TextColumn get sourceType => text().withDefault(const Constant('general'))();
  TextColumn get category => text().withDefault(const Constant('General'))();
  TextColumn get tagsJson => text().withDefault(const Constant('[]'))();
  TextColumn get contactId => text().nullable()();
  TextColumn get thumbnailUrl => text().nullable()();
  TextColumn get sourceDomain => text().withDefault(const Constant(''))();
  TextColumn get dateKey => text().withLength(min: 10, max: 10)();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

class KnowledgeCategories extends Table {
  TextColumn get id => text()();
  TextColumn get name => text().withLength(min: 1, max: 80)();
  TextColumn get parentName => text().withDefault(const Constant(''))();
  TextColumn get iconName => text().withDefault(const Constant('school'))();
  TextColumn get colorHex => text().withDefault(const Constant('#1565C0'))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  TextColumn get description => text().withDefault(const Constant(''))();
  TextColumn get coverImage => text().withDefault(const Constant(''))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

class KnowledgeNotes extends Table {
  TextColumn get id => text()();
  TextColumn get title => text().withLength(min: 1, max: 200)();
  TextColumn get contentMarkdown => text().withDefault(const Constant(''))();
  TextColumn get topicName => text().withDefault(const Constant('General'))();
  TextColumn get tagsJson => text().withDefault(const Constant('[]'))();
  BoolColumn get isPublished => boolean().withDefault(const Constant(true))();
  IntColumn get revision => integer().withDefault(const Constant(1))();
  TextColumn get externalUrl => text().withDefault(const Constant(''))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

class LearningSources extends Table {
  TextColumn get id => text()();
  TextColumn get learningId => text().nullable()();
  TextColumn get knowledgeNoteId => text().nullable()();
  TextColumn get libraryItemId => text().nullable()();
  TextColumn get contactId => text().nullable()();
  TextColumn get sourceType => text().withDefault(const Constant('general'))();
  TextColumn get pageRange => text().withDefault(const Constant(''))();
  IntColumn get timestampSeconds => integer().nullable()();
  TextColumn get sectionRef => text().withDefault(const Constant(''))();
  TextColumn get contextNote => text().withDefault(const Constant(''))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}
