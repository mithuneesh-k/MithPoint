import 'dart:convert';

import 'package:drift/drift.dart' show BooleanExpressionOperators, OrderingTerm, Value;
import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/providers/module_providers.dart';
import '../../../core/services/mithdb_sync_service.dart';
import '../../../core/widgets/mith_glossy_ui.dart';
import '../../fitness/presentation/fitness_screen.dart';
import '../../focus/presentation/focus_screen.dart';
import '../../goals/presentation/goals_reviews_screen.dart';
import '../../habits/data/habits_repository.dart';
import '../../knowledge/presentation/knowledge_screen.dart';
import '../../library/presentation/library_screen.dart';
import '../../map/presentation/world_map_screen.dart';
import '../../people/presentation/people_screen.dart';
import '../../travel/presentation/travel_hub_screen.dart';

class LifeAreasStripWidget extends ConsumerWidget {
  const LifeAreasStripWidget({super.key, this.onNavigateTab});

  final ValueChanged<int>? onNavigateTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final db = ref.watch(appDatabaseProvider);
    final habitsRepo = ref.watch(habitsRepositoryProvider);
    final dateKey = ref.watch(selectedDateKeyProvider);
    final cs = Theme.of(context).colorScheme;

    return StreamBuilder<List<HabitStats>>(
      stream: habitsRepo.watchHabitsWithStats(dateKey),
      builder: (context, hSnap) {
        final habits = hSnap.data ?? const <HabitStats>[];
        return StreamBuilder<List<Goal>>(
          stream: db.select(db.goals).watch(),
          builder: (context, gSnap) {
            final allGoals = gSnap.data ?? const <Goal>[];
            final activeIds = {
              for (final g in allGoals)
                if (g.status != 'archived') g.id,
            };

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '5-PILLAR LIFE AREAS',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.8,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const LifeAreaDetailScreen(
                              initialPillar: 'Body',
                            ),
                          ),
                        );
                      },
                      child: const Text('All 5 Areas →'),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final cardW = (constraints.maxWidth - 10) / 2;
                    return Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        for (var idx = 0; idx < MithPillars.all.length; idx++)
                          Builder(builder: (context) {
                            final p = MithPillars.all[idx];
                            final pHabits = habits.where((hs) {
                              final resolved = MithPillars.resolveFromName(
                                hs.habit.categoryName,
                              );
                              return resolved == p.name;
                            }).toList();
                            final doneCount =
                                pHabits.where((x) => x.completedToday).length;
                            final pQuests = allGoals.where((g) {
                              if (g.status == 'archived' ||
                                  g.status == 'completed') {
                                return false;
                              }
                              if (g.parentGoalId != null &&
                                  activeIds
                                      .contains(g.parentGoalId!.trim())) {
                                return false;
                              }
                              return MithPillars.resolveFromName(g.pillar) ==
                                  p.name;
                            }).length;

                            final isLastOdd = idx == 4;
                            return InkWell(
                              borderRadius: BorderRadius.circular(18),
                              onTap: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => LifeAreaDetailScreen(
                                      initialPillar: p.name,
                                    ),
                                  ),
                                );
                              },
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(18),
                                child: Container(
                                  width: isLastOdd
                                      ? constraints.maxWidth
                                      : cardW,
                                  decoration: BoxDecoration(
                                    color: cs.surface,
                                    borderRadius: BorderRadius.circular(18),
                                    border: Border.all(
                                      color: cs.outlineVariant,
                                      width: 1,
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Container(
                                        height: 3.5,
                                        width: double.infinity,
                                        color: p.color,
                                      ),
                                      Padding(
                                        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Icon(
                                                  _pillarIcon(p.name),
                                                  size: 18,
                                                  color: p.color,
                                                ),
                                                const SizedBox(width: 6),
                                                Expanded(
                                                  child: Text(
                                                    p.name,
                                                    style: const TextStyle(
                                                      fontWeight: FontWeight.w800,
                                                      fontSize: 14.5,
                                                    ),
                                                  ),
                                                ),
                                                Icon(
                                                  LucideIcons.chevron_right,
                                                  size: 15,
                                                  color: cs.onSurfaceVariant,
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 4),
                                    Text(
                                      _pillarSubtitle(p.name),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: cs.onSurfaceVariant,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 4,
                                      children: [
                                        MithGlassPill(
                                          label:
                                              '$doneCount/${pHabits.length} habits',
                                          color: p.color,
                                        ),
                                        MithGlassPill(
                                          label: '$pQuests quests',
                                          color: cs.primary,
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                          }),
                      ],
                    );
                  },
                ),
              ],
            );
          },
        );
      },
    );
  }
}

