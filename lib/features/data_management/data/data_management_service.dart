import 'dart:convert';

import 'package:csv/csv.dart';
import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../../../core/events/activity_event_model.dart';
import '../../../core/events/activity_repository.dart';
import '../../../core/services/preferences_service.dart';
import '../../../core/services/timezone_service.dart';
import '../../people/data/people_repository.dart';
import '../../people/data/vcf_parser.dart';

enum DataModuleKey {
  finance('Finance (Accounts, Categories, Transactions, Budgets, Goals)'),
  habits('Habits & Completions'),
  tasks('To-Do Lists & Tasks'),
  journal('Journal Entries & Templates'),
  lifestyle('Food & Clothing Libraries + Logs'),
  focus('Focus & Pomodoro Sessions'),
  calendar('Calendar Events'),
  learnings('Learning Links & Notes'),
  people('People, Tags & Relationships'),
  activity('Activity Timeline Events'),
  preferences('App Preferences');

  const DataModuleKey(this.label);
  final String label;
}

enum ImportFormat {
  autoJson('JSON (A–Z Full / Selective)', 'json'),
  dayOne('DayOne (.json / .zip)', 'json'),
  jotsy('Jotsy (.json / .zip)', 'json'),
  ics('iCalendar (.ics)', 'ics'),
  vcf('vCard Contacts (.vcf)', 'vcf'),
  csv('CSV Table (.csv)', 'csv');

  const ImportFormat(this.label, this.ext);
  final String label;
  final String ext;
}

enum CsvImportTarget {
  finance('Finance Transactions'),
  habits('Habits'),
  tasks('To-Do Tasks'),
  calendar('Calendar Events'),
  learnings('Learning Links');

  const CsvImportTarget(this.label);
  final String label;
}

class ParsedImportBundle {
  ParsedImportBundle({
    required this.format,
    required this.rawJson,
    required this.counts,
    this.icsEvents = const [],
    this.vcfContacts = const [],
    this.csvRows = const [],
    this.csvTarget,
  });

  final ImportFormat format;
  final Map<String, dynamic> rawJson;
  final Map<DataModuleKey, int> counts;
  final List<Map<String, dynamic>> icsEvents;
  final List<ParsedVcfContact> vcfContacts;
  final List<List<dynamic>> csvRows;
  final CsvImportTarget? csvTarget;

  int get totalItems => counts.values.fold(0, (a, b) => a + b);
}

class ImportOutcome {
  const ImportOutcome({
    required this.importedCount,
    required this.skippedCount,
    required this.summary,
  });

  final int importedCount;
  final int skippedCount;
  final String summary;
}

class DataManagementService {
  DataManagementService({
    required this.db,
    required this.prefs,
    required this.activityRepo,
    required this.peopleRepo,
  });

  final AppDatabase db;
  final PreferencesService prefs;
  final ActivityRepository activityRepo;
  final PeopleRepository peopleRepo;
  static const _uuid = Uuid();

