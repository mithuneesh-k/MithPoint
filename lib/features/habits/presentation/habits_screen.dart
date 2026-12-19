import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/providers/core_providers.dart';
import '../../../core/providers/module_providers.dart';
import '../../../core/services/timezone_service.dart';
import '../../../core/utils/category_icons.dart';
import '../../../core/widgets/empty_state.dart';
import '../../focus/presentation/focus_screen.dart';
import '../data/habits_repository.dart';
import 'habit_form_sheet.dart';

class HabitsScreen extends ConsumerStatefulWidget {
  const HabitsScreen({super.key});

  @override
  ConsumerState<HabitsScreen> createState() => _HabitsScreenState();
}

class _HabitsScreenState extends ConsumerState<HabitsScreen> {
  String _tab = 'habits'; // habits, stats

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(habitsRepositoryProvider);
    final activeDateKey = ref.watch(selectedDateKeyProvider);
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Habits')),
      floatingActionButton: _tab == 'stats'
          ? null
          : FloatingActionButton.extended(
              onPressed: () {
                showModalBottomSheet(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => const HabitFormSheet(),
                );
              },
              icon: const Icon(Icons.add_rounded),
              label: const Text('New Habit'),
            ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: SegmentedButton<String>(
              segments: const [
                ButtonSegment(
                  value: 'habits',
                  label: Text('Today & Habits'),
                  icon: Icon(Icons.repeat_rounded, size: 18),
                ),
                ButtonSegment(
                  value: 'stats',
                  label: Text('Stats & History'),
                  icon: Icon(Icons.bar_chart_rounded, size: 18),
                ),
              ],
              selected: {_tab},
              onSelectionChanged: (s) => setState(() => _tab = s.first),
            ),
          ),
          Expanded(
            child: _tab == 'stats'
                ? _HabitsStatsView(repo: repo, activeDateKey: activeDateKey)
                : _HabitsList(
                    repo: repo,
                    activeDateKey: activeDateKey,
                    cs: cs,
                  ),
          ),
        ],
      ),
    );
  }
}

class _HabitsList extends StatefulWidget {
  const _HabitsList({
    required this.repo,
    required this.activeDateKey,
    required this.cs,
  });

  final HabitsRepository repo;
  final String activeDateKey;
  final ColorScheme cs;

  @override
  State<_HabitsList> createState() => _HabitsListState();
}

class _HabitsListState extends State<_HabitsList> {
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final repo = widget.repo;
    final activeDateKey = widget.activeDateKey;
    final cs = widget.cs;
    final tz = TimezoneService.instance;
    final anchor = tz.parseDateKey(activeDateKey);
    final last7 = List.generate(
      7,
      (i) => tz.dateKeyFor(anchor.subtract(Duration(days: 6 - i))),
    );

    return StreamBuilder<List<HabitStats>>(
      stream: repo.watchHabitsWithStats(activeDateKey),
      builder: (context, snap) {
        final allStats = snap.data ?? const [];
        if (allStats.isEmpty) {
          return const EmptyState(
            icon: Icons.repeat_rounded,
            title: 'No habits yet',
            subtitle: 'Tap + New Habit to create binary or measurable habits.',
          );
        }

        final q = _search.trim().toLowerCase();
        final stats = q.isEmpty
            ? allStats
            : allStats
                .where((s) =>
                    s.habit.name.toLowerCase().contains(q) ||
                    s.habit.categoryName.toLowerCase().contains(q))
                .toList();

        final doneCount = allStats.where((s) => s.completedToday).length;
        final pct = ((doneCount / allStats.length) * 100).round();

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
          children: [
            TextField(
              decoration: const InputDecoration(
                hintText: 'Search habits...',
                prefixIcon: Icon(Icons.search_rounded, size: 18),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _search = v),
            ),
            const SizedBox(height: 10),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          'Completion: $doneCount / ${stats.length} ($pct%)',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        const Spacer(),
                        Text(
                          tz.formatDisplayDate(activeDateKey),
                          style: TextStyle(
                              fontSize: 12, color: cs.onSurfaceVariant),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    LinearProgressIndicator(
                      value: stats.isEmpty ? 0 : doneCount / stats.length,
                      borderRadius: BorderRadius.circular(8),
                      minHeight: 8,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            for (final s in stats)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _HabitCard(
                  stat: s,
                  repo: repo,
                  activeDateKey: activeDateKey,
                  last7: last7,
                ),
              ),
          ],
        );
      },
    );
  }
}

