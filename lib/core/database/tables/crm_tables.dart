import 'package:drift/drift.dart';

@TableIndex(name: 'idx_contacts_google_res', columns: {#googleResourceName})
class Contacts extends Table {
  TextColumn get id => text()();
  TextColumn get fullName => text().withLength(min: 1, max: 160)();
  TextColumn get firstName => text().withDefault(const Constant(''))();
  TextColumn get lastName => text().withDefault(const Constant(''))();
  TextColumn get phoneticName => text().withDefault(const Constant(''))();
  TextColumn get nickname => text().withDefault(const Constant(''))();
  TextColumn get nicknamesJson => text().withDefault(const Constant('[]'))();
  TextColumn get gender => text().withDefault(const Constant(''))();
  TextColumn get nationality => text().withDefault(const Constant(''))();
  TextColumn get language => text().withDefault(const Constant(''))();
  TextColumn get photoPath => text().nullable()();
  TextColumn get photoDriveFileId => text().nullable()();
  TextColumn get phonesJson => text().withDefault(const Constant('[]'))();
  TextColumn get emailsJson => text().withDefault(const Constant('[]'))();
  TextColumn get addressesJson => text().withDefault(const Constant('[]'))();
  TextColumn get birthday => text().nullable()(); // DD-MM-YYYY or DD-MM
  TextColumn get importantDatesJson =>
      text().withDefault(const Constant('[]'))();
  TextColumn get organisation => text().withDefault(const Constant(''))();
  TextColumn get jobTitle => text().withDefault(const Constant(''))();
  TextColumn get school => text().withDefault(const Constant(''))();
  TextColumn get college => text().withDefault(const Constant(''))();
  TextColumn get department => text().withDefault(const Constant(''))();
  TextColumn get rollNumber => text().withDefault(const Constant(''))();
  TextColumn get hometown => text().withDefault(const Constant(''))();
  TextColumn get customFieldsJson => text().withDefault(const Constant('{}'))();
  TextColumn get relationshipCategory =>
      text().withDefault(const Constant(''))();
  TextColumn get relationshipStrength =>
      text().withDefault(const Constant(''))();
  TextColumn get howWeMet => text().withDefault(const Constant(''))();
  DateTimeColumn get lastContacted => dateTime().nullable()();
  TextColumn get notes => text().withDefault(const Constant(''))();
  TextColumn get socialLinksJson => text().withDefault(const Constant('{}'))();
  TextColumn get firstMet => text().withDefault(const Constant(''))();
  TextColumn get interests => text().withDefault(const Constant(''))();
  TextColumn get career => text().withDefault(const Constant(''))();
  TextColumn get strengths => text().withDefault(const Constant(''))();
  TextColumn get weaknesses => text().withDefault(const Constant(''))();
  TextColumn get valuesText => text().withDefault(const Constant(''))();
  TextColumn get goals => text().withDefault(const Constant(''))();
  TextColumn get favoriteTopics => text().withDefault(const Constant(''))();
  TextColumn get dislikes => text().withDefault(const Constant(''))();
  TextColumn get funFacts => text().withDefault(const Constant(''))();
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
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

class ContactTagLinks extends Table {
  TextColumn get contactId =>
      text().references(Contacts, #id, onDelete: KeyAction.cascade)();
  TextColumn get tagId =>
      text().references(ContactTags, #id, onDelete: KeyAction.cascade)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {contactId, tagId};
}

class ContactRelationships extends Table {
  TextColumn get id => text()();
  TextColumn get fromContactId =>
      text().references(Contacts, #id, onDelete: KeyAction.cascade)();
  TextColumn get toContactId =>
      text().references(Contacts, #id, onDelete: KeyAction.cascade)();
  TextColumn get relationshipLabel => text().withLength(min: 1, max: 80)();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

@TableIndex(name: 'idx_journal_contact_date', columns: {#dateKey})
@TableIndex(
  name: 'idx_journal_contact_unique',
  columns: {#dateKey, #contactId},
  unique: true,
)
class JournalContactLinks extends Table {
  TextColumn get id => text()();
  TextColumn get dateKey => text().withLength(min: 10, max: 10)();
  TextColumn get contactId =>
      text().references(Contacts, #id, onDelete: KeyAction.cascade)();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

@TableIndex(name: 'idx_person_interactions_contact', columns: {#contactId})
class PersonInteractions extends Table {
  TextColumn get id => text()();
  TextColumn get contactId =>
      text().references(Contacts, #id, onDelete: KeyAction.cascade)();
  TextColumn get interactionType =>
      text().withDefault(const Constant('meeting'))();
  DateTimeColumn get occurredAt => dateTime()();
  TextColumn get dateKey => text().withLength(min: 10, max: 10)();
  TextColumn get description => text().withDefault(const Constant(''))();
  TextColumn get journalEntryId => text().nullable()();
  TextColumn get calendarEventId => text().nullable()();
  TextColumn get tagsJson => text().withDefault(const Constant('[]'))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

class PersonFollowups extends Table {
  TextColumn get id => text()();
  TextColumn get contactId =>
      text().references(Contacts, #id, onDelete: KeyAction.cascade)();
  DateTimeColumn get dueDate => dateTime()();
  TextColumn get note => text().withDefault(const Constant(''))();
  BoolColumn get isCompleted => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}