  Future<String> exportJson({
    required Set<DataModuleKey> modules,
    String? startDateKey,
    String? endDateKey,
  }) async {
    bool inRange(String dk) {
      if (startDateKey != null && dk.compareTo(startDateKey) < 0) return false;
      if (endDateKey != null && dk.compareTo(endDateKey) > 0) return false;
      return true;
    }

    final payload = <String, dynamic>{
      'app': 'MithPoint',
      'formatVersion': 1,
      'schemaVersion': db.schemaVersion,
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'modules': modules.map((m) => m.name).toList(),
    };

    if (modules.contains(DataModuleKey.finance)) {
      final accounts = await db.select(db.financialAccounts).get();
      final categories = await db.select(db.financeCategories).get();
      final goals = await db.select(db.savingsGoals).get();
      final budgets = await db.select(db.budgets).get();
      final txs = (await db.select(db.transactions).get())
          .where((t) => inRange(t.dateKey))
          .toList();
      payload['financialAccounts'] = accounts.map((e) => e.toJson()).toList();
      payload['financeCategories'] = categories.map((e) => e.toJson()).toList();
      payload['savingsGoals'] = goals.map((e) => e.toJson()).toList();
      payload['budgets'] = budgets.map((e) => e.toJson()).toList();
      payload['transactions'] = txs.map((e) => e.toJson()).toList();
    }

    if (modules.contains(DataModuleKey.habits)) {
      final habits = await db.select(db.habits).get();
      final comps = (await db.select(db.habitCompletions).get())
          .where((c) => inRange(c.dateKey))
          .toList();
      payload['habits'] = habits.map((e) => e.toJson()).toList();
      payload['habitCompletions'] = comps.map((e) => e.toJson()).toList();
    }

    if (modules.contains(DataModuleKey.tasks)) {
      final tasks = await db.select(db.tasks).get();
      payload['tasks'] = tasks.map((e) => e.toJson()).toList();
    }

    if (modules.contains(DataModuleKey.journal)) {
      final entries = (await db.select(db.journalEntries).get())
          .where((e) => inRange(e.dateKey))
          .toList();
      final templates = await db.select(db.journalTemplates).get();
      payload['journalEntries'] = entries.map((e) => e.toJson()).toList();
      payload['journalTemplates'] = templates.map((e) => e.toJson()).toList();
    }

    if (modules.contains(DataModuleKey.lifestyle)) {
      final foods = await db.select(db.foodPresets).get();
      final foodLogs = (await db.select(db.dailyFoodLogs).get())
          .where((l) => inRange(l.dateKey))
          .toList();
      final clothes = await db.select(db.clothingItems).get();
      final clothLogs = (await db.select(db.dailyClothingLogs).get())
          .where((l) => inRange(l.dateKey))
          .toList();
      payload['foodPresets'] = foods.map((e) => e.toJson()).toList();
      payload['dailyFoodLogs'] = foodLogs.map((e) => e.toJson()).toList();
      payload['clothingItems'] = clothes.map((e) => e.toJson()).toList();
      payload['dailyClothingLogs'] = clothLogs.map((e) => e.toJson()).toList();
    }

    if (modules.contains(DataModuleKey.focus)) {
      final sessions = (await db.select(db.focusSessions).get())
          .where((s) => inRange(s.dateKey))
          .toList();
      payload['focusSessions'] = sessions.map((e) => e.toJson()).toList();
    }

    if (modules.contains(DataModuleKey.calendar)) {
      final events = (await db.select(db.calendarEvents).get())
          .where((e) => inRange(e.dateKey))
          .toList();
      payload['calendarEvents'] = events.map((e) => e.toJson()).toList();
    }

    if (modules.contains(DataModuleKey.learnings)) {
      final resources = (await db.select(db.learningResources).get())
          .where((r) => inRange(r.dateKey))
          .toList();
      payload['learningResources'] = resources.map((e) => e.toJson()).toList();
    }

    if (modules.contains(DataModuleKey.people)) {
      final contacts = await db.select(db.contacts).get();
      final tags = await db.select(db.contactTags).get();
      final tagLinks = await db.select(db.contactTagLinks).get();
      final rels = await db.select(db.contactRelationships).get();
      final jLinks = (await db.select(db.journalContactLinks).get())
          .where((l) => inRange(l.dateKey))
          .toList();
      payload['contacts'] = contacts.map((e) => e.toJson()).toList();
      payload['contactTags'] = tags.map((e) => e.toJson()).toList();
      payload['contactTagLinks'] = tagLinks.map((e) => e.toJson()).toList();
      payload['contactRelationships'] = rels.map((e) => e.toJson()).toList();
      payload['journalContactLinks'] = jLinks.map((e) => e.toJson()).toList();
    }

    if (modules.contains(DataModuleKey.activity)) {
      final events = (await db.select(db.activityEvents).get())
          .where((e) => inRange(e.dateKey))
          .toList();
      payload['activityEvents'] = events.map((e) => e.toJson()).toList();
    }

    if (modules.contains(DataModuleKey.preferences)) {
      payload['preferences'] = prefs.exportForBackup();
    }

    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  String generateTemplate(
    ImportFormat format, {
    CsvImportTarget csvTarget = CsvImportTarget.finance,
  }) {
    final today = TimezoneService.instance.todayKey();
    if (format == ImportFormat.ics) {
      return '''BEGIN:VCALENDAR
VERSION:2.0
PRODID:-//MithPoint//Template//EN
BEGIN:VEVENT
UID:sample-event-1@mithpoint
SUMMARY:Team Standup
LOCATION:Office / Online
DESCRIPTION:Daily sync
DTSTART:${today.replaceAll('-', '')}T093000Z
DTEND:${today.replaceAll('-', '')}T100000Z
END:VEVENT
END:VCALENDAR''';
    }
    if (format == ImportFormat.vcf) {
      return '''BEGIN:VCARD
VERSION:3.0
FN:Rahul Sharma
TEL:+919876543210
EMAIL:rahul@example.com
ORG:MithPoint
TITLE:Engineer
CATEGORIES:Friends,College
NOTE:Sample contact template
END:VCARD''';
    }
    if (format == ImportFormat.dayOne) {
      return const JsonEncoder.withIndent('  ').convert({
        'entries': [
          {
            'creationDate': '${today}T20:30:00Z',
            'text': 'Sample DayOne journal entry.',
            'tags': ['reflection', 'daily'],
            'location': {
              'localityName': 'Bengaluru',
              'latitude': 12.9716,
              'longitude': 77.5946,
            },
            'weather': {
              'conditionsDescription': 'Clear',
              'temperatureCelsius': 24,
            },
          }
        ]
      });
    }
    if (format == ImportFormat.jotsy) {
      return const JsonEncoder.withIndent('  ').convert({
        'entries': [
          {
            'date': today,
            'content': 'Sample Jotsy journal entry.',
            'mood': 8,
            'energy': 7,
            'tags': ['daily'],
          }
        ]
      });
    }
    if (format == ImportFormat.csv) {
      return switch (csvTarget) {
        CsvImportTarget.finance =>
          'title,amount,type,date\nLunch,150,expense,$today\nSalary,50000,income,$today',
        CsvImportTarget.habits =>
          'name,category\nMorning Walk,Health\nRead 20 mins,Learning',
        CsvImportTarget.tasks =>
          'title,category\nReview notes,Study\nBuy groceries,Personal',
        CsvImportTarget.calendar =>
          'title,date\nProject Review,$today',
        CsvImportTarget.learnings =>
          'url,title,notes,date\nhttps://youtu.be/dQw4w9WgXcQ,DSA Tutorial,Key takeaways,$today',
      };
    }
    return const JsonEncoder.withIndent('  ').convert({
      'app': 'MithPoint',
      'formatVersion': 1,
      'financialAccounts': [],
      'financeCategories': [],
      'transactions': [],
      'habits': [],
      'habitCompletions': [],
      'tasks': [],
      'journalEntries': [
        {
          'id': 'sample-journal-1',
          'dateKey': today,
          'title': 'Daily Log - $today',
          'contentMarkdown': 'Sample journal paragraph',
          'mood': 8,
          'energy': 7,
        }
      ],
      'focusSessions': [],
      'calendarEvents': [],
      'learningResources': [],
      'contacts': [],
    });
  }

  ParsedImportBundle parseInput({
    required String content,
    required ImportFormat format,
    CsvImportTarget csvTarget = CsvImportTarget.finance,
  }) {
    if (format == ImportFormat.ics) {
      final events = _parseIcs(content);
      return ParsedImportBundle(
        format: ImportFormat.ics,
        rawJson: const {},
        counts: {DataModuleKey.calendar: events.length},
        icsEvents: events,
      );
    }

    if (format == ImportFormat.vcf) {
      final contacts = VcfParser.parse(content);
      return ParsedImportBundle(
        format: ImportFormat.vcf,
        rawJson: const {},
        counts: {DataModuleKey.people: contacts.length},
        vcfContacts: contacts,
      );
    }

    if (format == ImportFormat.csv) {
      final rows = const CsvToListConverter(eol: '\n').convert(
        content.replaceAll('\r\n', '\n'),
      );
      final dataRows = rows.length > 1 ? rows.sublist(1) : const <List<dynamic>>[];
      final key = switch (csvTarget) {
        CsvImportTarget.finance => DataModuleKey.finance,
        CsvImportTarget.habits => DataModuleKey.habits,
        CsvImportTarget.tasks => DataModuleKey.tasks,
        CsvImportTarget.calendar => DataModuleKey.calendar,
        CsvImportTarget.learnings => DataModuleKey.learnings,
      };
      return ParsedImportBundle(
        format: ImportFormat.csv,
        rawJson: const {},
        counts: {key: dataRows.length},
        csvRows: dataRows,
        csvTarget: csvTarget,
      );
    }

    // JSON A-to-Z, DayOne, or Jotsy
    final decoded = jsonDecode(content);
    if (decoded is! Map<String, dynamic> && decoded is! List) {
      throw const FormatException('Invalid JSON backup structure.');
    }

    if (format == ImportFormat.dayOne || format == ImportFormat.jotsy) {
      final list = decoded is List
          ? decoded
          : (decoded['entries'] as List? ??
              decoded['notes'] as List? ??
              decoded['journalEntries'] as List? ??
              const []);
      return ParsedImportBundle(
        format: format,
        rawJson: {'entries': list},
        counts: {DataModuleKey.journal: list.length},
      );
    }

    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Invalid MithPoint JSON backup structure.');
    }
    int len(String k) => (decoded[k] is List) ? (decoded[k] as List).length : 0;

    final counts = <DataModuleKey, int>{};
    final finCount = len('financialAccounts') +
        len('financeCategories') +
        len('transactions') +
        len('budgets') +
        len('savingsGoals');
    if (finCount > 0) counts[DataModuleKey.finance] = finCount;

    final habCount = len('habits') + len('habitCompletions');
    if (habCount > 0) counts[DataModuleKey.habits] = habCount;

    if (len('tasks') > 0) counts[DataModuleKey.tasks] = len('tasks');

    final jCount = len('journalEntries') + len('journalTemplates');
    if (jCount > 0) counts[DataModuleKey.journal] = jCount;

    final lCount = len('foodPresets') +
        len('dailyFoodLogs') +
        len('clothingItems') +
        len('dailyClothingLogs');
    if (lCount > 0) counts[DataModuleKey.lifestyle] = lCount;

    if (len('focusSessions') > 0) {
      counts[DataModuleKey.focus] = len('focusSessions');
    }
    if (len('calendarEvents') > 0) {
      counts[DataModuleKey.calendar] = len('calendarEvents');
    }
    if (len('learningResources') > 0) {
      counts[DataModuleKey.learnings] = len('learningResources');
    }

    final pCount = len('contacts') +
        len('contactTags') +
        len('contactTagLinks') +
        len('contactRelationships') +
        len('journalContactLinks');
    if (pCount > 0) counts[DataModuleKey.people] = pCount;

    if (len('activityEvents') > 0) {
      counts[DataModuleKey.activity] = len('activityEvents');
    }
    if (decoded['preferences'] is Map) {
      counts[DataModuleKey.preferences] = 1;
    }

    return ParsedImportBundle(
      format: ImportFormat.autoJson,
      rawJson: decoded,
      counts: counts,
    );
  }

