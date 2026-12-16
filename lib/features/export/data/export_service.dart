import 'package:csv/csv.dart';

import '../../../core/database/app_database.dart';
import '../../../core/services/timezone_service.dart';
import '../../habits/data/habits_repository.dart';
import '../../journal/data/journal_repository.dart';
import '../../lifestyle/data/lifestyle_repository.dart';

enum ExportRangePreset {
  singleDay('Single Day'),
  currentWeek('Current Week'),
  previousWeek('Previous Week'),
  currentMonth('Current Month'),
  previousMonth('Previous Month'),
  custom('Custom Range');

  const ExportRangePreset(this.label);
  final String label;
}

enum ExportFormat {
  markdown('Markdown (.md)', 'md'),
  plainText('Plain Text (.txt)', 'txt'),
  csv('CSV (.csv)', 'csv');

  const ExportFormat(this.label, this.extension);
  final String label;
  final String extension;
}

enum ExportSection {
  today('Today Paragraph'),
  highlights('Highlights'),
  learnings('Learnings'),
  food('Food'),
  water('Water'),
  wakeUp('Wake-up Time'),
  sleep('Sleep Time'),
  clothing('Clothing'),
  mood('Mood'),
  energy('Energy'),
  habits('Habits'),
  finance('Finance'),
  focus('Focus'),
  calendar('Calendar');

  const ExportSection(this.label);
  final String label;
}

class ExportCentreService {
  ExportCentreService({
    required this.db,
    required this.journalRepo,
    required this.habitsRepo,
    required this.lifestyleRepo,
  });

  final AppDatabase db;
  final JournalRepository journalRepo;
  final HabitsRepository habitsRepo;
  final LifestyleRepository lifestyleRepo;

