import 'dart:convert';

import 'package:drift/drift.dart' show OrderingTerm;
import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/providers/module_providers.dart';
import '../../../core/widgets/mith_glossy_ui.dart';
import '../../fitness/presentation/fitness_screen.dart';
import '../../focus/presentation/focus_screen.dart';
import '../../goals/presentation/goals_reviews_screen.dart';
import '../../habits/data/habits_repository.dart';
import '../../knowledge/presentation/knowledge_screen.dart';
import '../../library/presentation/library_screen.dart';
import '../../people/presentation/people_screen.dart';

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
                      child: const Text('Explore All →'),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                SizedBox(
                  height: 114,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: MithPillars.all.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 10),
                    itemBuilder: (context, idx) {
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
                        if (g.status == 'archived' || g.status == 'completed') {
                          return false;
                        }
                        if (g.parentGoalId != null &&
                            activeIds.contains(g.parentGoalId!.trim())) {
                          return false;
                        }
                        return MithPillars.resolveFromName(g.pillar) == p.name;
                      }).length;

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
                        child: Container(
                          width: 146,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: cs.surface,
                            borderRadius: BorderRadius.circular(18),
                            border: Border(
                              top: BorderSide(color: p.color, width: 3),
                              left: BorderSide(color: cs.outlineVariant),
                              right: BorderSide(color: cs.outlineVariant),
                              bottom: BorderSide(color: cs.outlineVariant),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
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
                                        fontSize: 14,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              Text(
                                _pillarSubtitle(p.name),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                              Row(
                                children: [
                                  MithGlassPill(
                                    label: '$doneCount/${pHabits.length}h',
                                    color: p.color,
                                  ),
                                  const SizedBox(width: 4),
                                  MithGlassPill(
                                    label: '${pQuests}q',
                                    color: cs.primary,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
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
      return 'Health, Fitness, Sleep';
    case 'Mind':
      return 'Knowledge, Library, Focus';
    case 'Career':
      return 'Projects, MithQuest';
    case 'Heart':
      return 'People, Relationships';
    default:
      return 'Journal, Finance, Life';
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

          // Area-specific primary shortcuts
          if (_pillar == 'Body') ...[
            MithGlossyCard(
              child: ListTile(
                leading: Icon(LucideIcons.heart_pulse, color: pMeta.color),
                title: const Text(
                  'Health & Fitness Hub',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                subtitle: const Text(
                  'Sleep, Water Intake, Workouts, Food & Health Issues',
                ),
                trailing: const Icon(LucideIcons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const FitnessScreen()),
                ),
              ),
            ),
          ],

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

          if (_pillar == 'Career') ...[
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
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
          ],

          if (_pillar == 'Life') ...[
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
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
                return MithPillars.resolveFromName(g.pillar) == _pillar;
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
                      MithPillars.resolveFromName(hs.habit.categoryName) ==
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
