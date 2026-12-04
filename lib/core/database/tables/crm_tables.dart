import 'package:drift/drift.dart';

@TableIndex(name: 'idx_contacts_google_res', columns: {#googleResourceName})
class Contacts extends Table {
  TextColumn get id => text()();
  TextColumn get fullName => text().withLength(min: 1, max: 160)();
  TextColumn get photoPath => text().nullable()();
  TextColumn get phonesJson => text().withDefault(const Constant('[]'))();
  TextColumn get emailsJson => text().withDefault(const Constant('[]'))();
  TextColumn get birthday => text().nullable()(); // YYYY-MM-DD or MM-DD
  TextColumn get organisation => text().withDefault(const Constant(''))();
  TextColumn get jobTitle => text().withDefault(const Constant(''))();
  TextColumn get relationshipCategory =>
      text().withDefault(const Constant(''))();
  TextColumn get notes => text().withDefault(const Constant(''))();
  TextColumn get source =>
      text().withDefault(const Constant('local'))(); // local, google, vcf
  TextColumn get googleResourceName => text().nullable()();
  TextColumn get googleEtag => text().nullable()();
  BoolColumn get isArchived => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

@TableIndex(name: 'idx_contact_tags_name', columns: {#name}, unique: true)
class ContactTags extends Table {
  TextColumn get id => text()();
  TextColumn get name => text().withLength(min: 1, max: 60)();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

class ContactTagLinks extends Table {