class _HabitCard extends StatelessWidget {
  const _HabitCard({
    required this.stat,
    required this.repo,
    required this.activeDateKey,
    required this.last7,
  });

  final HabitStats stat;
  final HabitsRepository repo;
  final String activeDateKey;
  final List<String> last7;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tz = TimezoneService.instance;
    final h = stat.habit;
    final accent = _parseColor(h.colorHex, cs.primary);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => repo.toggleHabitCompletion(
                    habitId: h.id,
                    dateKey: activeDateKey,
                  ),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: stat.completedToday
                          ? accent
                          : cs.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      stat.completedToday
                          ? Icons.check_rounded
                          : _iconFor(h.iconName),
                      color: stat.completedToday ? Colors.white : accent,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        h.name,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15.5,
                        ),
                      ),
                      Row(
                        children: [
                          Text(
                            '${h.categoryName} • ',
                            style: TextStyle(
                              color: cs.onSurfaceVariant,
                              fontSize: 12.5,
                            ),
                          ),
                          Icon(
                            Icons.local_fire_department_rounded,
                            size: 14,
                            color: cs.primary,
                          ),
                          const SizedBox(width: 2),
                          Expanded(
                            child: Text(
                              '${stat.currentStreak}d streak (best ${stat.longestStreak}d)',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: cs.onSurfaceVariant,
                                fontSize: 12.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Consumer(
                  builder: (context, ref, _) => PopupMenuButton<String>(
                    onSelected: (v) {
                      if (v == 'focus') {
                        ref
                            .read(focusTimerProvider.notifier)
                            .configure(label: h.name);
                        Navigator.of(context).push(
                          MaterialPageRoute(
                              builder: (_) => const FocusScreen()),
                        );
                      } else if (v == 'edit') {
                        showModalBottomSheet(
                          context: context,
                          isScrollControlled: true,
                          builder: (_) => HabitFormSheet(existing: h),
                        );
                      } else if (v == 'delete') {
                        repo.deleteHabit(h.id);
                      }
                    },
                    itemBuilder: (_) => [
                      const PopupMenuItem(
                          value: 'focus',
                          child: Text('Start Focus Session')),
                      const PopupMenuItem(value: 'edit', child: Text('Edit')),
                      if (!h.isSystemWater)
                        const PopupMenuItem(
                            value: 'delete', child: Text('Delete')),
                    ],
                  ),
                ),
              ],
            ),
            if (stat.isMeasurable) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: LinearProgressIndicator(
                      value: stat.todayRatio,
                      color: accent,
                      borderRadius: BorderRadius.circular(8),
                      minHeight: 8,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    '${stat.todayProgress} / ${h.targetValue} ${h.unit}',
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 12.5),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                children: [
                  if (h.isSystemWater) ...[
                    for (final ml in [250, 500])
                      ActionChip(
                        label: Text('+$ml ml'),
                        onPressed: () => repo.addWater(activeDateKey, ml),
                      ),
                  ] else ...[
                    for (final step in [1, 5, 10])
                      ActionChip(
                        label: Text('+$step ${h.unit}'),
                        onPressed: () => repo.addMeasurableDelta(
                          habitId: h.id,
                          dateKey: activeDateKey,
                          delta: step,
                        ),
                      ),
                  ],
                  ActionChip(
                    label: const Text('Set'),
                    onPressed: () => _promptCustomProgress(context),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: last7.map((key) {
                final done = stat.completedDateKeys.contains(key);
                final dt = tz.parseDateKey(key);
                return InkWell(
                  onTap: stat.isMeasurable
                      ? null
                      : () => repo.toggleHabitCompletion(
                            habitId: h.id,
                            dateKey: key,
                          ),
                  borderRadius: BorderRadius.circular(8),
                  child: Column(
                    children: [
                      Text(
                        DateFormat('E').format(dt).substring(0, 1),
                        style: TextStyle(
                            fontSize: 11, color: cs.onSurfaceVariant),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(
                          color: done
                              ? accent
                              : cs.surfaceContainerHighest
                                  .withValues(alpha: 0.55),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: done
                            ? const Icon(Icons.check,
                                size: 14, color: Colors.white)
                            : null,
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _promptCustomProgress(BuildContext context) async {
    final ctrl = TextEditingController(text: '${stat.todayProgress}');
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${stat.habit.name} (${stat.habit.unit})'),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: 'Progress (${stat.habit.unit})',
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              final val = int.tryParse(ctrl.text.trim());
              if (val == null) return;
              await repo.setMeasurableProgress(
                habitId: stat.habit.id,
                dateKey: activeDateKey,
                progressValue: val,
              );
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Color _parseColor(String hex, Color fallback) {
    try {
      return Color(int.parse('0xFF${hex.replaceAll('#', '')}'));
    } catch (_) {
      return fallback;
    }
  }

  IconData _iconFor(String name) => CategoryIcons.forName(name);
}

class _HabitsStatsView extends ConsumerWidget {
  const _HabitsStatsView({
    required this.repo,
    required this.activeDateKey,
  });

  final HabitsRepository repo;
  final String activeDateKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    final tz = TimezoneService.instance;
    final anchor = tz.parseDateKey(activeDateKey);
    final last7 = List.generate(
      7,
      (i) => tz.dateKeyFor(anchor.subtract(Duration(days: 6 - i))),
    );
    final monthPrefix = activeDateKey.substring(0, 7); // YYYY-MM

    return StreamBuilder<List<HabitStats>>(
      stream: repo.watchHabitsWithStats(activeDateKey),
      builder: (context, snap) {
        final stats = snap.data ?? const [];
        if (stats.isEmpty) {
          return const EmptyState(
            icon: Icons.bar_chart_rounded,
            title: 'No habit statistics yet',
            subtitle: 'Create habits and check them off to see progress.',
          );
        }

        final dailyCounts = [
          for (final key in last7)
            stats.where((s) => s.completedDateKeys.contains(key)).length
        ];

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: CalendarDatePicker(
                initialDate: anchor,
                firstDate: DateTime(2020),
                lastDate: DateTime(2035),
                onDateChanged: (dt) {
                  ref.read(selectedDateKeyProvider.notifier).state =
                      tz.dateKeyFor(dt);
                },
              ),
            ),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Weekly Completions',
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      height: 160,
                      child: BarChart(
                        BarChartData(
                          alignment: BarChartAlignment.spaceAround,
                          maxY: (stats.length + 1).toDouble(),
                          titlesData: FlTitlesData(
                            topTitles: const AxisTitles(
                                sideTitles: SideTitles(showTitles: false)),
                            rightTitles: const AxisTitles(
                                sideTitles: SideTitles(showTitles: false)),
                            bottomTitles: AxisTitles(
                              sideTitles: SideTitles(
                                showTitles: true,
                                getTitlesWidget: (val, _) {
                                  final idx = val.toInt();
                                  if (idx < 0 || idx >= last7.length) {
                                    return const SizedBox.shrink();
                                  }
                                  final dt = tz.parseDateKey(last7[idx]);
                                  return Text(
                                    DateFormat('E').format(dt).substring(0, 2),
                                    style: const TextStyle(fontSize: 11),
                                  );
                                },
                              ),
                            ),
                          ),
                          borderData: FlBorderData(show: false),
                          barGroups: List.generate(7, (i) {
                            return BarChartGroupData(
                              x: i,
                              barRods: [
                                BarChartRodData(
                                  toY: dailyCounts[i].toDouble(),
                                  color: cs.primary,
                                  width: 18,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                              ],
                            );
                          }),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            for (final s in stats)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Card(
                  child: ListTile(
                    title: Text(s.habit.name,
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text(
                      'This month: ${s.completedDateKeys.where((k) => k.startsWith(monthPrefix)).length}d • Current: ${s.currentStreak}d • Best: ${s.longestStreak}d',
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