  Future<ImportOutcome> executeImport({
    required ParsedImportBundle bundle,
    required Set<DataModuleKey> selectedModules,
    required bool overwriteExisting,
  }) async {
    var imported = 0;
    var skipped = 0;

    if (bundle.format == ImportFormat.vcf) {
      final preview = await peopleRepo.buildVcfPreview(bundle.vcfContacts);
      final count = await peopleRepo.applyVcfImport(preview);
      return ImportOutcome(
        importedCount: count,
        skippedCount: bundle.vcfContacts.length - count,
        summary: 'Imported $count contacts from vCard.',
      );
    }

    if (bundle.format == ImportFormat.ics) {
      final tz = TimezoneService.instance;
      await db.transaction(() async {
        for (final ev in bundle.icsEvents) {
          final id = (ev['uid'] as String?) ?? _uuid.v4();
          final existing = await (db.select(db.calendarEvents)
                ..where((c) => c.id.equals(id)))
              .getSingleOrNull();
          if (existing != null && !overwriteExisting) {
            skipped++;
            continue;
          }
          final start = ev['start'] as DateTime;
          final end = ev['end'] as DateTime;
          final dk = tz.dateKeyFor(tz.toLocal(start));
          final title = (ev['summary'] as String?) ?? 'Calendar Event';
          await db.into(db.calendarEvents).insertOnConflictUpdate(
                CalendarEventsCompanion.insert(
                  id: id,
                  googleEventId: Value('ics_$id'),
                  calendarId: const Value('ics_import'),
                  title: title,
                  description: Value((ev['description'] as String?) ?? ''),
                  location: Value((ev['location'] as String?) ?? ''),
                  startTime: start.toUtc(),
                  endTime: end.toUtc(),
                  dateKey: dk,
                  isAllDay: Value((ev['allDay'] as bool?) ?? false),
                  syncedAt: DateTime.now().toUtc(),
                ),
              );
          await activityRepo.recordEvent(
            type: ActivityEventType.calendarEvent,
            occurredAt: start.toUtc(),
            dateKey: dk,
            referenceId: id,
            metadata: {'title': title},
          );
          imported++;
        }
      });
      return ImportOutcome(
        importedCount: imported,
        skippedCount: skipped,
        summary: 'Imported $imported calendar events ($skipped skipped).',
      );
    }

    if (bundle.format == ImportFormat.csv) {
      return _importCsv(bundle, overwriteExisting);
    }

    if (bundle.format == ImportFormat.dayOne ||
        bundle.format == ImportFormat.jotsy) {
      return _importDayOneOrJotsy(bundle, overwriteExisting);
    }

    // JSON A-to-Z import
    final j = bundle.rawJson;
    final mode = overwriteExisting ? InsertMode.insertOrReplace : InsertMode.insertOrIgnore;

    Future<void> importList<T extends Insertable<dynamic>>(
      String key,
      TableInfo<Table, dynamic> table,
      T Function(Map<String, dynamic>) fromJson,
    ) async {
      final list = j[key];
      if (list is! List) return;
      for (final item in list) {
        if (item is! Map<String, dynamic>) continue;
        try {
          await db.into(table).insert(fromJson(item), mode: mode);
          imported++;
        } catch (_) {
          skipped++;
        }
      }
    }

    await db.transaction(() async {
      if (selectedModules.contains(DataModuleKey.people)) {
        await importList('contacts', db.contacts, (m) => Contact.fromJson(m));
        await importList('contactTags', db.contactTags, (m) => ContactTag.fromJson(m));
        await importList('contactTagLinks', db.contactTagLinks, (m) => ContactTagLink.fromJson(m));
        await importList('contactRelationships', db.contactRelationships,
            (m) => ContactRelationship.fromJson(m));
      }

      if (selectedModules.contains(DataModuleKey.finance)) {
        await importList('financialAccounts', db.financialAccounts,
            (m) => FinancialAccount.fromJson(m));
        await importList('financeCategories', db.financeCategories,
            (m) => FinanceCategory.fromJson(m));
        await importList(
            'savingsGoals', db.savingsGoals, (m) => SavingsGoal.fromJson(m));
        await importList('budgets', db.budgets, (m) => Budget.fromJson(m));
        await importList(
            'transactions', db.transactions, (m) => Transaction.fromJson(m));
      }

      if (selectedModules.contains(DataModuleKey.habits)) {
        await importList('habits', db.habits, (m) => Habit.fromJson(m));
        await importList('habitCompletions', db.habitCompletions,
            (m) => HabitCompletion.fromJson(m));
      }

      if (selectedModules.contains(DataModuleKey.tasks)) {
        await importList('tasks', db.tasks, (m) => Task.fromJson(m));
      }

      if (selectedModules.contains(DataModuleKey.journal)) {
        await importList('journalTemplates', db.journalTemplates,
            (m) => JournalTemplate.fromJson(m));
        await importList('journalEntries', db.journalEntries,
            (m) => JournalEntry.fromJson(m));
      }

      if (selectedModules.contains(DataModuleKey.people)) {
        await importList('journalContactLinks', db.journalContactLinks,
            (m) => JournalContactLink.fromJson(m));
      }

      if (selectedModules.contains(DataModuleKey.lifestyle)) {
        await importList(
            'foodPresets', db.foodPresets, (m) => FoodPreset.fromJson(m));
        await importList(
            'dailyFoodLogs', db.dailyFoodLogs, (m) => DailyFoodLog.fromJson(m));
        await importList(
            'clothingItems', db.clothingItems, (m) => ClothingItem.fromJson(m));
        await importList('dailyClothingLogs', db.dailyClothingLogs,
            (m) => DailyClothingLog.fromJson(m));
      }

      if (selectedModules.contains(DataModuleKey.focus)) {
        await importList(
            'focusSessions', db.focusSessions, (m) => FocusSession.fromJson(m));
      }

      if (selectedModules.contains(DataModuleKey.calendar)) {
        await importList('calendarEvents', db.calendarEvents,
            (m) => CalendarEvent.fromJson(m));
      }

      if (selectedModules.contains(DataModuleKey.learnings)) {
        await importList('learningResources', db.learningResources,
            (m) => LearningResource.fromJson(m));
      }

      if (selectedModules.contains(DataModuleKey.activity)) {
        await importList('activityEvents', db.activityEvents,
            (m) => ActivityEvent.fromJson(m));
      }
    });

    if (selectedModules.contains(DataModuleKey.preferences) &&
        j['preferences'] is Map) {
      await prefs.importFromBackup(jsonEncode(j['preferences']));
      imported++;
    }

    return ImportOutcome(
      importedCount: imported,
      skippedCount: skipped,
      summary: 'Imported $imported records ($skipped skipped).',
    );
  }

