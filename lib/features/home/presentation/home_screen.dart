import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/database/app_database.dart';
import '../../../core/events/activity_event_model.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/providers/module_providers.dart';
import '../../../core/services/timezone_service.dart';
import '../../../core/widgets/activity_tile.dart';
import '../../../core/widgets/section_header.dart';
import '../../calendar/presentation/calendar_screen.dart';
import '../../ai/presentation/ai_assistant_sheet.dart';
import '../../finance/presentation/transaction_form_sheet.dart';
import '../../focus/presentation/focus_screen.dart';
import '../../habits/data/habits_repository.dart';
import '../../knowledge/presentation/knowledge_screen.dart';
import '../../library/presentation/library_screen.dart';
import '../../more/presentation/modules_page.dart';
import '../../more/presentation/more_screen.dart';
import '../../people/presentation/people_screen.dart';
import '../../quick_capture/quick_capture_sheet.dart';
import '../../search/presentation/global_search_screen.dart';
import '../../tasks/presentation/tasks_screen.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({
    super.key,
    required this.onNavigateTab,
  });

  final ValueChanged<int> onNavigateTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dateKey = ref.watch(selectedDateKeyProvider);
    final homeSections = ref.watch(homeSectionsProvider);
    final financeRepo = ref.watch(financeRepositoryProvider);
    final habitsRepo = ref.watch(habitsRepositoryProvider);
    final focusRepo = ref.watch(focusRepositoryProvider);
    final calRepo = ref.watch(calendarRepositoryProvider);
    final activityRepo = ref.watch(activityRepositoryProvider);
    final timerState = ref.watch(focusTimerProvider);
    final tz = TimezoneService.instance;
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('MithPoint'),
            Text(
              tz.formatDisplayDate(dateKey),
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                color: cs.onSurfaceVariant,
              ),
            ),
          ],
        ),
        actions: [
          if (ref.watch(topBarShortcutsProvider).contains('quick_capture'))
            IconButton(
              tooltip: 'Quick Capture',
              icon: const Icon(Icons.bolt_rounded),
              onPressed: () => showQuickCaptureSheet(context, ref),
            ),
          if (ref.watch(topBarShortcutsProvider).contains('ai'))
            IconButton(
              tooltip: 'MithPoint AI',
              icon: const Icon(Icons.auto_awesome_rounded),
              onPressed: () {
                showModalBottomSheet(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => AiAssistantSheet(
                    title: 'MithPoint AI Coach',
                    contextData: 'Date: $dateKey',
                    defaultPrompt:
                        'Give me a quick motivating plan for my day.',
                  ),
                );
              },
            ),
          if (ref.watch(topBarShortcutsProvider).contains('calendar'))
            IconButton(
              tooltip: 'Life Calendar',
              icon: const Icon(Icons.calendar_month_rounded),
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const CalendarScreen()),
                );
              },
            ),
          if (ref.watch(topBarShortcutsProvider).contains('people'))
            IconButton(
              tooltip: 'People',
              icon: const Icon(Icons.people_outline_rounded),
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const PeopleScreen()),
                );
              },
            ),
          if (ref.watch(topBarShortcutsProvider).contains('search'))
            IconButton(
              tooltip: 'Global Search',
              icon: const Icon(Icons.search_rounded),
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const GlobalSearchScreen()),
                );
              },
            ),
          IconButton(
            tooltip: 'More & Settings',
            icon: const Icon(Icons.menu_rounded),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const MoreScreen()),
              );
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 112),
        children: [
          // Active focus banner if timer is running
          if (timerState.isActive) ...[
            Card(
              color: cs.primaryContainer,
              child: ListTile(
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const FocusScreen()),
                ),
                leading: Icon(Icons.timer_rounded, color: cs.onPrimaryContainer),
                title: Text(
                  '${timerState.label} • ${_formatClock(timerState.isStopwatch ? timerState.elapsedSeconds : timerState.remainingSeconds)}',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: cs.onPrimaryContainer,
                  ),
                ),
                subtitle: Text(
                  timerState.isRunning ? 'Focus timer active' : 'Paused',
                  style: TextStyle(color: cs.onPrimaryContainer),
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
              ),
            ),
            const SizedBox(height: 12),
          ],

          // Quick Actions (keep only Expense and Journal)
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => showModalBottomSheet(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) => const TransactionFormSheet(),
                  ),
                  icon: const Icon(Icons.add_rounded, size: 17),
                  label: const Text('Expense',
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: () => onNavigateTab(3),
                  icon: const Icon(Icons.edit_note_rounded, size: 17),
                  label: const Text('Journal',
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ActionChip(
                  avatar: const Icon(Icons.auto_stories_outlined, size: 17),
                  label: const Text('Knowledge'),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const KnowledgeScreen()),
                  ),
                ),
                const SizedBox(width: 8),
                ActionChip(
                  avatar: const Icon(Icons.library_books_outlined, size: 17),
                  label: const Text('Library'),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const LibraryScreen()),
                  ),
                ),
                const SizedBox(width: 8),
                ActionChip(
                  avatar: const Icon(Icons.people_outline_rounded, size: 17),
                  label: const Text('People'),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const PeopleScreen()),
                  ),
                ),
                const SizedBox(width: 8),
                ActionChip(
                  avatar: const Icon(Icons.task_alt_rounded, size: 17),
                  label: const Text('Tasks'),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const TasksScreen()),
                  ),
                ),
                const SizedBox(width: 8),
                ActionChip(
                  avatar: const Icon(Icons.apps_rounded, size: 17),
                  label: const Text('All Modules'),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const ModulesPage()),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Glanceable Summary Grid (Spending + Focus)
          if (homeSections.contains('spending') ||
              homeSections.contains('focus')) ...[
            Row(
              children: [
                if (homeSections.contains('spending'))
                  Expanded(
                    child: StreamBuilder<List<Transaction>>(
                      stream: financeRepo.watchTransactions(dateKey: dateKey),
                      builder: (context, snap) {
                        final sum =
                            financeRepo.summarize(snap.data ?? const []);
                        return _OverviewCard(
                          icon: Icons.account_balance_wallet_rounded,
                          title: 'Today\'s Spend',
                          value: '₹${(sum.expenseMinor / 100).toStringAsFixed(0)}',
                          subtitle: sum.incomeMinor > 0
                              ? '+₹${(sum.incomeMinor / 100).toStringAsFixed(0)} income'
                              : 'Tap to open Finance',
                          onTap: () => onNavigateTab(1),
                        );
                      },
                    ),
                  ),
                if (homeSections.contains('spending') &&
                    homeSections.contains('focus'))
                  const SizedBox(width: 10),
                if (homeSections.contains('focus'))
                  Expanded(
                    child: StreamBuilder<List<FocusSession>>(
                      stream: focusRepo.watchSessions(dateKey: dateKey),
                      builder: (context, snap) {
                        final sessions = snap.data ?? const [];
                        final mins = sessions.fold<int>(
                                0, (s, e) => s + e.actualDurationSeconds) ~/
                            60;
                        return _OverviewCard(
                          icon: Icons.timer_rounded,
                          title: 'Focus Today',
                          value: '${mins}m',
                          subtitle: '${sessions.length} sessions',
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                                builder: (_) => const FocusScreen()),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),
          ],

          // Quick Habit Completion
          if (homeSections.contains('habits')) ...[
            StreamBuilder<List<HabitStats>>(
              stream: habitsRepo.watchHabitsWithStats(dateKey),
              builder: (context, snap) {
                final habits = snap.data ?? const [];
                final doneCount =
                    habits.where((h) => h.completedToday).length;
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Habits ($doneCount/${habits.length})',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700, fontSize: 15),
                              ),
                            ),
                            TextButton(
                              onPressed: () => onNavigateTab(2),
                              child: const Text('View all'),
                            ),
                          ],
                        ),
                        if (habits.isEmpty)
                          Text(
                            'No habits configured yet.',
                            style: TextStyle(color: cs.onSurfaceVariant),
                          )
                        else
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: habits.take(6).map((h) {
                              return FilterChip(
                                label: Text(h.habit.name),
                                selected: h.completedToday,
                                onSelected: (_) =>
                                    habitsRepo.toggleHabitCompletion(
                                  habitId: h.habit.id,
                                  dateKey: dateKey,
                                ),
                              );
                            }).toList(),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 14),
          ],

          // Upcoming Calendar Events
          if (homeSections.contains('calendar')) ...[
            StreamBuilder<List<CalendarEvent>>(
              stream: calRepo.watchEventsForDate(dateKey),
              builder: (context, snap) {
                final events = snap.data ?? const [];
                if (events.isEmpty) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Expanded(
                                child: Text(
                                  'Today\'s Calendar',
                                  style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 15),
                                ),
                              ),
                              TextButton(
                                onPressed: () => Navigator.of(context).push(
                                  MaterialPageRoute(
                                      builder: (_) => const CalendarScreen()),
                                ),
                                child: const Text('Agenda'),
                              ),
                            ],
                          ),
                          for (final e in events.take(3))
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Row(
                                children: [
                                  Icon(Icons.event_rounded,
                                      size: 16, color: cs.primary),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      e.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  Text(
                                    e.isAllDay
                                        ? 'All day'
                                        : DateFormat('h:mm a').format(
                                            tz.toLocal(e.startTime)),
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: cs.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ],

          // Quick Journal Access
          if (homeSections.contains('journal')) ...[
            Card(
              child: ListTile(
                onTap: () => onNavigateTab(3),
                leading: CircleAvatar(
                  backgroundColor: cs.secondaryContainer,
                  child: Icon(Icons.menu_book_rounded,
                      color: cs.onSecondaryContainer),
                ),
                title: const Text('Daily Journal',
                    style: TextStyle(fontWeight: FontWeight.w700)),
                subtitle: const Text(
                    'Review your personal writing & auto-collected activity'),
                trailing: const Icon(Icons.chevron_right_rounded),
              ),
            ),
            const SizedBox(height: 18),
          ],

          // Unified Daily Activity Timeline
          if (homeSections.contains('timeline')) ...[
            SectionHeader(
              title: 'Daily Activity Timeline',
              subtitle: 'Connected across all modules',
            ),
            StreamBuilder<List<HydratedActivityEvent>>(
              stream: activityRepo.watchDailyTimeline(dateKey),
              builder: (context, snap) {
                final events = snap.data ?? const [];
                if (events.isEmpty) {
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Text(
                        'Your day is a blank canvas. Record a transaction, complete a habit, finish a focus session, or write a journal entry.',
                        style: TextStyle(color: cs.onSurfaceVariant),
                      ),
                    ),
                  );
                }
                return Card(
                  child: ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: events.length,
                    separatorBuilder: (_, __) => Divider(
                      height: 1,
                      color: cs.outlineVariant.withValues(alpha: 0.3),
                    ),
                    itemBuilder: (context, i) => ActivityTile(event: events[i]),
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  String _formatClock(int totalSeconds) {
    final m = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final s = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }
}

class _OverviewCard extends StatelessWidget {
  const _OverviewCard({
    required this.icon,
    required this.title,
    required this.value,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String value;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, size: 18, color: cs.primary),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: cs.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 23,
                  fontWeight: FontWeight.w800,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
