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