  Future<ImportOutcome> _importCsv(
    ParsedImportBundle bundle,
    bool overwriteExisting,
  ) async {
    var imported = 0;
    var skipped = 0;
    final tz = TimezoneService.instance;
    final target = bundle.csvTarget ?? CsvImportTarget.finance;

    await db.transaction(() async {
      if (target == CsvImportTarget.finance) {
        final accounts = await db.select(db.financialAccounts).get();
        final defaultAccId = accounts.isNotEmpty ? accounts.first.id : 'acc_cash';
        for (final row in bundle.csvRows) {
          if (row.length < 3) {
            skipped++;
            continue;
          }
          final title = row[0].toString().trim();
          final amountDouble = double.tryParse(row[1].toString().trim());
          if (title.isEmpty || amountDouble == null) {
            skipped++;
            continue;
          }
          final type = row.length > 2 ? row[2].toString().trim().toLowerCase() : 'expense';
          final dk = row.length > 3 && row[3].toString().trim().length == 10
              ? row[3].toString().trim()
              : tz.todayKey();
          final id = _uuid.v4();
          final dt = tz.parseDateKey(dk);
          await db.into(db.transactions).insert(
                TransactionsCompanion.insert(
                  id: id,
                  accountId: defaultAccId,
                  amountMinor: (amountDouble * 100).round().abs(),
                  type: (type == 'income' || type == 'transfer') ? type : 'expense',
                  title: title,
                  occurredAt: dt.toUtc(),
                  dateKey: dk,
                  createdAt: DateTime.now().toUtc(),
                  updatedAt: DateTime.now().toUtc(),
                ),
              );
          imported++;
        }
      } else if (target == CsvImportTarget.habits) {
        for (final row in bundle.csvRows) {
          final name = row.isNotEmpty ? row[0].toString().trim() : '';
          if (name.isEmpty) {
            skipped++;
            continue;
          }
          final category = row.length > 1 ? row[1].toString().trim() : 'General';
          final now = DateTime.now().toUtc();
          await db.into(db.habits).insert(
                HabitsCompanion.insert(
                  id: _uuid.v4(),
                  name: name,
                  categoryName: Value(category.isEmpty ? 'General' : category),
                  createdAt: now,
                  updatedAt: now,
                ),
              );
          imported++;
        }
      } else if (target == CsvImportTarget.tasks) {
        for (final row in bundle.csvRows) {
          final title = row.isNotEmpty ? row[0].toString().trim() : '';
          if (title.isEmpty) {
            skipped++;
            continue;
          }
          final cat = row.length > 1 ? row[1].toString().trim() : 'Personal';
          final now = DateTime.now().toUtc();
          await db.into(db.tasks).insert(
                TasksCompanion.insert(
                  id: _uuid.v4(),
                  title: title,
                  categoryName: Value(cat.isEmpty ? 'Personal' : cat),
                  createdAt: now,
                  updatedAt: now,
                ),
              );
          imported++;
        }
      } else if (target == CsvImportTarget.calendar) {
        for (final row in bundle.csvRows) {
          if (row.length < 2) {
            skipped++;
            continue;
          }
          final title = row[0].toString().trim();
          final dk = row[1].toString().trim();
          if (title.isEmpty || dk.length != 10) {
            skipped++;
            continue;
          }
          final start = tz.parseDateKey(dk);
          final evId = _uuid.v4();
          await db.into(db.calendarEvents).insert(
                CalendarEventsCompanion.insert(
                  id: evId,
                  googleEventId: Value('csv_$evId'),
                  title: title,
                  startTime: start.toUtc(),
                  endTime: start.add(const Duration(hours: 1)).toUtc(),
                  dateKey: dk,
                  syncedAt: DateTime.now().toUtc(),
                ),
              );
          imported++;
        }
      } else if (target == CsvImportTarget.learnings) {
        for (final row in bundle.csvRows) {
          if (row.length < 2) {
            skipped++;
            continue;
          }
          final url = row[0].toString().trim();
          final title = row[1].toString().trim();
          if (url.isEmpty) {
            skipped++;
            continue;
          }
          final notes = row.length > 2 ? row[2].toString().trim() : '';
          final dk = row.length > 3 && row[3].toString().trim().length == 10
              ? row[3].toString().trim()
              : tz.todayKey();
          final now = DateTime.now().toUtc();
          await db.into(db.learningResources).insert(
                LearningResourcesCompanion.insert(
                  id: _uuid.v4(),
                  url: url,
                  normalizedUrl: url.toLowerCase(),
                  title: Value(title.isEmpty ? url : title),
                  notes: Value(notes),
                  dateKey: dk,
                  createdAt: now,
                  updatedAt: now,
                ),
              );
          imported++;
        }
      }
    });

    return ImportOutcome(
      importedCount: imported,
      skippedCount: skipped,
      summary: 'Imported $imported ${target.label} rows ($skipped skipped).',
    );
  }