  Future<String> generateExport({
    required DateTime startDate,
    required DateTime endDate,
    required Set<ExportSection> sections,
    required ExportFormat format,
    bool includeEmptySections = false,
  }) async {
    final tz = TimezoneService.instance;
    final dateKeys = <String>[];
    var cursor = DateTime(startDate.year, startDate.month, startDate.day);
    final last = DateTime(endDate.year, endDate.month, endDate.day);
    while (!cursor.isAfter(last)) {
      dateKeys.add(tz.dateKeyFor(cursor));
      cursor = cursor.add(const Duration(days: 1));
    }

    if (format == ExportFormat.csv) {
      return _generateCsv(dateKeys, sections);
    }

    final isMd = format == ExportFormat.markdown;
    final buf = StringBuffer();
    if (isMd) {
      buf.writeln(
          '# MithPoint Export (${dateKeys.first} to ${dateKeys.last})\n');
    } else {
      buf.writeln(
          'MITHPOINT EXPORT (${dateKeys.first} to ${dateKeys.last})\n========================================\n');
    }

    final allHabits = await db.select(db.habits).get();
    final allHabitComps = await db.select(db.habitCompletions).get();
    final allCats = {
      for (final c in await db.select(db.financeCategories).get()) c.id: c.name
    };

    for (final dk in dateKeys) {
      final dayBuf = StringBuffer();
      final entry = await journalRepo.getDailyEntry(dk);
      final foodLogs = sections.contains(ExportSection.food)
          ? await lifestyleRepo.getFoodLogsForDate(dk)
          : const <DailyFoodLog>[];
      final water = sections.contains(ExportSection.water)
          ? await habitsRepo.getWaterStatus(dk)
          : null;
      final clothes = sections.contains(ExportSection.clothing)
          ? await lifestyleRepo.getWornClothingForDate(dk)
          : const <ClothingItem>[];
      final txs = sections.contains(ExportSection.finance)
          ? await (db.select(db.transactions)
                ..where((t) => t.dateKey.equals(dk)))
              .get()
          : const <Transaction>[];
      final focusSessions = sections.contains(ExportSection.focus)
          ? await (db.select(db.focusSessions)
                ..where((s) => s.dateKey.equals(dk)))
              .get()
          : const <FocusSession>[];
      final calEvents = sections.contains(ExportSection.calendar)
          ? await (db.select(db.calendarEvents)
                ..where((c) => c.dateKey.equals(dk)))
              .get()
          : const <CalendarEvent>[];

      void addHeading(String title) {
        dayBuf.writeln(isMd ? '### $title' : '$title:');
      }

      if (sections.contains(ExportSection.today)) {
        final text = entry?.contentMarkdown.trim() ?? '';
        if (text.isNotEmpty || includeEmptySections) {
          addHeading('Today');
          dayBuf.writeln(text.isEmpty ? '(none)' : text);
          dayBuf.writeln();
        }
      }

      if (sections.contains(ExportSection.highlights)) {
        final list = entry != null
            ? JournalRepository.decodeStringList(entry.highlightsJson)
            : const <String>[];
        if (list.isNotEmpty || includeEmptySections) {
          addHeading('Highlights');
          if (list.isEmpty) {
            dayBuf.writeln('- (none)');
          } else {
            for (final h in list) {
              dayBuf.writeln('- $h');
            }
          }
          dayBuf.writeln();
        }
      }

      if (sections.contains(ExportSection.learnings)) {
        final list = entry != null
            ? JournalRepository.decodeStringList(entry.learningsJson)
            : const <String>[];
        if (list.isNotEmpty || includeEmptySections) {
          addHeading('Learnings');
          if (list.isEmpty) {
            dayBuf.writeln('- (none)');
          } else {
            for (final l in list) {
              dayBuf.writeln('- $l');
            }
          }
          dayBuf.writeln();
        }
      }

      if (sections.contains(ExportSection.mood) &&
          (entry?.mood != null || includeEmptySections)) {
        addHeading('Mood');
        dayBuf.writeln(entry?.mood != null ? '${entry!.mood}/10' : 'Not set');
        dayBuf.writeln();
      }

      if (sections.contains(ExportSection.energy) &&
          (entry?.energy != null || includeEmptySections)) {
        addHeading('Energy');
        dayBuf.writeln(
            entry?.energy != null ? '${entry!.energy}/10' : 'Not set');
        dayBuf.writeln();
      }

      if (sections.contains(ExportSection.wakeUp) &&
          (entry?.wakeUpTimeMinutes != null || includeEmptySections)) {
        addHeading('Wake-up Time');
        dayBuf.writeln(
            JournalRepository.formatMinutesOfDay(entry?.wakeUpTimeMinutes));
        dayBuf.writeln();
      }

      if (sections.contains(ExportSection.sleep) &&
          (entry?.sleepTimeMinutes != null || includeEmptySections)) {
        addHeading('Sleep Time');
        dayBuf.writeln(
            JournalRepository.formatMinutesOfDay(entry?.sleepTimeMinutes));
        dayBuf.writeln();
      }

      if (sections.contains(ExportSection.water) &&
          (water != null && (water.consumedMl > 0 || includeEmptySections))) {
        addHeading('Water');
        dayBuf.writeln('${water.consumedMl} / ${water.targetMl} ml');
        dayBuf.writeln();
      }

      if (sections.contains(ExportSection.food) &&
          (foodLogs.isNotEmpty || includeEmptySections)) {
        addHeading('Food');
        if (foodLogs.isEmpty) {
          dayBuf.writeln('- (none)');
        } else {
          for (final meal in ['breakfast', 'lunch', 'dinner', 'snacks']) {
            final items = foodLogs.where((f) => f.mealCategory == meal).toList();
            if (items.isNotEmpty) {
              final names = items
                  .map((i) => i.quantityNote.isNotEmpty
                      ? '${i.foodName} (${i.quantityNote})'
                      : i.foodName)
                  .join(', ');
              dayBuf.writeln('- ${meal[0].toUpperCase()}${meal.substring(1)}: $names');
            }
          }
        }
        dayBuf.writeln();
      }

      if (sections.contains(ExportSection.clothing) &&
          (clothes.isNotEmpty || includeEmptySections)) {
        addHeading('Clothing');
        if (clothes.isEmpty) {
          dayBuf.writeln('- (none)');
        } else {
          for (final c in clothes) {
            dayBuf.writeln('- [${c.collection.toUpperCase()}] ${c.name}');
          }
        }
        dayBuf.writeln();
      }

      if (sections.contains(ExportSection.habits)) {
        final compsForDay = {
          for (final c in allHabitComps.where((c) => c.dateKey == dk))
            c.habitId: c.progressValue
        };
        final activeHabits = allHabits.where((h) => !h.isArchived).toList();
        if ((compsForDay.isNotEmpty || includeEmptySections) &&
            activeHabits.isNotEmpty) {
          addHeading('Habits');
          for (final h in activeHabits) {
            final prog = compsForDay[h.id] ?? 0;
            final done = prog >= h.targetValue;
            if (h.habitType == 'measurable') {
              dayBuf.writeln(
                  '- [${done ? 'x' : ' '}] ${h.name}: $prog / ${h.targetValue} ${h.unit}');
            } else {
              dayBuf.writeln('- [${done ? 'x' : ' '}] ${h.name}');
            }
          }
          dayBuf.writeln();
        }
      }

      if (sections.contains(ExportSection.finance) &&
          (txs.isNotEmpty || includeEmptySections)) {
        addHeading('Finance');
        if (txs.isEmpty) {
          dayBuf.writeln('- (none)');
        } else {
          if (isMd) {
            dayBuf.writeln('| Type | Title | Category | Amount |');
            dayBuf.writeln('| :--- | :--- | :--- | ---: |');
            for (final t in txs) {
              dayBuf.writeln(
                  '| ${t.type} | ${t.title} | ${allCats[t.categoryId] ?? '-'} | ₹${(t.amountMinor / 100).toStringAsFixed(0)} |');
            }
          } else {
            for (final t in txs) {
              dayBuf.writeln(
                  '- [${t.type.toUpperCase()}] ${t.title}: ₹${(t.amountMinor / 100).toStringAsFixed(0)} (${allCats[t.categoryId] ?? '-'})');
            }
          }
        }
        dayBuf.writeln();
      }

      if (sections.contains(ExportSection.focus) &&
          (focusSessions.isNotEmpty || includeEmptySections)) {
        addHeading('Focus');
        final totalMins = focusSessions.fold<int>(
                0, (s, e) => s + e.actualDurationSeconds) ~/
            60;
        dayBuf.writeln('Total: ${totalMins}m (${focusSessions.length} sessions)');
        for (final s in focusSessions) {
          dayBuf.writeln(
              '- ${s.label} (${(s.actualDurationSeconds / 60).round()}m, ${s.sessionType})');
        }
        dayBuf.writeln();
      }

      if (sections.contains(ExportSection.calendar) &&
          (calEvents.isNotEmpty || includeEmptySections)) {
        addHeading('Calendar');
        for (final c in calEvents) {
          dayBuf.writeln('- ${c.title}${c.location.isNotEmpty ? ' @ ${c.location}' : ''}');
        }
        dayBuf.writeln();
      }

      if (dayBuf.isNotEmpty) {
        buf.writeln(isMd ? '## $dk\n' : '--- $dk ---\n');
        buf.write(dayBuf.toString());
      }
    }

    return buf.toString();
  }

