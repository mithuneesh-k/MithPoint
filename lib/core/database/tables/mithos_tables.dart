import 'package:drift/drift.dart';

class LibraryItems extends Table {
  TextColumn get id => text()();
  TextColumn get mediaType =>
      text()(); // book, movie, show, music, video, game
  TextColumn get title => text().withLength(min: 1, max: 200)();
  TextColumn get creator => text().withDefault(const Constant(''))();
  TextColumn get status =>
      text().withDefault(const Constant('planned'))(); // planned, consuming, completed, dropped
  IntColumn get rating => integer().nullable()();
  TextColumn get url => text().withDefault(const Constant(''))();
  TextColumn get notes => text().withDefault(const Constant(''))();
  TextColumn get consumedDateKey => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

class MithquestItems extends Table {
  TextColumn get id => text()();
  TextColumn get pillar =>
      text()(); // goal, commitment, passion, dream, bucket_list
  TextColumn get title => text().withLength(min: 1, max: 200)();
  TextColumn get description => text().withDefault(const Constant(''))();
  TextColumn get status =>
      text().withDefault(const Constant('active'))(); // active, completed, paused, archived
  DateTimeColumn get targetDate => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

class LibraryCollections extends Table {
  TextColumn get id => text()();
  TextColumn get name => text().withLength(min: 1, max: 120)();
  TextColumn get description => text().withDefault(const Constant(''))();
  TextColumn get colorHex => text().withDefault(const Constant('#2563EB'))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

class LibraryCollectionItems extends Table {
  TextColumn get collectionId =>
      text().references(LibraryCollections, #id, onDelete: KeyAction.cascade)();
  TextColumn get resourceId =>
      text().references(LibraryItems, #id, onDelete: KeyAction.cascade)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {collectionId, resourceId};
}

class AppTags extends Table {
  TextColumn get id => text()();
  TextColumn get name => text().withLength(min: 1, max: 80)();
  TextColumn get colorHex => text().withDefault(const Constant('#2563EB'))();
  TextColumn get iconName => text().withDefault(const Constant('label'))();
  TextColumn get category => text().withDefault(const Constant('General'))();
  TextColumn get moduleScope => text().withDefault(const Constant('all'))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

class EntityTags extends Table {
  TextColumn get tagId =>
      text().references(AppTags, #id, onDelete: KeyAction.cascade)();
  TextColumn get entityType => text()();
  TextColumn get entityId => text()();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {tagId, entityType, entityId};
}