  List<Map<String, dynamic>> _parseIcs(String content) {
    final unfolded = content.replaceAll('\r\n ', '').replaceAll('\r\n\t', '');
    final lines = unfolded.split(RegExp(r'\r?\n'));
    final events = <Map<String, dynamic>>[];
    Map<String, dynamic>? cur;

    for (final raw in lines) {
      final line = raw.trim();
      if (line == 'BEGIN:VEVENT') {
        cur = <String, dynamic>{};
      } else if (line == 'END:VEVENT') {
        if (cur != null && cur['start'] is DateTime) {
          cur['end'] ??= (cur['start'] as DateTime).add(const Duration(hours: 1));
          events.add(cur);
        }
        cur = null;
      } else if (cur != null) {
        final idx = line.indexOf(':');
        if (idx <= 0) continue;
        final keyPart = line.substring(0, idx).split(';').first.toUpperCase();
        final val = line.substring(idx + 1);
        if (keyPart == 'UID') cur['uid'] = val;
        if (keyPart == 'SUMMARY') cur['summary'] = val;
        if (keyPart == 'LOCATION') cur['location'] = val;
        if (keyPart == 'DESCRIPTION') cur['description'] = val.replaceAll('\\n', '\n');
        if (keyPart == 'DTSTART') {
          final parsed = _parseIcsDate(val);
          if (parsed != null) {
            cur['start'] = parsed.$1;
            cur['allDay'] = parsed.$2;
          }
        }
        if (keyPart == 'DTEND') {
          final parsed = _parseIcsDate(val);
          if (parsed != null) {
            cur['end'] = parsed.$1;
          }
        }
      }
    }
    return events;
  }

