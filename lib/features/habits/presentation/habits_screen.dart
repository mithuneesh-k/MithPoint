import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/providers/core_providers.dart';
import '../../../core/providers/module_providers.dart';
import '../../../core/services/timezone_service.dart';
import '../../../core/widgets/empty_state.dart';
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

class _HabitsList extends StatelessWidget {
  const _HabitsList({
    required this.repo,
    required this.activeDateKey,
    required this.cs,
  });

  final HabitsRepository repo;
  final String activeDateKey;
  final ColorScheme cs;

  @override
  Widget build(BuildContext context) {
    final tz = TimezoneService.instance;
    final anchor = tz.parseDateKey(activeDateKey);
    final last7 = List.generate(
      7,
      (i) => tz.dateKeyFor(anchor.subtract(Duration(days: 6 - i))),
    );

    return StreamBuilder<List<HabitStats>>(
      stream: repo.watchHabitsWithStats(activeDateKey),
      builder: (context, snap) {
        final stats = snap.data ?? const [];
        if (stats.isEmpty) {
          return const EmptyState(
            icon: Icons.repeat_rounded,
            title: 'No habits yet',
            subtitle: 'Tap + New Habit to create binary or measurable habits.',
          );
        }

        final doneCount = stats.where((s) => s.completedToday).length;
        final pct = ((doneCount / stats.length) * 100).round();

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
          children: [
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
