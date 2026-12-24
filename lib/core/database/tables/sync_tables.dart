import 'package:drift/drift.dart';

class SyncOutbox extends Table {
  TextColumn get id => text()();
  TextColumn get entityTable => text()();
  TextColumn get recordId => text()();
  TextColumn get operation => text()(); // upsert, delete
  TextColumn get payloadJson => text().withDefault(const Constant('{}'))();
  IntColumn get retryCount => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}
