import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/database/app_database.dart';
import '../../../core/events/activity_event_model.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/providers/module_providers.dart';
import '../../../core/services/mithdb_sync_service.dart';
import '../../../core/services/timezone_service.dart';
import '../../../core/utils/category_icons.dart';
import '../../../core/widgets/activity_tile.dart';
import '../../../core/widgets/mith_glossy_ui.dart';
import '../../../core/widgets/pillar_radar_card.dart';
import '../../../core/widgets/section_header.dart';
import '../../ai/presentation/ai_assistant_sheet.dart';
import '../../areas/presentation/life_areas_screen.dart';
import '../../calendar/presentation/calendar_screen.dart';
import '../../finance/presentation/transaction_form_sheet.dart';
import '../../fitness/presentation/fitness_screen.dart';
import '../../focus/presentation/focus_screen.dart';
import '../../goals/presentation/goals_reviews_screen.dart';
import '../../habits/data/habits_repository.dart';
import '../../knowledge/presentation/knowledge_screen.dart';
import '../../library/presentation/library_screen.dart';
import '../../more/presentation/modules_page.dart';
import '../../more/presentation/more_screen.dart';
import '../../people/presentation/people_screen.dart';
import '../../search/presentation/global_search_screen.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({
    super.key,
    required this.onNavigateTab,
  });

  final ValueChanged<int> onNavigateTab;

  String _greeting(int hour) {
    if (hour < 12) return 'Good Morning';
    if (hour < 17) return 'Good Afternoon';
    return 'Good Evening';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final db = ref.watch(appDatabaseProvider);
    final dateKey = ref.watch(selectedDateKeyProvider);
    final homeSections = ref.watch(homeSectionsProvider);
    final financeRepo = ref.watch(financeRepositoryProvider);
    final habitsRepo = ref.watch(habitsRepositoryProvider);
    final focusRepo = ref.watch(focusRepositoryProvider);
    final calRepo = ref.watch(calendarRepositoryProvider);
    final libraryRepo = ref.watch(libraryRepositoryProvider);
    final activityRepo = ref.watch(activityRepositoryProvider);
    final syncSvc = ref.watch(mithDbSyncServiceProvider);
    final timerState = ref.watch(focusTimerProvider);
    final tz = TimezoneService.instance;
    final now = tz.now();
    final monthStart = DateTime(now.year, now.month, 1);
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('MithPoint'),
            Text(
              tz.formatDdMmYyyy(tz.parseDateKey(dateKey)),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: cs.onSurfaceVariant,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Mitty (AI)',
            icon: const Icon(LucideIcons.sparkles),
            onPressed: () {
              showModalBottomSheet(
                context: context,
                isScrollControlled: true,
                builder: (_) => AiAssistantSheet(
                  title: 'Mitty — MithOS AI',
                  contextData:
                      'Date: ${tz.formatDdMmYyyy(tz.parseDateKey(dateKey))}',
                  defaultPrompt:
                      'Give me a quick motivating plan for my day.',
                ),
              );
            },
          ),
          IconButton(
            tooltip: 'Calendar',
            icon: const Icon(LucideIcons.calendar_days),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const CalendarScreen()),
              );
            },
          ),
          IconButton(
            tooltip: 'Search',
            icon: const Icon(LucideIcons.search),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const GlobalSearchScreen()),
              );
            },
          ),
          IconButton(
            tooltip: 'More & Settings',
            icon: const Icon(LucideIcons.menu),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const MoreScreen()),
              );
            },
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => syncSvc.syncNow(force: true),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 116),
          children: [
            // 1. MithHQ Hero Command Banner + MithNicle (Left) / MithQuest (Right) Switcher
            StreamBuilder<List<HabitStats>>(
              stream: habitsRepo.watchHabitsWithStats(dateKey),
              builder: (context, habitSnap) {
                final habits = habitSnap.data ?? const <HabitStats>[];
                final doneHabits = habits.where((h) => h.completedToday).length;
                final bestStreak = habits.fold<int>(
                    0, (m, h) => h.currentStreak > m ? h.currentStreak : m);
                return StreamBuilder<List<FocusSession>>(
                  stream: focusRepo.watchSessions(dateKey: dateKey),
                  builder: (context, focusSnap) {
                    final sessions = focusSnap.data ?? const <FocusSession>[];
                    final focusMins = sessions.fold<int>(
                            0, (s, e) => s + e.actualDurationSeconds) ~/
                        60;
                    return MithHeroBanner(
                      badgeText: 'MithOS • ${tz.formatDdMmYyyy(tz.parseDateKey(dateKey))}',
                      title: '${_greeting(now.hour)}, Mithuneesh',
                      subtitle:
                          'MithQuest is your future. MithNicle is your recorded past.',
                      icon: LucideIcons.sparkles,
                      trailing: StreamBuilder<MithDbSyncResult>(
                        stream: syncSvc.statusStream,
                        initialData: syncSvc.currentStatus,
                        builder: (context, syncSnap) {
                          final res = syncSnap.data;
                          final st = res?.state ?? MithDbSyncState.idle;
                          return Tooltip(
                            message: st == MithDbSyncState.error
                                ? (res?.message ?? 'Sync failed — tap to retry')
                                : 'Tap to sync MithDB',
                            child: InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () async {
                                final out = await syncSvc.syncNow(
                                  force: true,
                                  fullPull: st == MithDbSyncState.error,
                                );
                                if (context.mounted &&
                                    out.state == MithDbSyncState.error) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        out.message ?? 'MithDB sync failed',
                                      ),
                                    ),
                                  );
                                }
                              },
                              child: Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: st == MithDbSyncState.error
                                      ? Colors.red.withValues(alpha: 0.35)
                                      : Colors.white.withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Icon(
                                  st == MithDbSyncState.syncing
                                      ? LucideIcons.refresh_cw
                                      : st == MithDbSyncState.offline
                                          ? LucideIcons.cloud_off
                                          : st == MithDbSyncState.error
                                              ? Icons.warning_amber_rounded
                                              : LucideIcons.cloud_check,
                                  size: 18,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                      bottom: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              MithGlassPill(
                                icon: LucideIcons.check_check,
                                label: '$doneHabits/${habits.length} habits',
                                onDarkBanner: true,
                              ),
                              MithGlassPill(
                                icon: LucideIcons.flame,
                                label: '${bestStreak}d streak',
                                onDarkBanner: true,
                              ),
                              MithGlassPill(
                                icon: LucideIcons.clock,
                                label: '${focusMins}m focus',
                                onDarkBanner: true,
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          // Two-Pillar Lifetime Switcher: MithNicle (LEFT) & MithQuest (RIGHT)
                          Row(
                            children: [
                              Expanded(
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(14),
                                  onTap: () => Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) => const MithNicleScreen(),
                                    ),
                                  ),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 12, vertical: 10),
                                    decoration: BoxDecoration(
                                      color:
                                          Colors.white.withValues(alpha: 0.16),
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color:
                                            Colors.white.withValues(alpha: 0.25),
                                      ),
                                    ),
                                    child: const Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Icon(LucideIcons.clock,
                                            size: 15, color: Colors.white),
                                        SizedBox(width: 6),
                                        Flexible(
                                          child: Text(
                                            'MithNicle',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(14),
                                  onTap: () => Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) => const MithQuestScreen(),
                                    ),
                                  ),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 12, vertical: 10),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    child: const Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Icon(LucideIcons.compass,
                                            size: 15,
                                            color: Color(0xFF0866FF)),
                                        SizedBox(width: 6),
                                        Flexible(
                                          child: Text(
                                            'MithQuest',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: Color(0xFF0866FF),
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
            const SizedBox(height: 12),

            // Active focus banner if timer is running
            if (timerState.isActive) ...[
              MithGlossyCard(
                accentBorder: cs.primary.withValues(alpha: 0.45),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const FocusScreen()),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: cs.primary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(LucideIcons.timer, color: cs.primary),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${timerState.label} • ${_formatClock(timerState.isStopwatch ? timerState.elapsedSeconds : timerState.remainingSeconds)}',
                            style: const TextStyle(
                                fontWeight: FontWeight.w800, fontSize: 14),
                          ),
                          Text(
                            timerState.isRunning
                                ? 'Focus timer active'
                                : 'Paused',
                            style: TextStyle(
                                fontSize: 12, color: cs.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                    const Icon(LucideIcons.chevron_right),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],

            // Quick Actions (Expense + Daily Journal)
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => showModalBottomSheet(
                      context: context,
                      isScrollControlled: true,
                      builder: (_) => const TransactionFormSheet(),
                    ),
                    icon: const Icon(LucideIcons.plus, size: 17),
                    label: const Text('Log Expense',
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: () => onNavigateTab(3),
                    icon: const Icon(LucideIcons.notebook_pen, size: 17),
                    label: const Text('Daily Journal',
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
                    avatar: const Icon(LucideIcons.library, size: 16),
                    label: const Text('Library'),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const LibraryScreen()),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ActionChip(
                    avatar: const Icon(LucideIcons.book_open_text, size: 16),
                    label: const Text('Knowledge'),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(
                          builder: (_) => const KnowledgeScreen()),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ActionChip(
                    avatar: const Icon(LucideIcons.users, size: 16),
                    label: const Text('People'),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const PeopleScreen()),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ActionChip(
                    avatar: const Icon(LucideIcons.heart_pulse, size: 16),
                    label: const Text('Health & Fitness'),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const FitnessScreen()),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ActionChip(
                    avatar: const Icon(LucideIcons.wind, size: 16),
                    label: const Text('Focus & Zen'),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const FocusScreen()),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ActionChip(
                    avatar: const Icon(LucideIcons.layout_grid, size: 16),
                    label: const Text('All Modules'),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const ModulesPage()),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // 2. KPI Summary Grid (Today + Month Spend + Library + Focus)
            if (homeSections.contains('spending') ||
                homeSections.contains('focus')) ...[
              Row(
                children: [
                  if (homeSections.contains('spending'))
                    Expanded(
                      child: StreamBuilder<List<Transaction>>(
                        stream: financeRepo.watchTransactions(start: monthStart),
                        builder: (context, monthSnap) {
                          final monthSum =
                              financeRepo.summarize(monthSnap.data ?? const []);
                          final todayTxs = (monthSnap.data ?? const [])
                              .where((t) => t.dateKey == dateKey)
                              .toList();
                          final todaySum = financeRepo.summarize(todayTxs);
                          return _OverviewCard(
                            icon: LucideIcons.indian_rupee,
                            title: 'Spend (Today / Mo)',
                            value:
                                '₹${(todaySum.expenseMinor / 100).toStringAsFixed(0)}',
                            subtitle:
                                'Mo: ₹${(monthSum.expenseMinor / 100).toStringAsFixed(0)} • Net ₹${(monthSum.netMinor / 100).toStringAsFixed(0)}',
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
                      child: StreamBuilder<List<LibraryItem>>(
                        stream: libraryRepo.watchItems(),
                        builder: (context, libSnap) {
                          final libCount = (libSnap.data ?? const []).length;
                          return _OverviewCard(
                            icon: LucideIcons.library,
                            title: 'Library Vault',
                            value: '$libCount',
                            subtitle: 'Books, Movies, Shows & Vinyl',
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                  builder: (_) => const LibraryScreen()),
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
            ],

            // 3. Dynamic 5-Pillar Radar Chart with single-line clickable Pillar buttons
            PillarRadarCard(
              db: db,
              compact: true,
              onOpenPillar: (pillarName) => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) =>
                      LifeAreaDetailScreen(initialPillar: pillarName),
                ),
              ),
            ),
            const SizedBox(height: 14),

            // 4. Quick Habit Completion
            if (homeSections.contains('habits')) ...[
              StreamBuilder<List<HabitStats>>(
                stream: habitsRepo.watchHabitsWithStats(dateKey),
                builder: (context, snap) {
                  final habits = snap.data ?? const [];
                  final doneCount = habits.where((h) => h.completedToday).length;
                  return MithGlossyCard(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Habits Today ($doneCount/${habits.length})',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w800, fontSize: 15),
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
                            children: habits.take(8).map((h) {
                              final c = CategoryIcons.parseHex(
                                  h.habit.colorHex, cs.primary);
                              return FilterChip(
                                avatar: CircleAvatar(
                                  backgroundColor: c,
                                  radius: 5,
                                ),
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
                    child: MithGlossyCard(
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
                                      fontWeight: FontWeight.w800,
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
                                  Icon(LucideIcons.calendar,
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
                  );
                },
              ),
            ],

            // Quick Journal Access
            if (homeSections.contains('journal')) ...[
              MithGlossyCard(
                padding: EdgeInsets.zero,
                onTap: () => onNavigateTab(3),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: cs.primary.withValues(alpha: 0.12),
                    child: Icon(LucideIcons.book_open, color: cs.primary),
                  ),
                  title: const Text('Daily Journal & Memory Log',
                      style: TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: const Text(
                      'Review writing, meals, wardrobe & auto-collected day logs'),
                  trailing: const Icon(LucideIcons.chevron_right),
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
                    return MithGlossyCard(
                      padding: const EdgeInsets.all(18),
                      child: Text(
                        'Your day is a blank canvas. Record a transaction, complete a habit, finish a focus session, or write a journal entry.',
                        style: TextStyle(color: cs.onSurfaceVariant),
                      ),
                    );
                  }
                  return MithGlossyCard(
                    padding: EdgeInsets.zero,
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
    return MithGlossyCard(
      padding: const EdgeInsets.all(14),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 17, color: cs.primary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: cs.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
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
    );
  }
}