IconData _pillarIcon(String name) {
  switch (name) {
    case 'Body':
      return LucideIcons.activity;
    case 'Mind':
      return LucideIcons.brain;
    case 'Career':
      return LucideIcons.briefcase;
    case 'Heart':
      return LucideIcons.heart;
    default:
      return LucideIcons.compass;
  }
}

String _pillarSubtitle(String name) {
  switch (name) {
    case 'Body':
      return 'Health, Sleep, Water & Fitness';
    case 'Mind':
      return 'Knowledge, Library, Focus';
    case 'Career':
      return 'Projects, Career MithQuest';
    case 'Heart':
      return 'People, Relationships & Service';
    default:
      return 'Journal, Finance & Life';
  }
}

class LifeAreaDetailScreen extends ConsumerStatefulWidget {
  const LifeAreaDetailScreen({
    super.key,
    required this.initialPillar,
  });

  final String initialPillar;

  @override
  ConsumerState<LifeAreaDetailScreen> createState() =>
      _LifeAreaDetailScreenState();
}

class _LifeAreaDetailScreenState extends ConsumerState<LifeAreaDetailScreen> {
  late String _pillar;

  @override
  void initState() {
    super.initState();
    _pillar = widget.initialPillar;
  }

  Future<void> _adjustWater(int deltaMl, String dateKey) async {
    final habitsRepo = ref.read(habitsRepositoryProvider);
    final db = ref.read(appDatabaseProvider);
    final existing = await (db.select(db.habitCompletions)
          ..where((c) =>
              c.habitId.equals('habit_water_target') &
              c.dateKey.equals(dateKey)))
        .getSingleOrNull();
    final cur = existing?.progressValue ?? 0;
    final next = (cur + deltaMl).clamp(0, 6000);
    await habitsRepo.setMeasurableProgress(
      habitId: 'habit_water_target',
      dateKey: dateKey,
      progressValue: next,
    );
    ref.read(mithDbSyncServiceProvider).scheduleSync();
  }

