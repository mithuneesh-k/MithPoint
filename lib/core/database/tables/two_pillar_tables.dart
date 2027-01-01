import 'package:drift/drift.dart';

class Goals extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text().withDefault(const Constant('owner'))();
  TextColumn get name => text().withLength(min: 1, max: 200)();
  TextColumn get description => text().withDefault(const Constant(''))();
  TextColumn get category => text().withDefault(const Constant('Life'))();
  TextColumn get pillar => text().withDefault(const Constant('Life'))();
  TextColumn get parentGoalId => text().nullable()();
  TextColumn get questPillar =>
      text().withDefault(const Constant('goal'))(); // goal, commitment, passion, dream
  TextColumn get startDate => text().withDefault(const Constant(''))();
  TextColumn get targetDate => text().withDefault(const Constant(''))();
  IntColumn get baselineValue => integer().withDefault(const Constant(0))();
  IntColumn get targetValue => integer().withDefault(const Constant(100))();
  IntColumn get currentValue => integer().withDefault(const Constant(0))();
  TextColumn get unit => text().withDefault(const Constant(''))();
  TextColumn get progressMethod =>
      text().withDefault(const Constant('manual'))();
  TextColumn get sourceConfigJson => text().withDefault(const Constant('{}'))();
  TextColumn get formulaExplanation => text().withDefault(const Constant(''))();
  TextColumn get status => text().withDefault(const Constant('active'))();
  IntColumn get revision => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

