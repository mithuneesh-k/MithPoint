import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/providers/module_providers.dart';
import '../../../core/services/timezone_service.dart';
import '../../../core/widgets/mith_glossy_ui.dart';
import '../../../core/widgets/pillar_radar_card.dart';
import '../../areas/presentation/life_areas_screen.dart';
import '../../habits/data/category_repository.dart';
import '../../habits/presentation/category_improvement_zone.dart';

class ReportsScreen extends ConsumerWidget {
  const ReportsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final financeRepo = ref.watch(financeRepositoryProvider);
    final habitsRepo = ref.watch(habitsRepositoryProvider);
    final focusRepo = ref.watch(focusRepositoryProvider);
    final journalRepo = ref.watch(journalRepositoryProvider);
    final todayKey = ref.watch(selectedDateKeyProvider);
    final now = TimezoneService.instance.now();
    final monthStart = DateTime(now.year, now.month, 1);

    return Scaffold(
      appBar: AppBar(title: const Text('Cross-Module Reports')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          PillarRadarCard(
            db: ref.watch(appDatabaseProvider),
            onOpenPillar: (p) => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => LifeAreaDetailScreen(initialPillar: p),
              ),
            ),
          ),
          const SizedBox(height: 12),
          StreamBuilder<List<Transaction>>(
            stream: financeRepo.watchTransactions(start: monthStart),
            builder: (context, snap) {
              final s = financeRepo.summarize(snap.data ?? const []);
              return _ReportCard(
                icon: LucideIcons.indian_rupee,
                title: 'This Month\'s Finance',
                metrics: [
                  ('Income', '₹${(s.incomeMinor / 100).toStringAsFixed(0)}'),
                  ('Expense', '₹${(s.expenseMinor / 100).toStringAsFixed(0)}'),
                  ('Net', '₹${(s.netMinor / 100).toStringAsFixed(0)}'),
                ],
              );
            },
          ),
          const SizedBox(height: 12),
          StreamBuilder(
            stream: habitsRepo.watchHabitsWithStats(todayKey),
            builder: (context, snap) {
              final stats = snap.data ?? const [];
              final totalCompletions =
                  stats.fold<int>(0, (sum, h) => sum + h.totalCompletions);
              final bestStreak = stats.fold<int>(
                  0, (m, h) => h.longestStreak > m ? h.longestStreak : m);
              return _ReportCard(
                icon: LucideIcons.repeat,
                title: 'Habits Overview',
                metrics: [
                  ('Active Habits', '${stats.length}'),
                  ('Completions', '$totalCompletions'),
                  ('Best Streak', '${bestStreak}d'),
                ],
              );
            },
          ),
          const SizedBox(height: 12),
          StreamBuilder<List<FocusSession>>(
            stream: focusRepo.watchSessions(),
            builder: (context, snap) {
              final sessions = snap.data ?? const [];
              final totalMins = sessions.fold<int>(
                      0, (s, e) => s + e.actualDurationSeconds) ~/
                  60;
              return _ReportCard(
                icon: LucideIcons.timer,
                title: 'Focus & Time',
                metrics: [
                  ('Sessions', '${sessions.length}'),
                  ('Total Time', '${totalMins}m'),
                  (
                    'Avg Session',
                    sessions.isEmpty
                        ? '0m'
                        : '${(totalMins / sessions.length).round()}m'
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 12),
          StreamBuilder<List<JournalEntry>>(
            stream: journalRepo.watchAllEntries(),
            builder: (context, snap) {
              final entries = snap.data ?? const [];
              final moods = entries
                  .where((e) => e.mood != null)
                  .map((e) => e.mood!)
                  .toList();
              final avgMood = moods.isEmpty
                  ? '-'
                  : (moods.reduce((a, b) => a + b) / moods.length)
                      .toStringAsFixed(1);
              return _ReportCard(
                icon: LucideIcons.book_open,
                title: 'Journal & Wellbeing',
                metrics: [
                  ('Entries', '${entries.length}'),
                  ('Avg Mood', '$avgMood / 10'),
                  (
                    'Reflections',
                    '${entries.where((e) => e.isDailyReflection).length}'
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 12),
          StreamBuilder<List<CategoryZoneAnalytics>>(
            stream: ref
                .watch(categoryRepositoryProvider)
                .watchCategoryZoneAnalytics(todayKey),
            builder: (context, snap) {
              final zones = (snap.data ?? const [])
                  .where((z) => z.hasAnyActivity)
                  .toList();
              if (zones.isEmpty) return const SizedBox.shrink();
              final top = zones.first;
              final avgScore = (zones.fold<int>(0, (s, z) => s + z.zoneScore) /
                      zones.length)
                  .round();
              return Card(
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => Scaffold(
                        appBar: AppBar(title: const Text('Improvement Zones')),
                        body: CategoryImprovementZone(activeDateKey: todayKey),
                      ),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(LucideIcons.chart_line,
                                color: Theme.of(context).colorScheme.primary,
                                size: 20),
                            const SizedBox(width: 8),
                            const Text(
                              'Category Improvement Zones',
                              style: TextStyle(
                                  fontWeight: FontWeight.w700, fontSize: 16),
                            ),
                            const Spacer(),
                            const Icon(LucideIcons.chevron_right),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            ('Active Zones', '${zones.length}'),
                            ('Avg Score', '$avgScore%'),
                            ('Top Zone', top.category.name),
                          ]
                              .map(
                                (m) => Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(m.$1,
                                          style: TextStyle(
                                              fontSize: 12,
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .onSurfaceVariant)),
                                      const SizedBox(height: 2),
                                      Text(m.$2,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                              fontSize: 18,
                                              fontWeight: FontWeight.w800)),
                                    ],
                                  ),
                                ),
                              )
                              .toList(),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _ReportCard extends StatelessWidget {
  const _ReportCard({
    required this.icon,
    required this.title,
    required this.metrics,
  });

  final IconData icon;
  final String title;
  final List<(String, String)> metrics;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return MithGlossyCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: cs.primary, size: 20),
              const SizedBox(width: 8),
              Text(title,
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, fontSize: 16)),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: metrics
                .map(
                  (m) => Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(m.$1,
                            style: TextStyle(
                                fontSize: 12, color: cs.onSurfaceVariant)),
                        const SizedBox(height: 2),
                        Text(m.$2,
                            style: const TextStyle(
                                fontSize: 18, fontWeight: FontWeight.w800)),
                      ],
                    ),
                  ),
                )
                .toList(),
          ),
        ],
      ),
    );
  }
}