  Future<String> _generateCsv(
    List<String> dateKeys,
    Set<ExportSection> sections,
  ) async {
    final rows = <List<dynamic>>[];
    rows.add([
      'date',
      if (sections.contains(ExportSection.mood)) 'mood',
      if (sections.contains(ExportSection.energy)) 'energy',
      if (sections.contains(ExportSection.water)) 'water_ml',
      if (sections.contains(ExportSection.wakeUp)) 'wake_up',
      if (sections.contains(ExportSection.sleep)) 'sleep',
      if (sections.contains(ExportSection.today)) 'today',
      if (sections.contains(ExportSection.highlights)) 'highlights',
      if (sections.contains(ExportSection.learnings)) 'learnings',
      if (sections.contains(ExportSection.food)) 'food',
      if (sections.contains(ExportSection.clothing)) 'clothing',
      if (sections.contains(ExportSection.finance)) 'finance_expense_inr',
      if (sections.contains(ExportSection.focus)) 'focus_minutes',
    ]);

    for (final dk in dateKeys) {
      final entry = await journalRepo.getDailyEntry(dk);
      final water = sections.contains(ExportSection.water)
          ? await habitsRepo.getWaterStatus(dk)
          : null;
      final foods = sections.contains(ExportSection.food)
          ? await lifestyleRepo.getFoodLogsForDate(dk)
          : const <DailyFoodLog>[];
      final clothes = sections.contains(ExportSection.clothing)
          ? await lifestyleRepo.getWornClothingForDate(dk)
          : const <ClothingItem>[];
      final txs = sections.contains(ExportSection.finance)
          ? await (db.select(db.transactions)
                ..where((t) => t.dateKey.equals(dk)))
              .get()
          : const <Transaction>[];
      final focus = sections.contains(ExportSection.focus)
          ? await (db.select(db.focusSessions)
                ..where((s) => s.dateKey.equals(dk)))
              .get()
          : const <FocusSession>[];

      final expenseMinor = txs
          .where((t) => t.type == 'expense')
          .fold<int>(0, (s, t) => s + t.amountMinor);
      final focusMins =
          focus.fold<int>(0, (s, f) => s + f.actualDurationSeconds) ~/ 60;

      rows.add([
        dk,
        if (sections.contains(ExportSection.mood)) entry?.mood ?? '',
        if (sections.contains(ExportSection.energy)) entry?.energy ?? '',
        if (sections.contains(ExportSection.water)) water?.consumedMl ?? 0,
        if (sections.contains(ExportSection.wakeUp))
          entry?.wakeUpTimeMinutes != null
              ? JournalRepository.formatMinutesOfDay(entry!.wakeUpTimeMinutes)
              : '',
        if (sections.contains(ExportSection.sleep))
          entry?.sleepTimeMinutes != null
              ? JournalRepository.formatMinutesOfDay(entry!.sleepTimeMinutes)
              : '',
        if (sections.contains(ExportSection.today))
          entry?.contentMarkdown ?? '',
        if (sections.contains(ExportSection.highlights))
          entry != null
              ? JournalRepository.decodeStringList(entry.highlightsJson)
                  .join('; ')
              : '',
        if (sections.contains(ExportSection.learnings))
          entry != null
              ? JournalRepository.decodeStringList(entry.learningsJson)
                  .join('; ')
              : '',
        if (sections.contains(ExportSection.food))
          foods.map((f) => '${f.mealCategory}:${f.foodName}').join('; '),
        if (sections.contains(ExportSection.clothing))
          clothes.map((c) => c.name).join('; '),
        if (sections.contains(ExportSection.finance))
          (expenseMinor / 100).toStringAsFixed(2),
        if (sections.contains(ExportSection.focus)) focusMins,
      ]);
    }

    return const ListToCsvConverter().convert(rows);
  }
}
