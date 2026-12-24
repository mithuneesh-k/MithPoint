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
