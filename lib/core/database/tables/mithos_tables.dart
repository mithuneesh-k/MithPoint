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
  IntColumn get personalRating => integer().nullable()();
  TextColumn get needlesJson => text().withDefault(const Constant('[]'))();
  TextColumn get peopleIdsJson => text().withDefault(const Constant('[]'))();
  TextColumn get categoriesJson => text().withDefault(const Constant('[]'))();
  TextColumn get url => text().withDefault(const Constant(''))();
  TextColumn get notes => text().withDefault(const Constant(''))();
  TextColumn get consumedDateKey => text().nullable()();
  TextColumn get coverUrl => text().withDefault(const Constant(''))();
  TextColumn get pdfUrl => text().withDefault(const Constant(''))();
  TextColumn get synopsis => text().withDefault(const Constant(''))();
  TextColumn get releaseYear => text().withDefault(const Constant(''))();
  TextColumn get genres => text().withDefault(const Constant(''))();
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

class AutomationRules extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text().withDefault(const Constant('owner'))();
  TextColumn get name => text().withLength(min: 1, max: 160)();
  TextColumn get triggerEvent => text()();
  TextColumn get conditionJson => text().withDefault(const Constant('{}'))();
  TextColumn get targetModule => text()();
  TextColumn get actionType => text()();
  TextColumn get actionConfigJson =>
      text().withDefault(const Constant('{}'))();
  BoolColumn get isEnabled => boolean().withDefault(const Constant(true))();
  IntColumn get revision => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

class EntityLinks extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text().withDefault(const Constant('owner'))();
  TextColumn get sourceType => text()();
  TextColumn get sourceId => text()();
  TextColumn get targetType => text()();
  TextColumn get targetId => text()();
  TextColumn get relationLabel => text().withDefault(const Constant('related'))();
  TextColumn get notes => text().withDefault(const Constant(''))();
  TextColumn get pillar => text().withDefault(const Constant(''))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}