  @override
  Widget build(BuildContext context) {
    final db = ref.watch(appDatabaseProvider);
    final habitsRepo = ref.watch(habitsRepositoryProvider);
    final dateKey = ref.watch(selectedDateKeyProvider);
    final cs = Theme.of(context).colorScheme;
    final pMeta = MithPillars.byName(_pillar);

    return Scaffold(
      appBar: AppBar(
        title: Text('Life Area · $_pillar'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
        children: [
          // 5-Pillar switcher strip
          SizedBox(
            height: 40,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: MithPillars.all.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, idx) {
                final pm = MithPillars.all[idx];
                final active = pm.name == _pillar;
                return ChoiceChip(
                  selected: active,
                  label: Text(pm.name),
                  avatar: Icon(
                    _pillarIcon(pm.name),
                    size: 16,
                    color: active ? Colors.white : pm.color,
                  ),
                  onSelected: (_) => setState(() => _pillar = pm.name),
                );
              },
            ),
          ),
          const SizedBox(height: 14),

          // BODY: Interactive Water Intake + Sleep & Workouts + Full Health Hub
          if (_pillar == 'Body') ...[
            StreamBuilder<List<HabitCompletion>>(
              stream: (db.select(db.habitCompletions)
                    ..where((c) =>
                        c.habitId.equals('habit_water_target') &
                        c.dateKey.equals(dateKey)))
                  .watch(),
              builder: (_, wSnap) {
                final ml = wSnap.data?.firstOrNull?.progressValue ?? 0;
                final pct = (ml / 2500).clamp(0.0, 1.0);
                return MithGlossyCard(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Row(
                              children: [
                                Icon(LucideIcons.droplets,
                                    size: 18, color: Color(0xFF0288D1)),
                                SizedBox(width: 8),
                                Text(
                                  'Hydration Today',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 14,
                                  ),
                                ),
                              ],
                            ),
                            Text(
                              '$ml / 2500 ml',
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 13,
                                color: Color(0xFF0288D1),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        LinearProgressIndicator(
                          value: pct,
                          minHeight: 8,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          children: [
                            ActionChip(
                              label: const Text('-250 ml'),
                              onPressed: () => _adjustWater(-250, dateKey),
                            ),
                            FilledButton.tonal(
                              onPressed: () => _adjustWater(250, dateKey),
                              child: const Text('+250 ml'),
                            ),
                            FilledButton.tonal(
                              onPressed: () => _adjustWater(500, dateKey),
                              child: const Text('+500 ml'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 10),
            MithGlossyCard(
              child: ListTile(
                leading: Icon(LucideIcons.heart_pulse, color: pMeta.color),
                title: const Text(
                  'Sleep, Workouts, Food & Health Issues',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                subtitle: const Text(
                  'Open full Body tracker, workouts & health logs',
                ),
                trailing: const Icon(LucideIcons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const FitnessScreen()),
                ),
              ),
            ),
          ],

          // MIND: Knowledge + Library Needles + Focus
          if (_pillar == 'Mind') ...[
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                ActionChip(
                  avatar: const Icon(LucideIcons.book_open, size: 16),
                  label: const Text('Knowledge'),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const KnowledgeScreen()),
                  ),
                ),
                ActionChip(
                  avatar: const Icon(LucideIcons.library, size: 16),
                  label: const Text('Library & Needles'),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const LibraryScreen()),
                  ),
                ),
                ActionChip(
                  avatar: const Icon(LucideIcons.clock, size: 16),
                  label: const Text('Focus & Zen'),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const FocusScreen()),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            StreamBuilder<List<LibraryItem>>(
              stream: (db.select(db.libraryItems)
                    ..orderBy([(i) => OrderingTerm.desc(i.updatedAt)]))
                  .watch(),
              builder: (_, snap) {
                final items = (snap.data ?? const <LibraryItem>[])
                    .where((i) {
                      try {
                        final needles =
                            (jsonDecode(i.needlesJson) as List?) ?? const [];
                        return needles.isNotEmpty ||
                            (i.personalRating ?? 0) > 0;
                      } catch (_) {
                        return (i.personalRating ?? 0) > 0;
                      }
                    })
                    .take(5)
                    .toList();
                if (items.isEmpty) return const SizedBox.shrink();
                return MithGlossyCard(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Recent Needles & Rated Items',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13.5,
                          ),
                        ),
                        const SizedBox(height: 8),
                        for (final it in items)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 3),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    it.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                ),
                                if ((it.personalRating ?? 0) > 0)
                                  Text(
                                    '★ ${it.personalRating}/5',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.amber.shade800,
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

          // CAREER
          if (_pillar == 'Career') ...[
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                ActionChip(
                  avatar: const Icon(LucideIcons.map_pin, size: 16),
                  label: const Text('Travel & Places'),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const TravelHubScreen()),
                  ),
                ),
                ActionChip(
                  avatar: const Icon(LucideIcons.globe, size: 16),
                  label: const Text('World Map'),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const WorldMapScreen()),
                  ),
                ),
                ActionChip(
                  avatar: const Icon(LucideIcons.compass, size: 16),
                  label: const Text('MithQuest'),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const MithQuestScreen()),
                  ),
                ),
                ActionChip(
                  avatar: const Icon(LucideIcons.clock, size: 16),
                  label: const Text('Deep Work Focus'),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const FocusScreen()),
                  ),
                ),
                ActionChip(
                  avatar: const Icon(LucideIcons.book_open, size: 16),
                  label: const Text('Career Knowledge'),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const KnowledgeScreen()),
                  ),
                ),
              ],
            ),
          ],

          // HEART: People CRM + Pending Follow-ups toggleable inline
          if (_pillar == 'Heart') ...[
            MithGlossyCard(
              child: ListTile(
                leading: Icon(LucideIcons.users, color: pMeta.color),
                title: const Text(
                  'People & Relationships CRM',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                subtitle: const Text(
                  'Contacts, follow-ups & relationship context',
                ),
                trailing: const Icon(LucideIcons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const PeopleScreen()),
                ),
              ),
            ),
            const SizedBox(height: 10),
            StreamBuilder<List<PersonFollowup>>(
              stream: (db.select(db.personFollowups)
                    ..where((f) => f.isCompleted.equals(false)))
                  .watch(),
              builder: (_, fSnap) {
                final fups = (fSnap.data ?? const <PersonFollowup>[])
                    .take(5)
                    .toList();
                if (fups.isEmpty) return const SizedBox.shrink();
                return MithGlossyCard(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Pending Follow-ups (${fups.length})',
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13.5,
                          ),
                        ),
                        const SizedBox(height: 6),
                        for (final fu in fups)
                          CheckboxListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            value: fu.isCompleted,
                            title: Text(fu.note,
                                style: const TextStyle(fontSize: 12.5)),
                            subtitle: Text(
                                '${fu.dueDate.day.toString().padLeft(2, '0')}-${fu.dueDate.month.toString().padLeft(2, '0')}-${fu.dueDate.year}',
                                style: const TextStyle(fontSize: 11)),
                            onChanged: (v) async {
                              await (db.update(db.personFollowups)
                                    ..where((x) => x.id.equals(fu.id)))
                                  .write(PersonFollowupsCompanion(
                                isCompleted: Value(v ?? true),
                                updatedAt: Value(DateTime.now().toUtc()),
                              ));
                              ref
                                  .read(mithDbSyncServiceProvider)
                                  .scheduleSync();
                            },
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ],

          // LIFE
          if (_pillar == 'Life') ...[
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                ActionChip(
                  avatar: const Icon(LucideIcons.map_pin, size: 16),
                  label: const Text('Travel & Places'),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const TravelHubScreen()),
                  ),
                ),
                ActionChip(
                  avatar: const Icon(LucideIcons.globe, size: 16),
                  label: const Text('World Map'),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const WorldMapScreen()),
                  ),
                ),
                ActionChip(
                  avatar: const Icon(LucideIcons.compass, size: 16),
                  label: const Text('MithQuest'),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const MithQuestScreen()),
                  ),
                ),
                ActionChip(
                  avatar: const Icon(LucideIcons.book_open, size: 16),
                  label: const Text('Library'),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const LibraryScreen()),
                  ),
                ),
              ],
            ),
          ],

          const SizedBox(height: 14),

          // Automatically Pulled MithQuest Goals / Commitments for this Pillar
          StreamBuilder<List<Goal>>(
            stream: (db.select(db.goals)
                  ..orderBy([(g) => OrderingTerm.desc(g.updatedAt)]))
                .watch(),
            builder: (_, gSnap) {
              final allGoals = gSnap.data ?? const <Goal>[];
              final activeIds = {
                for (final g in allGoals)
                  if (g.status != 'archived') g.id,
              };
              final quests = allGoals.where((g) {
                if (g.status == 'archived') return false;
                if (g.parentGoalId != null &&
                    activeIds.contains(g.parentGoalId!.trim())) {
                  return false;
                }
                return (MithPillars.resolveFromName(g.pillar) ?? 'Life') ==
                    _pillar;
              }).toList();

              return MithGlossyCard(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '$_pillar MithQuest (${quests.length})',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                            ),
                          ),
                          TextButton(
                            onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const MithQuestScreen(),
                              ),
                            ),
                            child: const Text('Open →'),
                          ),
                        ],
                      ),
                      if (quests.isEmpty)
                        Text(
                          'No active goals or commitments under $_pillar.',
                          style: TextStyle(
                            fontSize: 12,
                            color: cs.onSurfaceVariant,
                          ),
                        )
                      else
                        for (final q in quests) ...[
                          const Divider(height: 14),
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      q.name,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13.5,
                                      ),
                                    ),
                                    Text(
                                      '${q.questPillar.toUpperCase()} · ${allGoals.where((s) => s.parentGoalId == q.id).length} sub-goals',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: cs.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              MithGlassPill(
                                label: q.status,
                                color: pMeta.color,
                              ),
                            ],
                          ),
                        ],
                    ],
                  ),
                ),
              );
            },
          ),

          const SizedBox(height: 14),

          // Pillar Habits
          StreamBuilder<List<HabitStats>>(
            stream: habitsRepo.watchHabitsWithStats(dateKey),
            builder: (_, hSnap) {
              final habits = (hSnap.data ?? const <HabitStats>[])
                  .where((hs) =>
                      (MithPillars.resolveFromName(hs.habit.categoryName) ??
                          'Life') ==
                      _pillar)
                  .toList();
              return MithGlossyCard(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$_pillar Habits (${habits.length})',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (habits.isEmpty)
                        Text(
                          'No habits assigned to $_pillar yet.',
                          style: TextStyle(
                            fontSize: 12,
                            color: cs.onSurfaceVariant,
                          ),
                        )
                      else
                        for (final hs in habits)
                          CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            dense: true,
                            value: hs.completedToday,
                            title: Text(
                              hs.habit.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                              ),
                            ),
                            subtitle: Text(
                              hs.habit.categoryName,
                              style: const TextStyle(fontSize: 11),
                            ),
                            onChanged: (_) =>
                                habitsRepo.toggleHabitCompletion(
                              habitId: hs.habit.id,
                              dateKey: dateKey,
                            ),
                          ),
                    ],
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