  (DateTime, bool)? _parseIcsDate(String raw) {
    final clean = raw.trim();
    if (clean.length == 8 && int.tryParse(clean) != null) {
      final y = int.parse(clean.substring(0, 4));
      final m = int.parse(clean.substring(4, 6));
      final d = int.parse(clean.substring(6, 8));
      return (DateTime(y, m, d), true);
    }
    final match = RegExp(r'^(\d{4})(\d{2})(\d{2})T(\d{2})(\d{2})(\d{2})(Z?)$')
        .firstMatch(clean);
    if (match != null) {
      final y = int.parse(match.group(1)!);
      final m = int.parse(match.group(2)!);
      final d = int.parse(match.group(3)!);
      final h = int.parse(match.group(4)!);
      final min = int.parse(match.group(5)!);
      final s = int.parse(match.group(6)!);
      final isUtc = match.group(7) == 'Z';
      return (
        isUtc ? DateTime.utc(y, m, d, h, min, s) : DateTime(y, m, d, h, min, s),
        false
      );
    }
    return null;
  }

  Future<ImportOutcome> _importDayOneOrJotsy(
    ParsedImportBundle bundle,
    bool overwriteExisting,
  ) async {
    final entries = bundle.rawJson['entries'] as List? ?? const [];
    final tz = TimezoneService.instance;
    var imported = 0;
    var skipped = 0;

    await db.transaction(() async {
      for (final raw in entries) {
        if (raw is! Map) {
          skipped++;
          continue;
        }
        final m = Map<String, dynamic>.from(raw);
        final text = (m['text'] ?? m['content'] ?? m['contentMarkdown'] ?? '')
            .toString()
            .trim();
        final dateRaw =
            (m['creationDate'] ?? m['date'] ?? m['dateKey'] ?? m['createdAt'] ?? '')
                .toString()
                .trim();

        String dk;
        if (dateRaw.length >= 10 && RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(dateRaw)) {
          dk = dateRaw.substring(0, 10);
        } else {
          final parsedDt = DateTime.tryParse(dateRaw);
          dk = parsedDt != null
              ? tz.dateKeyFor(tz.toLocal(parsedDt))
              : tz.todayKey();
        }

        final existing = await (db.select(db.journalEntries)
              ..where((e) => e.dateKey.equals(dk)))
            .getSingleOrNull();
        if (existing != null && !overwriteExisting) {
          skipped++;
          continue;
        }

        final tags = (m['tags'] is List)
            ? (m['tags'] as List).map((e) => e.toString()).toList()
            : const <String>[];
        final mood = (m['mood'] is num) ? (m['mood'] as num).toInt() : null;
        final energy = (m['energy'] is num) ? (m['energy'] as num).toInt() : null;

        var locName = '';
        double? lat;
        double? lon;
        if (m['location'] is Map) {
          final loc = Map<String, dynamic>.from(m['location'] as Map);
          locName = (loc['localityName'] ?? loc['placeName'] ?? loc['name'] ?? '')
              .toString();
          lat = (loc['latitude'] as num?)?.toDouble();
          lon = (loc['longitude'] as num?)?.toDouble();
        }

        var weather = '';
        if (m['weather'] is Map) {
          final w = Map<String, dynamic>.from(m['weather'] as Map);
          final desc = (w['conditionsDescription'] ?? '').toString();
          final temp = (w['temperatureCelsius'] as num?)?.round();
          if (temp != null && desc.isNotEmpty) {
            weather = '$temp°C • $desc';
          } else if (desc.isNotEmpty) {
            weather = desc;
          }
        }

        final now = DateTime.now().toUtc();
        final entryId = existing?.id ?? _uuid.v4();
        if (existing == null) {
          await db.into(db.journalEntries).insert(
                JournalEntriesCompanion.insert(
                  id: entryId,
                  dateKey: dk,
                  title: Value('Daily Log - $dk'),
                  contentMarkdown: Value(text),
                  tagsJson: Value(jsonEncode(tags)),
                  mood: Value(mood),
                  energy: Value(energy),
                  locationName: Value(locName),
                  weatherSummary: Value(weather),
                  latitude: Value(lat),
                  longitude: Value(lon),
                  createdAt: now,
                  updatedAt: now,
                ),
              );
        } else {
          final mergedText = existing.contentMarkdown.trim().isEmpty
              ? text
              : '${existing.contentMarkdown.trim()}\n\n$text';
          await (db.update(db.journalEntries)
                ..where((e) => e.id.equals(existing.id)))
              .write(
            JournalEntriesCompanion(
              contentMarkdown: Value(mergedText),
              mood: mood != null ? Value(mood) : const Value.absent(),
              energy: energy != null ? Value(energy) : const Value.absent(),
              locationName:
                  locName.isNotEmpty ? Value(locName) : const Value.absent(),
              weatherSummary:
                  weather.isNotEmpty ? Value(weather) : const Value.absent(),
              updatedAt: Value(now),
            ),
          );
        }
        await activityRepo.recordEvent(
          type: ActivityEventType.journalCreated,
          occurredAt: now,
          dateKey: dk,
          referenceId: entryId,
          metadata: {'dateKey': dk},
        );
        imported++;
      }
    });

    final appLabel = bundle.format == ImportFormat.dayOne ? 'DayOne' : 'Jotsy';
    return ImportOutcome(
      importedCount: imported,
      skippedCount: skipped,
      summary: 'Imported $imported $appLabel entries ($skipped skipped).',
    );
  }
}
