import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/providers/module_providers.dart';
import '../../../core/services/timezone_service.dart';
import '../../../core/utils/category_icons.dart';
import '../../../core/widgets/empty_state.dart';
import '../../finance/presentation/transaction_form_sheet.dart';
import '../data/calendar_repository.dart';

enum CalendarViewMode {
  day('Day'),
  threeDay('3 Days'),
  week('Week'),
  month('Month');

  const CalendarViewMode(this.label);
  final String label;
}

enum CalendarFilter {
  all('All'),
  finance('Finance'),
  habits('Habits'),
  focus('Focus'),
  mood('Mood'),
  calendar('Calendar');

  const CalendarFilter(this.label);
  final String label;
}

class CalendarScreen extends ConsumerStatefulWidget {
  const CalendarScreen({
    super.key,
    this.initialView = CalendarViewMode.threeDay,
    this.initialFilter = CalendarFilter.all,
  });

  final CalendarViewMode initialView;
  final CalendarFilter initialFilter;

  @override
  ConsumerState<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends ConsumerState<CalendarScreen> {
  late CalendarViewMode _view;
  late CalendarFilter _filter;
  bool _syncing = false;

  @override
  void initState() {
    super.initState();
    _view = widget.initialView;
    _filter = widget.initialFilter;
  }

  void _stepDate(int direction) {
    final tz = TimezoneService.instance;
    final cur = tz.parseDateKey(ref.read(selectedDateKeyProvider));
    final next = switch (_view) {
      CalendarViewMode.day => cur.add(Duration(days: direction)),
      CalendarViewMode.threeDay => cur.add(Duration(days: 3 * direction)),
      CalendarViewMode.week => cur.add(Duration(days: 7 * direction)),
      CalendarViewMode.month => DateTime(cur.year, cur.month + direction, 1),
    };
    ref.read(selectedDateKeyProvider.notifier).state = tz.dateKeyFor(next);
  }

  @override
  Widget build(BuildContext context) {
    final db = ref.watch(appDatabaseProvider);
    final financeRepo = ref.watch(financeRepositoryProvider);
    final habitsRepo = ref.watch(habitsRepositoryProvider);
    final focusRepo = ref.watch(focusRepositoryProvider);
    final journalRepo = ref.watch(journalRepositoryProvider);
    final calRepo = ref.watch(calendarRepositoryProvider);
    final syncStatus = ref.watch(calendarSyncStatusProvider);
    final selectedDateKey = ref.watch(selectedDateKeyProvider);
    final tz = TimezoneService.instance;
    final cs = Theme.of(context).colorScheme;
    final selectedDay = tz.parseDateKey(selectedDateKey);

    return Scaffold(
      appBar: AppBar(
        title: Text(DateFormat('MMMM yyyy').format(selectedDay)),
        actions: [
          IconButton(
            tooltip: 'Previous',
            icon: const Icon(Icons.chevron_left_rounded),
            onPressed: () => _stepDate(-1),
          ),
          TextButton(
            onPressed: () =>
                ref.read(selectedDateKeyProvider.notifier).state = tz.todayKey(),
            child: const Text('Today'),
          ),
          IconButton(
            tooltip: 'Next',
            icon: const Icon(Icons.chevron_right_rounded),
            onPressed: () => _stepDate(1),
          ),
          PopupMenuButton<CalendarViewMode>(
            tooltip: 'Calendar View',
            icon: const Icon(Icons.view_week_outlined),
            initialValue: _view,
            onSelected: (v) => setState(() => _view = v),
            itemBuilder: (_) => CalendarViewMode.values
                .map(
                  (m) => PopupMenuItem(
                    value: m,
                    child: Row(
                      children: [
                        if (m == _view)
                          Icon(Icons.check_rounded, size: 18, color: cs.primary)
                        else
                          const SizedBox(width: 18),
                        const SizedBox(width: 8),
                        Text(m.label),
                      ],
                    ),
                  ),
                )
                .toList(),
          ),
          IconButton(
            tooltip: 'Google Calendar Sync',
            icon: _syncing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Icon(
                    syncStatus.isSignedIn
                        ? Icons.cloud_done_outlined
                        : Icons.sync_rounded,
                    color: syncStatus.isSignedIn ? cs.primary : null,
                  ),
            onPressed: () => _openSyncSheet(context),
          ),
        ],
      ),
      body: Column(
        children: [
          // View switcher & Filter chips
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SegmentedButton<CalendarViewMode>(
                  showSelectedIcon: false,
                  segments: CalendarViewMode.values
                      .map((m) => ButtonSegment(
                            value: m,
                            label: Text(
                              m.label,
                              style: const TextStyle(fontSize: 12),
                            ),
                          ))
                      .toList(),
                  selected: {_view},
                  onSelectionChanged: (s) => setState(() => _view = s.first),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 36,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: CalendarFilter.values.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 6),
                    itemBuilder: (_, i) {
                      final f = CalendarFilter.values[i];
                      final selected = _filter == f;
                      return FilterChip(
                        selected: selected,
                        showCheckmark: false,
                        avatar: Icon(
                          _filterIcon(f),
                          size: 15,
                          color: selected ? Colors.white : cs.primary,
                        ),
                        label: Text(f.label),
                        selectedColor: cs.primary,
                        labelStyle: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: selected ? Colors.white : cs.onSurface,
                        ),
                        onSelected: (_) => setState(() => _filter = f),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: StreamBuilder<List<Transaction>>(
              stream: financeRepo.watchTransactions(),
              builder: (context, txSnap) {
                return StreamBuilder<List<FinanceCategory>>(
                  stream: financeRepo.watchCategories(),
                  builder: (context, catSnap) {
                    return StreamBuilder<List<Habit>>(
                      stream: habitsRepo.watchHabits(includeInactive: true),
                      builder: (context, habitSnap) {
                        return StreamBuilder<List<HabitCompletion>>(
                          stream: db.select(db.habitCompletions).watch(),
                          builder: (context, compSnap) {
                            return StreamBuilder<List<FocusSession>>(
                              stream: focusRepo.watchSessions(),
                              builder: (context, focusSnap) {
                                return StreamBuilder<List<JournalEntry>>(
                                  stream: journalRepo.watchAllEntries(),
                                  builder: (context, journalSnap) {
                                    return StreamBuilder<List<CalendarEvent>>(
                                      stream: calRepo.watchAllEvents(),
                                      builder: (context, calSnap) {
                                        final data = _CalendarDataIndex.build(
                                          transactions:
                                              txSnap.data ?? const [],
                                          categories:
                                              catSnap.data ?? const [],
                                          habits: habitSnap.data ?? const [],
                                          completions:
                                              compSnap.data ?? const [],
                                          focusSessions:
                                              focusSnap.data ?? const [],
                                          journals:
                                              journalSnap.data ?? const [],
                                          calendarEvents:
                                              calSnap.data ?? const [],
                                        );

                                        return switch (_view) {
                                          CalendarViewMode.day => _DayView(
