import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/providers/module_providers.dart';
import '../../../core/services/timezone_service.dart';
import '../../../core/utils/category_icons.dart';
import '../../../core/widgets/activity_heatmap.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/mith_glossy_ui.dart';
import '../../../core/widgets/pillar_radar_card.dart';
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
  String _search = '';
  bool _streakMode = false;
  bool _heatmapsMode = false;

  @override
  void initState() {
    super.initState();
    final savedDefault = ref.read(preferencesServiceProvider).defaultCalendarView;
    _view = CalendarViewMode.values.firstWhere(
      (v) => v.name == savedDefault,
      orElse: () => widget.initialView,
    );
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
            icon: const Icon(LucideIcons.chevron_left),
            onPressed: () => _stepDate(-1),
          ),
          TextButton(
            onPressed: () =>
                ref.read(selectedDateKeyProvider.notifier).state = tz.todayKey(),
            child: const Text('Today'),
          ),
          IconButton(
            tooltip: 'Next',
            icon: const Icon(LucideIcons.chevron_right),
            onPressed: () => _stepDate(1),
          ),
          PopupMenuButton<String>(
            tooltip: 'Calendar View',
            icon: const Icon(LucideIcons.calendar_range),
            onSelected: (v) async {
              if (v == 'set_default') {
                await ref
                    .read(preferencesServiceProvider)
                    .setDefaultCalendarView(_view.name);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                        content: Text('${_view.label} set as default view.')),
                  );
                }
              } else {
                final mode = CalendarViewMode.values
                    .firstWhere((m) => m.name == v, orElse: () => _view);
                setState(() => _view = mode);
              }
            },
            itemBuilder: (_) => [
              for (final m in CalendarViewMode.values)
                PopupMenuItem(
                  value: m.name,
                  child: Row(
                    children: [
                      if (m == _view)
                        Icon(LucideIcons.check, size: 18, color: cs.primary)
                      else
                        const SizedBox(width: 18),
                      const SizedBox(width: 8),
                      Text(m.label),
                    ],
                  ),
                ),
              const PopupMenuDivider(),
              const PopupMenuItem(
                value: 'set_default',
                child: Row(
                  children: [
                    Icon(LucideIcons.star, size: 18),
                    SizedBox(width: 8),
                    Text('Set current as default'),
                  ],
                ),
              ),
            ],
          ),
          IconButton(
            tooltip: _streakMode ? 'Normal View' : 'Streak Mode',
            icon: Icon(
              LucideIcons.flame,
              color: _streakMode ? const Color(0xFFEF6C00) : null,
            ),
            onPressed: () => setState(() => _streakMode = !_streakMode),
          ),
          IconButton(
            tooltip: _heatmapsMode ? 'Calendar Grid' : 'Habit Heatmaps',
            icon: Icon(
              LucideIcons.layout_grid,
              color: _heatmapsMode ? Theme.of(context).colorScheme.primary : null,
            ),
            onPressed: () => setState(() => _heatmapsMode = !_heatmapsMode),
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
                const SizedBox(height: 8),
                TextField(
                  decoration: const InputDecoration(
                    hintText: 'Search calendar events, finance, habits, focus...',
                    prefixIcon: Icon(LucideIcons.search, size: 18),
                    isDense: true,
                  ),
                  onChanged: (v) => setState(() => _search = v),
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
                                        final q = _search.trim().toLowerCase();
                                        final txs = (txSnap.data ?? const []);
                                        final habs = (habitSnap.data ?? const []);
                                        final habMap = {for (final h in habs) h.id: h};
                                        final foc = (focusSnap.data ?? const []);
                                        final hiddenCals =
                                            ref.watch(hiddenCalendarIdsProvider);
                                        final calSources =
                                            ref.watch(calendarSourcesProvider);
                                        final calColorMap = {
                                          for (final s in calSources)
                                            (s['id'] ?? ''): _parseHexColor(
                                                s['colorHex'] ?? '#1565C0'),
                                        };
                                        final cals = (calSnap.data ?? const [])
                                            .where((e) => !hiddenCals
                                                .contains(e.calendarId))
                                            .toList();
                                        final data = _CalendarDataIndex.build(
                                          transactions: q.isEmpty
                                              ? txs
                                              : txs
                                                  .where((t) =>
                                                      t.title
                                                          .toLowerCase()
                                                          .contains(q) ||
                                                      t.note
                                                          .toLowerCase()
                                                          .contains(q) ||
                                                      t.locationName
                                                          .toLowerCase()
                                                          .contains(q))
                                                  .toList(),
                                          categories:
                                              catSnap.data ?? const [],
                                          habits: habs,
                                          completions: q.isEmpty
                                              ? (compSnap.data ?? const [])
                                              : (compSnap.data ?? const [])
                                                  .where((c) => (habMap[c.habitId]
                                                              ?.name ??
                                                          '')
                                                      .toLowerCase()
                                                      .contains(q))
                                                  .toList(),
                                          focusSessions: q.isEmpty
                                              ? foc
                                              : foc
                                                  .where((f) => f.label
                                                      .toLowerCase()
                                                      .contains(q))
                                                  .toList(),
                                          journals:
                                              journalSnap.data ?? const [],
                                          calendarEvents: q.isEmpty
                                              ? cals
                                              : cals
                                                  .where((e) => e.title
                                                      .toLowerCase()
                                                      .contains(q))
                                                  .toList(),
                                        );

                                        if (_heatmapsMode) {
                                          return _CalendarHabitHeatmapsView(
                                            habits: habs,
                                            completions: data.compByDate.values
                                                .expand((e) => e)
                                                .toList(),
                                          );
                                        }
                                        return switch (_view) {
                                          CalendarViewMode.day => _DayView(
                                              day: selectedDay,
                                              dateKey: selectedDateKey,
                                              data: data,
                                              filter: _filter,
                                            ),
                                          CalendarViewMode.threeDay =>
                                            _ThreeDayView(
                                              startDay: selectedDay,
                                              data: data,
                                              filter: _filter,
                                              onSelectDay: (dk) => ref
                                                  .read(selectedDateKeyProvider
                                                      .notifier)
                                                  .state = dk,
                                            ),
                                          CalendarViewMode.week => _WeekView(
                                              selectedDay: selectedDay,
                                              selectedDateKey: selectedDateKey,
                                              data: data,
                                              filter: _filter,
                                              onSelectDay: (dk) => ref
                                                  .read(selectedDateKeyProvider
                                                      .notifier)
                                                  .state = dk,
                                            ),
                                          CalendarViewMode.month => _MonthView(
                                              selectedDay: selectedDay,
                                              selectedDateKey: selectedDateKey,
                                              data: data,
                                              filter: _filter,
                                              streakMode: _streakMode,
                                              calColorMap: calColorMap,
                                              onSelectDay: (dk) {
                                                ref
                                                    .read(selectedDateKeyProvider
                                                        .notifier)
                                                    .state = dk;
                                                _openDayDetailSheet(
                                                  context,
                                                  tz.parseDateKey(dk),
                                                  data.bundleFor(dk),
                                                  _filter,
                                                );
                                              },
                                            ),
                                        };
                                      },
                                    );
                                  },
                                );
                              },
                            );
                          },
                        );
                      },
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  IconData _filterIcon(CalendarFilter f) => switch (f) {
        CalendarFilter.all => LucideIcons.layout_grid,
        CalendarFilter.finance => LucideIcons.wallet,
        CalendarFilter.habits => LucideIcons.circle_check,
        CalendarFilter.focus => LucideIcons.timer,
        CalendarFilter.mood => LucideIcons.face_slightly_smiling,
        CalendarFilter.calendar => LucideIcons.calendar,
      };

  static Color _parseHexColor(String hex) {
    final clean = hex.replaceAll('#', '');
    if (clean.length == 6) {
      return Color(int.parse('FF$clean', radix: 16));
    }
    return const Color(0xFF1565C0);
  }

  Future<void> _openCalendarVisibilitySheet(BuildContext context) async {
    await showModalBottomSheet(
      context: context,
      builder: (ctx) => Consumer(
        builder: (ctx, ref, _) {
          final sources = ref.watch(calendarSourcesProvider);
          final hidden = ref.watch(hiddenCalendarIdsProvider);
          final prefs = ref.read(preferencesServiceProvider);
          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Visible Calendars',
                  style: Theme.of(ctx)
                      .textTheme
                      .titleLarge
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                if (sources.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Text(
                      'No additional calendars configured.',
                    ),
                  )
                else
                  Flexible(
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: sources.length,
                      itemBuilder: (_, i) {
                        final s = sources[i];
                        final id = s['id'] ?? '';
                        final name = s['summary'] ?? id;
                        final color = _parseHexColor(s['colorHex'] ?? '#1565C0');
                        final visible = !hidden.contains(id);
                        return CheckboxListTile(
                          value: visible,
                          secondary: CircleAvatar(
                            radius: 8,
                            backgroundColor: color,
                          ),
                          title: Text(name),
                          onChanged: (v) async {
                            final next = Set<String>.from(hidden);
                            if (v == true) {
                              next.remove(id);
                            } else {
                              next.add(id);
                            }
                            await prefs.setHiddenCalendarIds(next);
                            ref.read(hiddenCalendarIdsProvider.notifier).state =
                                next;
                          },
                        );
                      },
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _openEventFormSheet(
    BuildContext context, {
    CalendarEvent? existing,
  }) async {
    final calRepo = ref.read(calendarRepositoryProvider);
    final tz = TimezoneService.instance;
    final selectedDay = tz.parseDateKey(ref.read(selectedDateKeyProvider));
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final descCtrl = TextEditingController(text: existing?.description ?? '');
    final locCtrl = TextEditingController(text: existing?.location ?? '');
    var start = existing?.startTime.toLocal() ??
        DateTime(selectedDay.year, selectedDay.month, selectedDay.day, 9, 0);
    var end = existing?.endTime.toLocal() ?? start.add(const Duration(hours: 1));

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 16,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text(
                      existing == null ? 'New Event' : 'Edit Event',
                      style: Theme.of(ctx)
                          .textTheme
                          .titleLarge
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const Spacer(),
                    if (existing != null)
                      IconButton(
                        tooltip: 'Delete Event',
                        icon: const Icon(LucideIcons.trash),
                        onPressed: () async {
                          await calRepo.deleteEventAndPush(existing);
                          if (ctx.mounted) Navigator.pop(ctx);
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(labelText: 'Event Title'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: locCtrl,
                  decoration: const InputDecoration(labelText: 'Location'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: descCtrl,
                  minLines: 2,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'Description'),
                ),
                const SizedBox(height: 10),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(LucideIcons.clock),
                  title: Text(DateFormat('EEE, d MMM • h:mm a').format(start)),
                  onTap: () async {
                    final t = await showTimePicker(
                      context: ctx,
                      initialTime: TimeOfDay.fromDateTime(start),
                    );
                    if (t != null) {
                      setSheet(() {
                        start = DateTime(
                            start.year, start.month, start.day, t.hour, t.minute);
                        end = start.add(const Duration(hours: 1));
                      });
                    }
                  },
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () async {
                    if (titleCtrl.text.trim().isEmpty) return;
                    await calRepo.saveLocalEventAndPush(
                      id: existing?.id,
                      title: titleCtrl.text,
                      description: descCtrl.text,
                      location: locCtrl.text,
                      startTime: start,
                      endTime: end,
                      calendarId: existing?.calendarId ?? 'primary',
                    );
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                  child: const Text('Save Event'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    titleCtrl.dispose();
    descCtrl.dispose();
    locCtrl.dispose();
  }

  Future<void> _openDayDetailSheet(
    BuildContext context,
    DateTime day,
    _DayBundle bundle,
    CalendarFilter filter,
  ) async {
    final items = _buildTimelineItems(context, bundle, filter);
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.55,
        maxChildSize: 0.9,
        builder: (_, controller) => ListView(
          controller: controller,
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          children: [
            _DaySummaryBanner(day: day, bundle: bundle, filter: filter),
            const SizedBox(height: 8),
            for (final ev in bundle.calendarEvents)
              Card(
                margin: const EdgeInsets.only(bottom: 6),
                child: ListTile(
                  leading: const Icon(LucideIcons.calendar),
                  title: Text(ev.title,
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text(ev.isAllDay
                      ? 'All day'
                      : DateFormat('h:mm a').format(ev.startTime.toLocal())),
                  trailing: const Icon(LucideIcons.pencil, size: 18),
                  onTap: () {
                    Navigator.pop(ctx);
                    _openEventFormSheet(context, existing: ev);
                  },
                ),
              ),
            const SizedBox(height: 4),
            if (items.isEmpty && bundle.calendarEvents.isEmpty)
              Card(
                child: EmptyState(
                  icon: LucideIcons.calendar_check,
                  title: 'No activity on ${DateFormat('dd-MM-yyyy').format(day)}',
                  subtitle: 'Tap another day or adjust your filters.',
                ),
              )
            else
              for (final item in items) ...[
                item,
                const SizedBox(height: 8),
              ],
          ],
        ),
      ),
    );
  }
}

class _DayBundle {
  _DayBundle({
    required this.transactions,
    required this.categories,
    required this.habitCompletions,
    required this.habitsById,
    required this.focusSessions,
    required this.calendarEvents,
    this.journal,
  });

  final List<Transaction> transactions;
  final Map<String, FinanceCategory> categories;
  final List<HabitCompletion> habitCompletions;
  final Map<String, Habit> habitsById;
  final List<FocusSession> focusSessions;
  final List<CalendarEvent> calendarEvents;
  final JournalEntry? journal;

  int get incomeMinor => transactions
      .where((t) => t.type == 'income')
      .fold(0, (s, t) => s + t.amountMinor);

  int get expenseMinor => transactions
      .where((t) => t.type == 'expense')
      .fold(0, (s, t) => s + t.amountMinor);

  int get netMinor => incomeMinor - expenseMinor;

  int get focusMinutes =>
      focusSessions.fold(0, (s, f) => s + f.actualDurationSeconds) ~/ 60;

  int get completedHabitCount => habitCompletions.where((c) {
        final h = habitsById[c.habitId];
        if (h == null) return false;
        return c.progressValue >= h.targetValue;
      }).length;
}

class _CalendarDataIndex {
  _CalendarDataIndex({
    required this.txByDate,
    required this.categories,
    required this.compByDate,
    required this.habitsById,
    required this.focusByDate,
    required this.journalByDate,
    required this.calByDate,
  });

  final Map<String, List<Transaction>> txByDate;
  final Map<String, FinanceCategory> categories;
  final Map<String, List<HabitCompletion>> compByDate;
  final Map<String, Habit> habitsById;
  final Map<String, List<FocusSession>> focusByDate;
  final Map<String, JournalEntry> journalByDate;
  final Map<String, List<CalendarEvent>> calByDate;

  factory _CalendarDataIndex.build({
    required List<Transaction> transactions,
    required List<FinanceCategory> categories,
    required List<Habit> habits,
    required List<HabitCompletion> completions,
    required List<FocusSession> focusSessions,
    required List<JournalEntry> journals,
    required List<CalendarEvent> calendarEvents,
  }) {
    final txByDate = <String, List<Transaction>>{};
    for (final t in transactions) {
      txByDate.putIfAbsent(t.dateKey, () => []).add(t);
    }
    final compByDate = <String, List<HabitCompletion>>{};
    for (final c in completions) {
      compByDate.putIfAbsent(c.dateKey, () => []).add(c);
    }
    final focusByDate = <String, List<FocusSession>>{};
    for (final f in focusSessions) {
      focusByDate.putIfAbsent(f.dateKey, () => []).add(f);
    }
    final journalByDate = <String, JournalEntry>{
      for (final j in journals) j.dateKey: j,
    };
    final calByDate = <String, List<CalendarEvent>>{};
    for (final e in calendarEvents) {
      calByDate.putIfAbsent(e.dateKey, () => []).add(e);
    }
    return _CalendarDataIndex(
      txByDate: txByDate,
      categories: {for (final c in categories) c.id: c},
      compByDate: compByDate,
      habitsById: {for (final h in habits) h.id: h},
      focusByDate: focusByDate,
      journalByDate: journalByDate,
      calByDate: calByDate,
    );
  }

  _DayBundle bundleFor(String dateKey) {
    return _DayBundle(
      transactions: txByDate[dateKey] ?? const [],
      categories: categories,
      habitCompletions: compByDate[dateKey] ?? const [],
      habitsById: habitsById,
      focusSessions: focusByDate[dateKey] ?? const [],
      calendarEvents: calByDate[dateKey] ?? const [],
      journal: journalByDate[dateKey],
    );
  }
}

bool _showModule(CalendarFilter filter, CalendarFilter target) =>
    filter == CalendarFilter.all || filter == target;

class _DayView extends StatelessWidget {
  const _DayView({
    required this.day,
    required this.dateKey,
    required this.data,
    required this.filter,
  });

  final DateTime day;
  final String dateKey;
  final _CalendarDataIndex data;
  final CalendarFilter filter;

  @override
  Widget build(BuildContext context) {
    final b = data.bundleFor(dateKey);
    final cs = Theme.of(context).colorScheme;
    final items = _buildTimelineItems(context, b, filter);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
      children: [
        _DaySummaryBanner(day: day, bundle: b, filter: filter),
        const SizedBox(height: 12),
        if (items.isEmpty)
          Card(
            child: EmptyState(
              icon: LucideIcons.calendar_check,
              title: 'Nothing recorded for ${DateFormat('dd-MM-yyyy').format(day)}',
              subtitle: filter == CalendarFilter.all
                  ? 'Transactions, habits, focus sessions, mood & calendar events appear here.'
                  : 'No ${filter.label.toLowerCase()} records on this day.',
            ),
          )
        else
          for (final item in items) ...[
            item,
            const SizedBox(height: 8),
          ],
      ],
    );
  }
}

class _ThreeDayView extends StatelessWidget {
  const _ThreeDayView({
    required this.startDay,
    required this.data,
    required this.filter,
    required this.onSelectDay,
  });

  final DateTime startDay;
  final _CalendarDataIndex data;
  final CalendarFilter filter;
  final ValueChanged<String> onSelectDay;

  @override
  Widget build(BuildContext context) {
    final tz = TimezoneService.instance;
    final cs = Theme.of(context).colorScheme;
    final todayKey = tz.todayKey();
    final days = [
      startDay,
      startDay.add(const Duration(days: 1)),
      startDay.add(const Duration(days: 2)),
    ];

    return Column(
      children: [
        // 3-Column Header
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: days.map((d) {
              final dk = tz.dateKeyFor(d);
              final isToday = dk == todayKey;
              final b = data.bundleFor(dk);
              return Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => onSelectDay(dk),
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                    decoration: BoxDecoration(
                      color: isToday
                          ? cs.primaryContainer.withValues(alpha: 0.7)
                          : (Theme.of(context).cardTheme.color ?? cs.surface),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isToday
                            ? cs.primary
                            : cs.outlineVariant.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Column(
                      children: [
                        Text(
                          DateFormat('EEE').format(d),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: isToday ? cs.primary : cs.onSurfaceVariant,
                          ),
                        ),
                        Text(
                          '${d.day}',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: isToday ? cs.primary : cs.onSurface,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 4,
                          runSpacing: 2,
                          alignment: WrapAlignment.center,
                          children: [
                            if (_showModule(filter, CalendarFilter.mood) &&
                                b.journal?.mood != null)
                              _MiniPill(
                                text: 'M${b.journal!.mood}',
                                color: const Color(0xFFF59E0B),
                              ),
                            if (_showModule(filter, CalendarFilter.finance) &&
                                b.transactions.isNotEmpty)
                              _MiniPill(
                                text: b.netMinor >= 0
                                    ? '+₹${(b.netMinor / 100).toStringAsFixed(0)}'
                                    : '-₹${(b.netMinor.abs() / 100).toStringAsFixed(0)}',
                                color: b.netMinor >= 0
                                    ? const Color(0xFF2E7D32)
                                    : cs.error,
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 8),
        // 3-Column Event Blocks
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: days.map((d) {
                final dk = tz.dateKeyFor(d);
                final b = data.bundleFor(dk);
                final blocks = _buildCompactBlocks(context, b, filter);
                return Expanded(
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: Theme.of(context).cardTheme.color ?? cs.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                          color: cs.outlineVariant.withValues(alpha: 0.35)),
                    ),
                    child: blocks.isEmpty
                        ? Center(
                            child: Text(
                              '—',
                              style: TextStyle(
                                color: cs.onSurfaceVariant.withValues(alpha: 0.4),
                              ),
                            ),
                          )
                        : ListView.separated(
                            itemCount: blocks.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 6),
                            itemBuilder: (_, i) => blocks[i],
                          ),
                  ),
                );
              }).toList(),
            ),
          ),
        ),
      ],
    );
  }
}

class _WeekView extends StatelessWidget {
  const _WeekView({
    required this.selectedDay,
    required this.selectedDateKey,
    required this.data,
    required this.filter,
    required this.onSelectDay,
  });

  final DateTime selectedDay;
  final String selectedDateKey;
  final _CalendarDataIndex data;
  final CalendarFilter filter;
  final ValueChanged<String> onSelectDay;

  @override
  Widget build(BuildContext context) {
    final tz = TimezoneService.instance;
    final cs = Theme.of(context).colorScheme;
    final weekStart =
        selectedDay.subtract(Duration(days: selectedDay.weekday - 1));
    final days = [for (var i = 0; i < 7; i++) weekStart.add(Duration(days: i))];

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
            child: Row(
              children: days.map((d) {
                final dk = tz.dateKeyFor(d);
                final selected = dk == selectedDateKey;
                final b = data.bundleFor(dk);
                return Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => onSelectDay(dk),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        color: selected ? cs.primary : Colors.transparent,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        children: [
                          Text(
                            DateFormat('E').format(d).substring(0, 1),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: selected
                                  ? Colors.white70
                                  : cs.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${d.day}',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: selected ? Colors.white : cs.onSurface,
                            ),
                          ),
                          const SizedBox(height: 4),
                          _DotStrip(bundle: b, filter: filter),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ),
        const SizedBox(height: 12),
        for (final d in days) ...[
          _WeekDayAgendaSection(
            day: d,
            dateKey: tz.dateKeyFor(d),
            bundle: data.bundleFor(tz.dateKeyFor(d)),
            filter: filter,
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _MonthView extends StatelessWidget {
  const _MonthView({
    required this.selectedDay,
    required this.selectedDateKey,
    required this.data,
    required this.filter,
    required this.streakMode,
    required this.calColorMap,
    required this.onSelectDay,
  });

  final DateTime selectedDay;
  final String selectedDateKey;
  final _CalendarDataIndex data;
  final CalendarFilter filter;
  final bool streakMode;
  final Map<String, Color> calColorMap;
  final ValueChanged<String> onSelectDay;

  static IconData _moodIcon(int mood) {
    if (mood >= 8) return LucideIcons.face_grinning;
    if (mood >= 6) return LucideIcons.face_slightly_smiling;
    if (mood >= 4) return LucideIcons.face_neutral;
    return LucideIcons.face_slightly_frowning;
  }

  static Color _moodColor(int mood) {
    if (mood >= 8) return const Color(0xFF2E7D32);
    if (mood >= 6) return const Color(0xFF1565C0);
    if (mood >= 4) return const Color(0xFFF59E0B);
    return const Color(0xFFC62828);
  }

  @override
  Widget build(BuildContext context) {
    final tz = TimezoneService.instance;
    final cs = Theme.of(context).colorScheme;
    final firstOfMonth = DateTime(selectedDay.year, selectedDay.month, 1);
    final daysInMonth =
        DateTime(selectedDay.year, selectedDay.month + 1, 0).day;
    final leadingBlanks = firstOfMonth.weekday - 1;
    final totalCells = leadingBlanks + daysInMonth;
    final rows = (totalCells / 7).ceil();
    final todayKey = tz.todayKey();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: Row(
            children: const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun']
                .map((l) => Expanded(
                      child: Center(
                        child: Text(
                          l,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF64748B),
                          ),
                        ),
                      ),
                    ))
                .toList(),
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
            child: Column(
              children: [
                for (var r = 0; r < rows; r++)
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var c = 0; c < 7; c++)
                          Expanded(
                            child: Builder(
                              builder: (context) {
                                final idx = r * 7 + c - leadingBlanks + 1;
                                if (idx < 1 || idx > daysInMonth) {
                                  return Container(
                                    decoration: BoxDecoration(
                                      border: Border.all(
                                        color: cs.outlineVariant
                                            .withValues(alpha: 0.25),
                                        width: 0.5,
                                      ),
                                    ),
                                  );
                                }
                                final d = DateTime(
                                    selectedDay.year, selectedDay.month, idx);
                                final dk = tz.dateKeyFor(d);
                                final isSelected = dk == selectedDateKey;
                                final isToday = dk == todayKey;
                                final b = data.bundleFor(dk);
                                final mood = b.journal?.mood;
                                final streakScore = b.habitCompletions.length +
                                    (b.journal != null ? 1 : 0);

                                Color cellBg = Colors.transparent;
                                if (streakMode && streakScore > 0) {
                                  final alpha =
                                      (0.12 + (streakScore * 0.08)).clamp(0.12, 0.45);
                                  cellBg = const Color(0xFF2E7D32)
                                      .withValues(alpha: alpha);
                                } else if (isSelected) {
                                  cellBg =
                                      cs.primaryContainer.withValues(alpha: 0.35);
                                }

                                final pills = <({String label, Color color})>[];
                                if (_showModule(
                                    filter, CalendarFilter.calendar)) {
                                  for (final ev in b.calendarEvents) {
                                    pills.add((
                                      label: ev.title,
                                      color: calColorMap[ev.calendarId] ??
                                          const Color(0xFF00897B),
                                    ));
                                  }
                                }
                                if (_showModule(filter, CalendarFilter.habits) &&
                                    b.habitCompletions.isNotEmpty) {
                                  pills.add((
                                    label: '${b.habitCompletions.length} habits',
                                    color: const Color(0xFF2E7D32),
                                  ));
                                }
                                if (_showModule(
                                        filter, CalendarFilter.finance) &&
                                    b.transactions.isNotEmpty) {
                                  pills.add((
                                    label: b.netMinor >= 0
                                        ? '+${(b.netMinor / 100).toStringAsFixed(0)}'
                                        : '-${(b.netMinor.abs() / 100).toStringAsFixed(0)}',
                                    color: b.netMinor >= 0
                                        ? const Color(0xFF2E7D32)
                                        : cs.error,
                                  ));
                                }
                                final goodLeaf = b.transactions
                                    .where((t) => t.decisionLeaf == 'good')
                                    .length;
                                final badLeaf = b.transactions
                                    .where((t) => t.decisionLeaf == 'bad')
                                    .length;
                                if (_showModule(
                                    filter, CalendarFilter.finance)) {
                                  for (final rt in data.txByDate.values.expand((e) => e)) {
                                    final isBill = rt.isActiveRecurring &&
                                        (rt.isSubscription ||
                                            rt.scheduleKind != 'none' ||
                                            rt.recurrenceRule != 'none');
                                    if (isBill &&
                                        rt.nextOccurrenceAt != null &&
                                        tz.dateKeyFor(rt.nextOccurrenceAt!) ==
                                            dk) {
                                      pills.add((
                                        label: '💳 ${rt.title}',
                                        color: const Color(0xFF4F46E5),
                                      ));
                                    }
                                  }
                                }
                                if (_showModule(filter, CalendarFilter.focus) &&
                                    b.focusMinutes > 0) {
                                  pills.add((
                                    label: '${b.focusMinutes}m focus',
                                    color: const Color(0xFF6A1B9A),
                                  ));
                                }

                                return InkWell(
                                  onTap: () => onSelectDay(dk),
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: cellBg,
                                      border: Border.all(
                                        color: isSelected
                                            ? cs.primary
                                            : cs.outlineVariant
                                                .withValues(alpha: 0.35),
                                        width: isSelected ? 1.2 : 0.5,
                                      ),
                                    ),
                                    padding: const EdgeInsets.all(2),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: [
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 5, vertical: 1),
                                              decoration: BoxDecoration(
                                                color: isToday
                                                    ? cs.primary
                                                    : Colors.transparent,
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                              ),
                                              child: Text(
                                                '$idx',
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w700,
                                                  color: isToday
                                                      ? Colors.white
                                                      : cs.onSurface,
                                                ),
                                              ),
                                            ),
                                            if (_showModule(filter,
                                                    CalendarFilter.finance) &&
                                                goodLeaf > badLeaf)
                                              const Icon(
                                                Icons.eco_rounded,
                                                size: 11,
                                                color: Color(0xFF16A36A),
                                              )
                                            else if (_showModule(filter,
                                                    CalendarFilter.finance) &&
                                                badLeaf > goodLeaf)
                                              const Icon(
                                                Icons.eco_rounded,
                                                size: 11,
                                                color: Color(0xFF92400E),
                                              ),
                                            if (streakMode && streakScore > 0)
                                              Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  const Icon(
                                                    Icons
                                                        .local_fire_department_rounded,
                                                    size: 11,
                                                    color: Color(0xFFEF6C00),
                                                  ),
                                                  Text(
                                                    '$streakScore',
                                                    style: const TextStyle(
                                                      fontSize: 9,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color: Color(0xFFEF6C00),
                                                    ),
                                                  ),
                                                ],
                                              )
                                            else if (mood != null)
                                              Icon(
                                                _moodIcon(mood),
                                                size: 13,
                                                color: _moodColor(mood),
                                              ),
                                          ],
                                        ),
                                        const SizedBox(height: 2),
                                        Expanded(
                                          child: ListView.builder(
                                            physics:
                                                const NeverScrollableScrollPhysics(),
                                            padding: EdgeInsets.zero,
                                            itemCount:
                                                pills.length > 3 ? 3 : pills.length,
                                            itemBuilder: (_, pi) {
                                              final p = pills[pi];
                                              return Container(
                                                margin: const EdgeInsets.only(
                                                    bottom: 1.5),
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                        horizontal: 3,
                                                        vertical: 1),
                                                decoration: BoxDecoration(
                                                  color: p.color,
                                                  borderRadius:
                                                      BorderRadius.circular(3),
                                                ),
                                                child: Text(
                                                  p.label,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontSize: 8.5,
                                                    fontWeight: FontWeight.w600,
                                                    color: Colors.white,
                                                  ),
                                                ),
                                              );
                                            },
                                          ),
                                        ),
                                        if (pills.length > 3)
                                          Text(
                                            '+${pills.length - 3}',
                                            style: TextStyle(
                                              fontSize: 8.5,
                                              fontWeight: FontWeight.w700,
                                              color: cs.primary,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _DaySummaryBanner extends StatelessWidget {
  const _DaySummaryBanner({
    required this.day,
    required this.bundle,
    required this.filter,
  });

  final DateTime day;
  final _DayBundle bundle;
  final CalendarFilter filter;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              DateFormat('EEEE, dd-MM-yyyy').format(day),
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                if (_showModule(filter, CalendarFilter.mood) &&
                    bundle.journal?.mood != null)
                  _SummaryChip(
                    icon: LucideIcons.face_slightly_smiling,
                    label: 'Mood ${bundle.journal!.mood}/10',
                    color: const Color(0xFFF59E0B),
                  ),
                if (_showModule(filter, CalendarFilter.mood) &&
                    bundle.journal?.energy != null)
                  _SummaryChip(
                    icon: LucideIcons.zap,
                    label: 'Energy ${bundle.journal!.energy}/10',
                    color: const Color(0xFF0284C7),
                  ),
                if (_showModule(filter, CalendarFilter.finance))
                  _SummaryChip(
                    icon: LucideIcons.wallet,
                    label:
                        'Spent ₹${(bundle.expenseMinor / 100).toStringAsFixed(0)} • In ₹${(bundle.incomeMinor / 100).toStringAsFixed(0)}',
                    color: cs.primary,
                  ),
                if (_showModule(filter, CalendarFilter.habits))
                  _SummaryChip(
                    icon: LucideIcons.circle_check,
                    label: '${bundle.completedHabitCount} habits',
                    color: const Color(0xFF2E7D32),
                  ),
                if (_showModule(filter, CalendarFilter.focus))
                  _SummaryChip(
                    icon: LucideIcons.timer,
                    label: '${bundle.focusMinutes}m focus',
                    color: const Color(0xFF6A1B9A),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _WeekDayAgendaSection extends StatelessWidget {
  const _WeekDayAgendaSection({
    required this.day,
    required this.dateKey,
    required this.bundle,
    required this.filter,
  });

  final DateTime day;
  final String dateKey;
  final _DayBundle bundle;
  final CalendarFilter filter;

  @override
  Widget build(BuildContext context) {
    final items = _buildTimelineItems(context, bundle, filter);
    if (items.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 6),
          child: Text(
            DateFormat('EEE, dd-MM-yyyy').format(day),
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
        ),
        for (final item in items) ...[
          item,
          const SizedBox(height: 6),
        ],
      ],
    );
  }
}

class _DotStrip extends StatelessWidget {
  const _DotStrip({required this.bundle, required this.filter});
  final _DayBundle bundle;
  final CalendarFilter filter;

  @override
  Widget build(BuildContext context) {
    final dots = <Color>[];
    if (_showModule(filter, CalendarFilter.finance) &&
        bundle.transactions.isNotEmpty) {
      dots.add(bundle.netMinor >= 0
          ? const Color(0xFF2E7D32)
          : Theme.of(context).colorScheme.error);
    }
    if (_showModule(filter, CalendarFilter.habits) &&
        bundle.completedHabitCount > 0) {
      dots.add(const Color(0xFF1565C0));
    }
    if (_showModule(filter, CalendarFilter.focus) &&
        bundle.focusSessions.isNotEmpty) {
      dots.add(const Color(0xFF6A1B9A));
    }
    if (_showModule(filter, CalendarFilter.calendar) &&
        bundle.calendarEvents.isNotEmpty) {
      dots.add(const Color(0xFF00897B));
    }
    if (_showModule(filter, CalendarFilter.mood) &&
        bundle.journal?.mood != null) {
      dots.add(const Color(0xFFF59E0B));
    }
    if (dots.isEmpty) return const SizedBox(height: 6);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: dots
          .take(4)
          .map((c) => Container(
                width: 5,
                height: 5,
                margin: const EdgeInsets.symmetric(horizontal: 1),
                decoration: BoxDecoration(color: c, shape: BoxShape.circle),
              ))
          .toList(),
    );
  }
}

class _MiniPill extends StatelessWidget {
  const _MiniPill({required this.text, required this.color});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 9.5,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

class _SummaryChip extends StatelessWidget {
  const _SummaryChip({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

List<Widget> _buildCompactBlocks(
  BuildContext context,
  _DayBundle b,
  CalendarFilter filter,
) {
  final blocks = <Widget>[];
  final cs = Theme.of(context).colorScheme;

  if (_showModule(filter, CalendarFilter.calendar)) {
    for (final e in b.calendarEvents) {
      blocks.add(_CompactEventBlock(
        title: e.title,
        subtitle: e.isAllDay
            ? 'All day'
            : DateFormat('h:mm a').format(TimezoneService.instance.toLocal(e.startTime)),
        color: const Color(0xFF00897B),
      ));
    }
  }
  if (_showModule(filter, CalendarFilter.finance)) {
    for (final tx in b.transactions) {
      final isInc = tx.type == 'income';
      final color = isInc ? const Color(0xFF2E7D32) : cs.error;
      blocks.add(_CompactEventBlock(
        title: tx.title,
        subtitle:
            '${isInc ? '+' : '-'}₹${(tx.amountMinor / 100).toStringAsFixed(0)}',
        color: color,
      ));
    }
  }
  if (_showModule(filter, CalendarFilter.habits)) {
    for (final c in b.habitCompletions) {
      final h = b.habitsById[c.habitId];
      if (h == null || c.progressValue < h.targetValue) continue;
      blocks.add(_CompactEventBlock(
        title: h.name,
        subtitle: 'Habit done',
        color: cs.primary,
      ));
    }
  }
  if (_showModule(filter, CalendarFilter.focus)) {
    for (final f in b.focusSessions) {
      blocks.add(_CompactEventBlock(
        title: f.label,
        subtitle: '${f.actualDurationSeconds ~/ 60}m focus',
        color: const Color(0xFF6A1B9A),
      ));
    }
  }
  return blocks;
}

class _CompactEventBlock extends StatelessWidget {
  const _CompactEventBlock({
    required this.title,
    required this.subtitle,
    required this.color,
  });

  final String title;
  final String subtitle;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
        border: Border(left: BorderSide(color: color, width: 3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
          ),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 10, color: color, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

List<Widget> _buildTimelineItems(
  BuildContext context,
  _DayBundle b,
  CalendarFilter filter,
) {
  final tz = TimezoneService.instance;
  final cs = Theme.of(context).colorScheme;
  final items = <Widget>[];

  if (_showModule(filter, CalendarFilter.mood) &&
      (b.journal?.mood != null || b.journal?.energy != null)) {
    items.add(_CalendarEventCard(
      accentColor: const Color(0xFFF59E0B),
      icon: LucideIcons.face_slightly_smiling,
      title: 'Mood & Energy',
      subtitle: [
        if (b.journal?.mood != null) 'Mood ${b.journal!.mood}/10',
        if (b.journal?.energy != null) 'Energy ${b.journal!.energy}/10',
      ].join(' • '),
      trailingText: 'Journal',
    ));
  }

  if (_showModule(filter, CalendarFilter.calendar)) {
    for (final e in b.calendarEvents) {
      items.add(_CalendarEventCard(
        accentColor: const Color(0xFF00897B),
        icon: LucideIcons.calendar,
        title: e.title,
        subtitle: e.location.isNotEmpty ? e.location : 'Calendar Event',
        trailingText: e.isAllDay
            ? 'All day'
            : DateFormat('h:mm a').format(tz.toLocal(e.startTime)),
      ));
    }
  }

  if (_showModule(filter, CalendarFilter.finance)) {
    for (final tx in b.transactions) {
      final cat = b.categories[tx.categoryId];
      final isInc = tx.type == 'income';
      final isExp = tx.type == 'expense';
      final color = isInc
          ? const Color(0xFF2E7D32)
          : isExp
              ? cs.error
              : cs.primary;
      items.add(_CalendarEventCard(
        accentColor: color,
        icon: cat != null
            ? CategoryIcons.forName(cat.iconName)
            : LucideIcons.wallet,
        title: tx.title,
        subtitle:
            '${cat?.name ?? tx.type} • ${DateFormat('h:mm a').format(tz.toLocal(tx.occurredAt))}',
        trailingText:
            '${isInc ? '+' : isExp ? '-' : ''}₹${(tx.amountMinor / 100).toStringAsFixed(0)}',
        onTap: () => showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          builder: (_) => TransactionFormSheet(existing: tx),
        ),
      ));
    }
  }

  if (_showModule(filter, CalendarFilter.habits)) {
    for (final c in b.habitCompletions) {
      final h = b.habitsById[c.habitId];
      if (h == null || c.progressValue < h.targetValue) continue;
      items.add(_CalendarEventCard(
        accentColor: cs.primary,
        icon: LucideIcons.circle_check,
        title: h.name,
        subtitle: h.habitType == 'measurable'
            ? '${c.progressValue}/${h.targetValue} ${h.unit}'
            : 'Completed',
        trailingText: DateFormat('h:mm a').format(tz.toLocal(c.completedAt)),
      ));
    }
  }

  if (_showModule(filter, CalendarFilter.focus)) {
    for (final f in b.focusSessions) {
      items.add(_CalendarEventCard(
        accentColor: const Color(0xFF6A1B9A),
        icon: LucideIcons.timer,
        title: f.label,
        subtitle: '${f.actualDurationSeconds ~/ 60} min ${f.sessionType}',
        trailingText: DateFormat('h:mm a').format(tz.toLocal(f.endedAt)),
      ));
    }
  }

  return items;
}

class _CalendarEventCard extends StatelessWidget {
  const _CalendarEventCard({
    required this.accentColor,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.trailingText,
    this.onTap,
  });

  final Color accentColor;
  final IconData icon;
  final String title;
  final String subtitle;
  final String trailingText;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            border: Border(left: BorderSide(color: accentColor, width: 4)),
            borderRadius: BorderRadius.circular(22),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: accentColor.withValues(alpha: 0.14),
                child: Icon(icon, size: 18, color: accentColor),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                trailingText,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                  color: accentColor,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CalendarHabitHeatmapsView extends ConsumerWidget {
  const _CalendarHabitHeatmapsView({
    required this.habits,
    required this.completions,
  });

  final List<Habit> habits;
  final List<HabitCompletion> completions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    final activeHabits = habits.where((h) => !h.isArchived).toList()
      ..sort((a, b) {
        final tc = a.tier.compareTo(b.tier);
        if (tc != 0) return tc;
        final sc = a.sortOrder.compareTo(b.sortOrder);
        if (sc != 0) return sc;
        return a.name.compareTo(b.name);
      });

    if (activeHabits.isEmpty) {
      return const Center(
        child: EmptyState(
          icon: LucideIcons.flame,
          title: 'No Habits Yet',
          subtitle: 'Create habits to view their consistency heatmaps in Calendar.',
        ),
      );
    }

    return StreamBuilder<List<LifeCategory>>(
      stream: ref.watch(categoryRepositoryProvider).watchCategories(),
      builder: (context, catSnap) {
        final categories = catSnap.data ?? const <LifeCategory>[];
        final countsByHabit = <String, Map<String, int>>{};
        for (final c in completions) {
          final m = countsByHabit.putIfAbsent(c.habitId, () => <String, int>{});
          final prev = m[c.dateKey] ?? 0;
          if (c.progressValue > prev) {
            m[c.dateKey] = c.progressValue;
          }
        }

        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 36),
          itemCount: activeHabits.length + 1,
          separatorBuilder: (_, __) => const SizedBox(height: 10),
          itemBuilder: (context, idx) {
            if (idx == 0) {
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
                child: Text(
                  'Per-Habit Consistency Heatmaps (${activeHabits.length})',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: cs.onSurfaceVariant,
                  ),
                ),
              );
            }
            final h = activeHabits[idx - 1];
            final pillar =
                PillarAnalyticsEngine.resolvePillar(h.categoryName, categories);
            final pm = pillar != null ? MithPillars.byName(pillar) : null;
            final accent = pm != null && pm.name != 'Life'
                ? pm.color
                : CategoryIcons.parseHex(h.colorHex, cs.primary);
            return ActivityHeatmap(
              title: '${h.name} (${h.categoryName})',
              countsByDate: countsByHabit[h.id] ?? const {},
              accentColor: accent,
              weeks: 20,
            );
          },
        );
      },
    );
  }
}