class GoalMilestones extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text().withDefault(const Constant('owner'))();
  TextColumn get goalId =>
      text().references(Goals, #id, onDelete: KeyAction.cascade)();
  TextColumn get title => text().withLength(min: 1, max: 200)();
  IntColumn get targetValue => integer().withDefault(const Constant(1))();
  BoolColumn get isCompleted => boolean().withDefault(const Constant(false))();
  DateTimeColumn get completedAt => dateTime().nullable()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  IntColumn get revision => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

class GoalRelationships extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text().withDefault(const Constant('owner'))();
  TextColumn get fromGoalId => text()();
  TextColumn get toGoalId => text()();
  TextColumn get relationType =>
      text().withDefault(const Constant('supports'))();
  IntColumn get revision => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

class LifeVersions extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text().withDefault(const Constant('owner'))();
  IntColumn get versionNumber => integer().withDefault(const Constant(1))();
  TextColumn get name => text().withLength(min: 1, max: 160)();
  IntColumn get startAge => integer().nullable()();
  IntColumn get endAge => integer().nullable()();
  TextColumn get lifeStage => text().withDefault(const Constant(''))();
  TextColumn get status => text().withDefault(const Constant('completed'))();
  TextColumn get colorHex => text().withDefault(const Constant('#2563EB'))();
  TextColumn get definingQuote => text().withDefault(const Constant(''))();
  TextColumn get essenceQuote => text().withDefault(const Constant(''))();
  TextColumn get narrativeJson => text().withDefault(const Constant('{}'))();
  TextColumn get sourcePath => text().withDefault(const Constant(''))();
  IntColumn get revision => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

class TasteHistory extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text().withDefault(const Constant('owner'))();
  TextColumn get subject => text().withLength(min: 1, max: 200)();
  TextColumn get category => text().withDefault(const Constant('Movie'))();
  TextColumn get preferenceStatus =>
      text().withDefault(const Constant('enjoyed'))();
  TextColumn get startPeriod => text().withDefault(const Constant(''))();
  TextColumn get endPeriod => text().withDefault(const Constant(''))();
  TextColumn get lifeVersionId => text().nullable()();
  TextColumn get notes => text().withDefault(const Constant(''))();
  TextColumn get source => text().withDefault(const Constant('manual'))();
  TextColumn get sourcePath => text().withDefault(const Constant(''))();
  IntColumn get revision => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

class TravelHistory extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text().withDefault(const Constant('owner'))();
  TextColumn get destination => text().withLength(min: 1, max: 200)();
  TextColumn get countryRegion => text().withDefault(const Constant(''))();
  TextColumn get startDate => text().withDefault(const Constant(''))();
  TextColumn get endDate => text().withDefault(const Constant(''))();
  TextColumn get placesVisited => text().withDefault(const Constant(''))();
  TextColumn get companions => text().withDefault(const Constant(''))();
  TextColumn get notes => text().withDefault(const Constant(''))();
  TextColumn get travelType => text().withDefault(const Constant('custom'))();
  TextColumn get pillar => text().withDefault(const Constant('Life'))();
  TextColumn get companionIdsJson => text().withDefault(const Constant('[]'))();
  TextColumn get lifeVersionId => text().nullable()();
  TextColumn get placeId => text().nullable()();
  TextColumn get driveUrl => text().withDefault(const Constant(''))();
  RealColumn get latitude => real().nullable()();
  RealColumn get longitude => real().nullable()();
  TextColumn get sourcePath => text().withDefault(const Constant(''))();
  IntColumn get revision => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

class LifeMemories extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text().withDefault(const Constant('owner'))();
  TextColumn get memoryType =>
      text().withDefault(const Constant('memory'))(); // achievement, happiness, difficult, lesson, memory
  TextColumn get title => text().withLength(min: 1, max: 200)();
  TextColumn get content => text().withDefault(const Constant(''))();
  TextColumn get eventDate => text().withDefault(const Constant(''))();
  TextColumn get datePrecision =>
      text().withDefault(const Constant('confirmed'))(); // or 'thing' | 'place' for happiness
  TextColumn get lifeVersionId => text().nullable()();
  TextColumn get sourceJournalId => text().nullable()();
  TextColumn get linkedGoalId => text().nullable()();
  TextColumn get placeId => text().nullable()();
  BoolColumn get isSensitive => boolean().withDefault(const Constant(false))();
  BoolColumn get hideFromTimeline =>
      boolean().withDefault(const Constant(false))();
  BoolColumn get allowAi => boolean().withDefault(const Constant(true))();
  TextColumn get sourcePath => text().withDefault(const Constant(''))();
  IntColumn get revision => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

class Reviews extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text().withDefault(const Constant('owner'))();
  TextColumn get periodType =>
      text().withDefault(const Constant('weekly'))();
  TextColumn get periodKey => text()();
  TextColumn get startDate => text()();
  TextColumn get endDate => text()();
  TextColumn get statsSnapshotJson => text().withDefault(const Constant('{}'))();
  TextColumn get reflectionsJson => text().withDefault(const Constant('{}'))();
  TextColumn get looseEndsJson => text().withDefault(const Constant('[]'))();
  TextColumn get objectivesJson => text().withDefault(const Constant('[]'))();
  TextColumn get summaryMarkdown => text().withDefault(const Constant(''))();
  TextColumn get status => text().withDefault(const Constant('completed'))();
  IntColumn get revision => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}


class Places extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text().withDefault(const Constant('owner'))();
  TextColumn get name => text().withLength(min: 1, max: 200)();
  TextColumn get placeType => text().withDefault(const Constant('landmark'))();
  RealColumn get latitude => real().nullable()();
  RealColumn get longitude => real().nullable()();
  TextColumn get address => text().withDefault(const Constant(''))();
  TextColumn get cityRegion => text().withDefault(const Constant(''))();
  TextColumn get stateRegion => text().withDefault(const Constant(''))();
  TextColumn get country => text().withDefault(const Constant(''))();
  TextColumn get customLabel => text().withDefault(const Constant(''))();
  TextColumn get iconName => text().withDefault(const Constant(''))();
  TextColumn get colorHex => text().withDefault(const Constant(''))();
  RealColumn get radiusKm => real().withDefault(const Constant(1.0))();
  TextColumn get driveUrl => text().withDefault(const Constant(''))();
  TextColumn get linkedContactIdsJson => text().withDefault(const Constant('[]'))();
  TextColumn get linkedVersionIdsJson => text().withDefault(const Constant('[]'))();
  TextColumn get linkedQuestIdsJson => text().withDefault(const Constant('[]'))();
  TextColumn get notes => text().withDefault(const Constant(''))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}
