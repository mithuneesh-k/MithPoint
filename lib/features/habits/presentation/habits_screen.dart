import 'package:fl_chart/fl_chart.dart';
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
import '../../focus/presentation/focus_screen.dart';
import '../../journal/presentation/journal_screen.dart';
import '../data/habits_repository.dart';
import 'category_improvement_zone.dart';
import 'habit_form_sheet.dart';

class HabitsScreen extends ConsumerStatefulWidget {
  const HabitsScreen({super.key});

  @override
  ConsumerState<HabitsScreen> createState() => _HabitsScreenState();
}

class _HabitsScreenState extends ConsumerState<HabitsScreen> {
  String _tab = 'habits'; // habits, zones, stats
  String? _selectedCategory;
  bool _reorderMode = false;
  bool _selectMode = false;
  final Set<String> _selectedHabitIds = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(selectedDateKeyProvider.notifier).state =
          TimezoneService.instance.todayKey();
    });
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(habitsRepositoryProvider);
    final activeDateKey = ref.watch(selectedDateKeyProvider);
    final viewMode = ref.watch(habitViewModeProvider);
    final floatingNav = ref.watch(navBarFloatingProvider);
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        leading: _selectMode
            ? IconButton(
                tooltip: 'Cancel selection',
                icon: const Icon(LucideIcons.x),
                onPressed: () => setState(() {
                  _selectMode = false;
                  _selectedHabitIds.clear();
                }),
              )
            : null,
        title: Text(_selectMode
            ? '${_selectedHabitIds.length} selected'
            : 'Habits'),
        actions: [
          if (_selectMode) ...[
            PopupMenuButton<int>(
              tooltip: 'Assign Tier (I / II / III)',
              enabled: _selectedHabitIds.isNotEmpty,
              icon: const Icon(LucideIcons.layers),
              onSelected: (tier) async {
                final ids = _selectedHabitIds.toList();
                await repo.setHabitsTierBatch(ids, tier);
                if (mounted) {
                  setState(() {
                    _selectMode = false;
                    _selectedHabitIds.clear();
                  });
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 1, child: Text('Move to Tier I (Primary)')),
                PopupMenuItem(value: 2, child: Text('Move to Tier II (Secondary)')),
                PopupMenuItem(value: 3, child: Text('Move to Tier III (Tertiary)')),
              ],
            ),
            IconButton(
              tooltip: 'Delete Selected Habits',
              icon: Icon(LucideIcons.trash, color: cs.error),
              onPressed: _selectedHabitIds.isEmpty
                  ? null
                  : () async {
                      final count = _selectedHabitIds.length;
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: const Text('Delete Habits?'),
                          content: Text(
                            'Delete $count selected habit${count == 1 ? '' : 's'} and their completion history? This will sync to MithDB.',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(ctx, false),
                              child: const Text('Cancel'),
                            ),
                            FilledButton(
                              style: FilledButton.styleFrom(
                                  backgroundColor: cs.error),
                              onPressed: () => Navigator.pop(ctx, true),
                              child: const Text('Delete'),
                            ),
                          ],
                        ),
                      );
                      if (ok == true) {
                        await repo.deleteHabitsBatch(_selectedHabitIds.toList());
                        if (mounted) {
                          setState(() {
                            _selectMode = false;
                            _selectedHabitIds.clear();
                          });
                        }
                      }
                    },
            ),
          ]
          else if (_tab == 'habits') ...[
            IconButton(
              tooltip: 'Habit Scorecard (+ / −)',
              icon: const Icon(LucideIcons.clipboard_check),
              onPressed: () {
                showModalBottomSheet(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => _ScorecardSheet(repo: repo),
                );
              },
            ),
            IconButton(
              tooltip: 'Select Habits (Tier / Delete)',
              icon: const Icon(LucideIcons.list_checks),
              onPressed: () {
                setState(() {
                  _reorderMode = false;
                  _selectMode = true;
                  _selectedHabitIds.clear();
                });
              },
            ),
            IconButton(
              tooltip: _reorderMode ? 'Done Reordering' : 'Custom Order',
              icon: Icon(
                _reorderMode ? LucideIcons.check : LucideIcons.arrow_up_down,
                color: _reorderMode ? cs.primary : null,
              ),
              onPressed: () {
                setState(() {
                  if (!_reorderMode) {
                    _selectedCategory = null;
                  }
                  _reorderMode = !_reorderMode;
                });
              },
            ),
            PopupMenuButton<String>(
              tooltip: 'Switch Habits View',
              icon: Icon(_viewModeIcon(viewMode)),
              onSelected: (mode) {
                ref.read(habitViewModeProvider.notifier).state = mode;
                ref.read(preferencesServiceProvider).setHabitViewMode(mode);
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'cards',
                  child: _ViewMenuRow(
                    icon: LucideIcons.rows_3,
                    label: 'Cards View (Current)',
                    selected: viewMode == 'cards',
                  ),
                ),
                PopupMenuItem(
                  value: 'loop',
                  child: _ViewMenuRow(
                    icon: LucideIcons.table,
                    label: 'Loop View (Matrix)',
                    selected: viewMode == 'loop',
                  ),
                ),
                PopupMenuItem(
                  value: 'jotsy',
                  child: _ViewMenuRow(
                    icon: LucideIcons.layout_grid,
                    label: 'Jotsy View (Heatmap)',
                    selected: viewMode == 'jotsy',
                  ),
                ),
                PopupMenuItem(
                  value: 'boxes',
                  child: _ViewMenuRow(
                    icon: LucideIcons.layout_grid,
                    label: 'Today\'s Boxes (Quick Tap)',
                    selected: viewMode == 'boxes',
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
      floatingActionButton: _tab != 'habits' || _reorderMode || _selectMode
          ? null
          : Padding(
              padding: EdgeInsets.only(bottom: floatingNav ? 88 : 0),
              child: FloatingActionButton.extended(
                onPressed: () {
                  showModalBottomSheet(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) => const HabitFormSheet(),
                  );
                },
                icon: const Icon(LucideIcons.plus),
                label: const Text('New Habit'),
              ),
            ),
      body: switch (_tab) {
        'zones' => CategoryImprovementZone(
            activeDateKey: activeDateKey,
            onFilterCategory: (cat) {
              setState(() {
                _tab = 'habits';
                _selectedCategory = cat;
                _reorderMode = false;
              });
            },
          ),
        'stats' => _HabitsStatsView(
            repo: repo,
            activeDateKey: activeDateKey,
          ),
        _ => _HabitsList(
            repo: repo,
            activeDateKey: activeDateKey,
            viewMode: viewMode,
            selectedCategory: _selectedCategory,
            reorderMode: _reorderMode,
            selectMode: _selectMode,
            selectedHabitIds: _selectedHabitIds,
            onToggleSelect: (id) {
              setState(() {
                if (_selectedHabitIds.contains(id)) {
                  _selectedHabitIds.remove(id);
                } else {
                  _selectedHabitIds.add(id);
                }
              });
            },
            onCategoryChanged: (cat) =>
                setState(() => _selectedCategory = cat),
            onExitReorder: () => setState(() => _reorderMode = false),
            cs: cs,
          ),
      },
    );
  }

  IconData _viewModeIcon(String mode) {
    return switch (mode) {
      'loop' => LucideIcons.table,
      'jotsy' => LucideIcons.layout_grid,
      'boxes' => LucideIcons.layout_grid,
      _ => LucideIcons.rows_3,
    };
  }
}

class _ViewMenuRow extends StatelessWidget {
  const _ViewMenuRow({
    required this.icon,
    required this.label,
    required this.selected,
  });

  final IconData icon;
  final String label;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Row(
      children: [
        Icon(icon, size: 18, color: selected ? cs.primary : null),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? cs.primary : null,
            ),
          ),
        ),
        if (selected) Icon(LucideIcons.check, size: 16, color: cs.primary),
      ],
    );
  }
}

class _HabitsList extends ConsumerStatefulWidget {
  const _HabitsList({
    required this.repo,
    required this.activeDateKey,
    required this.viewMode,
    required this.selectedCategory,
    required this.reorderMode,
    required this.selectMode,
    required this.selectedHabitIds,
    required this.onToggleSelect,
    required this.onCategoryChanged,
    required this.onExitReorder,
    required this.cs,
  });

  final HabitsRepository repo;
  final String activeDateKey;
  final String viewMode;
  final String? selectedCategory;
  final bool reorderMode;
  final bool selectMode;
  final Set<String> selectedHabitIds;
  final ValueChanged<String> onToggleSelect;
  final ValueChanged<String?> onCategoryChanged;
  final VoidCallback onExitReorder;
  final ColorScheme cs;

  @override
  ConsumerState<_HabitsList> createState() => _HabitsListState();
}

class _HabitsListState extends ConsumerState<_HabitsList> {
  String _search = '';
  List<HabitStats>? _localReorderList;

  @override
  void didUpdateWidget(covariant _HabitsList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.reorderMode && oldWidget.reorderMode) {
      _localReorderList = null;
    }
  }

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

    return StreamBuilder<List<LifeCategory>>(
      stream: ref.watch(categoryRepositoryProvider).watchCategories(),
      builder: (context, catSnap) {
        final lifeCategories = catSnap.data ?? const <LifeCategory>[];
        return StreamBuilder<List<HabitStats>>(
          stream: repo.watchHabitsWithStats(activeDateKey),
          builder: (context, snap) {
            final allStats = snap.data ?? const [];
            if (allStats.isEmpty) {
              return const EmptyState(
                icon: LucideIcons.repeat,
                title: 'No habits yet',
                subtitle: 'Tap + New Habit to create binary or measurable habits.',
              );
            }

            if (widget.reorderMode) {
              final items = _localReorderList ?? List<HabitStats>.from(allStats);
              return Column(
                children: [
                  Container(
                    margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: cs.primaryContainer.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Icon(LucideIcons.grip_vertical,
                            size: 18, color: cs.primary),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text(
                            'Reorder habits',
                            style: TextStyle(
                                fontWeight: FontWeight.w600, fontSize: 13),
                          ),
                        ),
                        TextButton(
                          onPressed: widget.onExitReorder,
                          child: const Text('Done'),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: ReorderableListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 112),
                      itemCount: items.length,
                      onReorder: (oldIndex, newIndex) async {
                        if (newIndex > oldIndex) newIndex -= 1;
                        final updated = List<HabitStats>.from(items);
                        final moved = updated.removeAt(oldIndex);
                        updated.insert(newIndex, moved);
                        setState(() => _localReorderList = updated);
                        await repo.reorderHabits(
                            updated.map((s) => s.habit.id).toList());
                      },
                      itemBuilder: (context, index) {
                        final s = items[index];
                        final pillar = PillarAnalyticsEngine.resolvePillar(
                            s.habit.categoryName, lifeCategories);
                        final pm = pillar != null ? MithPillars.byName(pillar) : null;
                        final brightness = Theme.of(context).brightness;
                        final accent = pm != null
                            ? pm.badgeText(brightness)
                            : CategoryIcons.parseHex(s.habit.colorHex, cs.primary);
                        return Card(
                          key: ValueKey(s.habit.id),
                          margin: const EdgeInsets.only(bottom: 8),
                          child: ListTile(
                            leading: CircleAvatar(
                              backgroundColor: pm != null
                                  ? pm.badgeBg(brightness)
                                  : accent.withValues(alpha: 0.15),
                              child: Icon(
                                CategoryIcons.forName(s.habit.iconName),
                                color: accent,
                                size: 20,
                              ),
                            ),
                            title: Text(
                              s.habit.name,
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            subtitle: Text(
                              pillar != null
                                  ? '$pillar · ${s.habit.categoryName}'
                                  : s.habit.categoryName,
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: 'Move Up',
                                  icon: const Icon(LucideIcons.arrow_up, size: 18),
                                  onPressed: index == 0
                                      ? null
                                      : () async {
                                          final updated = List<HabitStats>.from(items);
                                          final moved = updated.removeAt(index);
                                          updated.insert(index - 1, moved);
                                          setState(() => _localReorderList = updated);
                                          await repo.reorderHabits(
                                              updated.map((x) => x.habit.id).toList());
                                        },
                                ),
                                IconButton(
                                  tooltip: 'Move Down',
                                  icon: const Icon(LucideIcons.arrow_down, size: 18),
                                  onPressed: index == items.length - 1
                                      ? null
                                      : () async {
                                          final updated = List<HabitStats>.from(items);
                                          final moved = updated.removeAt(index);
                                          updated.insert(index + 1, moved);
                                          setState(() => _localReorderList = updated);
                                          await repo.reorderHabits(
                                              updated.map((x) => x.habit.id).toList());
                                        },
                                ),
                                ReorderableDragStartListener(
                                  index: index,
                                  child: const Padding(
                                    padding: EdgeInsets.only(left: 4),
                                    child: Icon(LucideIcons.grip_horizontal),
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
              );
            }

            final q = _search.trim().toLowerCase();
            final stats = allStats.where((s) {
              if (widget.viewMode != 'loop' &&
                  q.isEmpty &&
                  !HabitsRepository.isScheduledForDate(
                      s.habit, activeDateKey)) {
                return false;
              }
              final matchesSearch = q.isEmpty ||
                  s.habit.name.toLowerCase().contains(q) ||
                  s.habit.categoryName.toLowerCase().contains(q);
              if (!matchesSearch) return false;
              if (widget.selectedCategory == null) return true;
              final sel = widget.selectedCategory!.trim().toLowerCase();
              final pillar = (PillarAnalyticsEngine.resolvePillar(
                          s.habit.categoryName, lifeCategories) ??
                      '')
                  .toLowerCase();
              return pillar == sel ||
                  s.habit.categoryName.trim().toLowerCase() == sel;
            }).toList();

            final doneCount = stats.where((s) => s.completedToday).length;

        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      decoration: const InputDecoration(
                        hintText: 'Search habits...',
                        prefixIcon: Icon(LucideIcons.search, size: 18),
                        isDense: true,
                      ),
                      onChanged: (v) => setState(() => _search = v),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _QuickViewPill(
                    viewMode: widget.viewMode,
                    onSelect: (mode) {
                      ref.read(habitViewModeProvider.notifier).state = mode;
                      ref.read(preferencesServiceProvider).setHabitViewMode(mode);
                    },
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: LinearProgressIndicator(
                value: stats.isEmpty ? 0 : doneCount / stats.length,
                borderRadius: BorderRadius.circular(4),
                minHeight: 3,
                backgroundColor: cs.surfaceContainerHighest.withValues(alpha: 0.5),
              ),
            ),
            Expanded(
              child: stats.isEmpty
                  ? const Center(child: Text('No habits scheduled for today.'))
                  : widget.viewMode == 'loop'
                      ? ListView(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 112),
                          children: [
                            _LoopHabitsMatrixView(
                              stats: stats,
                              lifeCategories: lifeCategories,
                              repo: repo,
                              activeDateKey: activeDateKey,
                              selectMode: widget.selectMode,
                              selectedIds: widget.selectedHabitIds,
                              onToggleSelect: widget.onToggleSelect,
                              onOpenMenu: (h, v) =>
                                  _handleHabitAction(context, ref, h, v),
                            ),
                          ],
                        )
                      : widget.viewMode == 'boxes'
                          ? ListView(
                              padding: const EdgeInsets.fromLTRB(16, 0, 16, 112),
                              children: [
                                _QuickBoxesHabitsView(
                                  stats: stats,
                                  lifeCategories: lifeCategories,
                                  repo: repo,
                                  activeDateKey: activeDateKey,
                                  selectMode: widget.selectMode,
                                  selectedIds: widget.selectedHabitIds,
                                  onToggleSelect: widget.onToggleSelect,
                                  onAction: (h, v) =>
                                      _handleHabitAction(context, ref, h, v),
                                ),
                              ],
                            )
                          : ListView.builder(
                              padding: const EdgeInsets.fromLTRB(16, 0, 16, 112),
                              itemCount: stats.length,
                              itemBuilder: (context, idx) {
                                final s = stats[idx];
                                final pillarName =
                                    PillarAnalyticsEngine.resolvePillar(
                                        s.habit.categoryName, lifeCategories);
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: widget.viewMode == 'jotsy'
                                      ? _JotsyHabitTile(
                                          stat: s,
                                          pillarName: pillarName,
                                          repo: repo,
                                          activeDateKey: activeDateKey,
                                          selectMode: widget.selectMode,
                                          selected: widget.selectedHabitIds
                                              .contains(s.habit.id),
                                          onToggleSelect: () =>
                                              widget.onToggleSelect(s.habit.id),
                                          onAction: (v) => _handleHabitAction(
                                              context, ref, s.habit, v),
                                        )
                                      : _HabitCard(
                                          stat: s,
                                          pillarName: pillarName,
                                          repo: repo,
                                          activeDateKey: activeDateKey,
                                          last7: last7,
                                          selectMode: widget.selectMode,
                                          selected: widget.selectedHabitIds
                                              .contains(s.habit.id),
                                          onToggleSelect: () =>
                                              widget.onToggleSelect(s.habit.id),
                                          onAction: (v) => _handleHabitAction(
                                              context, ref, s.habit, v),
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

  Future<void> _handleHabitAction(
    BuildContext context,
    WidgetRef ref,
    Habit h,
    String action,
  ) async {
    if (action == 'move_up') {
      await widget.repo.moveHabit(h.id, -1);
      return;
    } else if (action == 'move_down') {
      await widget.repo.moveHabit(h.id, 1);
      return;
    } else if (action == 'focus') {
      ref.read(focusTimerProvider.notifier).configure(
            label: h.name,
            categoryName: h.categoryName,
          );
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const FocusScreen()),
      );
    } else if (action == 'heatmap') {
      final stat = (await widget.repo
              .watchHabitsWithStats(widget.activeDateKey)
              .first)
          .where((s) => s.habit.id == h.id)
          .firstOrNull;
      final counts = <String, int>{
        for (final dk in stat?.completedDateKeys ?? const <String>{}) dk: 1,
      };
      if (!mounted) return;
      showModalBottomSheet(
        context: context,
        builder: (_) => Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ActivityHeatmap(
                title: '${h.name} — Activity Heatmap',
                countsByDate: counts,
                accentColor: CategoryIcons.parseHex(
                  h.colorHex,
                  Theme.of(context).colorScheme.primary,
                ),
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      );
      return;
    } else if (action == 'edit') {
      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        builder: (_) => HabitFormSheet(existing: h),
      );
    } else if (action == 'delete') {
      if (h.isSystemWater) return;
      final cs = Theme.of(context).colorScheme;
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Delete Habit?'),
          content: Text(
            'Delete "${h.name}" and its completion history? This will sync to MithDB.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: cs.error),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Delete'),
            ),
          ],
        ),
      );
      if (ok == true) {
        await widget.repo.deleteHabit(h.id);
      }
    }
  }
}

class _QuickViewPill extends StatelessWidget {
  const _QuickViewPill({
    required this.viewMode,
    required this.onSelect,
  });

  final String viewMode;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(12),
      ),
      padding: const EdgeInsets.all(3),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _pillBtn(
            context,
            icon: LucideIcons.rows_3,
            tooltip: 'Cards',
            selected: viewMode == 'cards',
            onTap: () => onSelect('cards'),
          ),
          _pillBtn(
            context,
            icon: LucideIcons.table,
            tooltip: 'Loop',
            selected: viewMode == 'loop',
            onTap: () => onSelect('loop'),
          ),
          _pillBtn(
            context,
            icon: LucideIcons.layout_grid,
            tooltip: 'Jotsy',
            selected: viewMode == 'jotsy',
            onTap: () => onSelect('jotsy'),
          ),
          _pillBtn(
            context,
            icon: LucideIcons.layout_grid,
            tooltip: 'Boxes',
            selected: viewMode == 'boxes',
            onTap: () => onSelect('boxes'),
          ),
        ],
      ),
    );
  }

  Widget _pillBtn(
    BuildContext context, {
    required IconData icon,
    required String tooltip,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final cs = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(9),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          decoration: BoxDecoration(
            color: selected ? cs.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Icon(
            icon,
            size: 17,
            color: selected ? cs.onPrimary : cs.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

/// Loop Habit Tracker inspired compact multi-day & full-month matrix view with Day/Month/Year picker.
class _LoopHabitsMatrixView extends ConsumerStatefulWidget {
  const _LoopHabitsMatrixView({
    required this.stats,
    required this.lifeCategories,
    required this.repo,
    required this.activeDateKey,
    required this.selectMode,
    required this.selectedIds,
    required this.onToggleSelect,
    required this.onOpenMenu,
  });

  final List<HabitStats> stats;
  final List<LifeCategory> lifeCategories;
  final HabitsRepository repo;
  final String activeDateKey;
  final bool selectMode;
  final Set<String> selectedIds;
  final ValueChanged<String> onToggleSelect;
  final void Function(Habit habit, String action) onOpenMenu;

  @override
  ConsumerState<_LoopHabitsMatrixView> createState() =>
      _LoopHabitsMatrixViewState();
}

class _LoopHabitsMatrixViewState extends ConsumerState<_LoopHabitsMatrixView> {
  bool _monthMode = true; // default full month so days 1..28/29/30/31 work cleanly

  static const _monthNames = <String>[
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  void _setAnchorDate(DateTime dt) {
    final dk = TimezoneService.instance.dateKeyFor(dt);
    ref.read(selectedDateKeyProvider.notifier).state = dk;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    final tz = TimezoneService.instance;
    final anchor = tz.parseDateKey(widget.activeDateKey);
    final daysInMonth = DateTime(anchor.year, anchor.month + 1, 0).day;

    final days = _monthMode
        ? [
            for (var d = 1; d <= daysInMonth; d++)
              tz.dateKeyFor(DateTime(anchor.year, anchor.month, d)),
          ]
        : List.generate(
            5,
            (i) => tz.dateKeyFor(anchor.subtract(Duration(days: 4 - i))),
          );

    const double headerH = 48;
    const double rowH = 56;
    const double dayColW = 38;

    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Top Day / Month / Year + Range + Open Journal Toolbar
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                // Day selector
                DropdownButton<int>(
                  value: anchor.day.clamp(1, daysInMonth),
                  isDense: true,
                  underline: const SizedBox.shrink(),
                  items: [
                    for (var d = 1; d <= daysInMonth; d++)
                      DropdownMenuItem(
                        value: d,
                        child: Text(d.toString().padLeft(2, '0'),
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                      ),
                  ],
                  onChanged: (d) {
                    if (d != null) _setAnchorDate(DateTime(anchor.year, anchor.month, d));
                  },
                ),
                // Month selector
                DropdownButton<int>(
                  value: anchor.month,
                  isDense: true,
                  underline: const SizedBox.shrink(),
                  items: [
                    for (var m = 1; m <= 12; m++)
                      DropdownMenuItem(
                        value: m,
                        child: Text(_monthNames[m - 1],
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                      ),
                  ],
                  onChanged: (m) {
                    if (m == null) return;
                    final maxD = DateTime(anchor.year, m + 1, 0).day;
                    _setAnchorDate(DateTime(anchor.year, m, anchor.day.clamp(1, maxD)));
                  },
                ),
                // Year selector
                DropdownButton<int>(
                  value: anchor.year.clamp(2023, 2033),
                  isDense: true,
                  underline: const SizedBox.shrink(),
                  items: [
                    for (var y = 2023; y <= 2033; y++)
                      DropdownMenuItem(
                        value: y,
                        child: Text('$y',
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                      ),
                  ],
                  onChanged: (y) {
                    if (y == null) return;
                    final maxD = DateTime(y, anchor.month + 1, 0).day;
                    _setAnchorDate(DateTime(y, anchor.month, anchor.day.clamp(1, maxD)));
                  },
                ),
                ChoiceChip(
                  label: Text(_monthMode ? '${daysInMonth}d Month' : '5 Days',
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                  selected: _monthMode,
                  visualDensity: VisualDensity.compact,
                  onSelected: (v) => setState(() => _monthMode = v),
                ),
                ActionChip(
                  avatar: Icon(LucideIcons.book_open, size: 13, color: cs.primary),
                  label: Text(
                    'Journal ${DateFormat('dd-MM').format(anchor)}',
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                  ),
                  visualDensity: VisualDensity.compact,
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const JournalScreen()),
                    );
                  },
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          // Sticky Left Habit + Scrollable Days Matrix + Sticky Right Menu
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Pinned Left Column (Habit Name & Progress)
              SizedBox(
                width: 152,
                child: Column(
                  children: [
                    Container(
                      height: headerH,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      alignment: Alignment.centerLeft,
                      decoration: BoxDecoration(
                        color: cs.surfaceContainerHighest.withValues(alpha: 0.4),
                        border: Border(
                          right: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.4)),
                        ),
                      ),
                      child: const Text(
                        'HABIT',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ),
                    const Divider(height: 1),
                    for (var i = 0; i < widget.stats.length; i++) ...[
                      Builder(builder: (context) {
                        final stat = widget.stats[i];
                        final h = stat.habit;
                        final pillarName = PillarAnalyticsEngine.resolvePillar(
                            h.categoryName, widget.lifeCategories);
                        final pm = pillarName != null ? MithPillars.byName(pillarName) : null;
                        final accent = pm != null
                            ? pm.badgeText(brightness)
                            : CategoryIcons.parseHex(h.colorHex, cs.primary);
                        final selected = widget.selectedIds.contains(h.id);
                        final scoreRatio = days.isEmpty
                            ? 0.0
                            : stat.completedDateKeys.where(days.contains).length / days.length;
                        return InkWell(
                          onTap: widget.selectMode
                              ? (h.isSystemWater ? null : () => widget.onToggleSelect(h.id))
                              : () => widget.onOpenMenu(h, 'edit'),
                          child: Container(
                            height: rowH,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            decoration: BoxDecoration(
                              border: Border(
                                right: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.35)),
                              ),
                            ),
                            child: Row(
                              children: [
                                if (widget.selectMode) ...[
                                  Icon(
                                    h.isSystemWater
                                        ? LucideIcons.lock
                                        : (selected ? LucideIcons.circle_check : LucideIcons.circle),
                                    size: 16,
                                    color: h.isSystemWater
                                        ? cs.onSurfaceVariant
                                        : (selected ? cs.error : cs.onSurfaceVariant),
                                  ),
                                  const SizedBox(width: 6),
                                ] else ...[
                                  SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      value: scoreRatio.clamp(0.0, 1.0),
                                      strokeWidth: 2.6,
                                      color: accent,
                                      backgroundColor: cs.surfaceContainerHighest,
                                    ),
                                  ),
                                  const SizedBox(width: 7),
                                ],
                                Expanded(
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        h.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 12.5,
                                        ),
                                      ),
                                      Row(
                                        children: [
                                          if (pm != null)
                                            Container(
                                              width: 7,
                                              height: 7,
                                              margin: const EdgeInsets.only(right: 4),
                                              decoration: BoxDecoration(
                                                color: pm.dotColor,
                                                shape: BoxShape.circle,
                                                border: Border.all(color: pm.ringColor),
                                              ),
                                            ),
                                          Expanded(
                                            child: Text(
                                              '${stat.currentStreak}d',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 10.5,
                                                color: cs.onSurfaceVariant,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }),
                      if (i < widget.stats.length - 1) const Divider(height: 1),
                    ],
                  ],
                ),
              ),
              // Scrollable Day Checkboxes (1..31 synced cleanly)
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SizedBox(
                    width: days.length * dayColW,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          height: headerH,
                          color: cs.surfaceContainerHighest.withValues(alpha: 0.4),
                          child: Row(
                            children: [
                              for (final key in days)
                                InkWell(
                                  onTap: () {
                                    ref.read(selectedDateKeyProvider.notifier).state = key;
                                  },
                                  child: Container(
                                    width: dayColW,
                                    height: headerH,
                                    color: key == widget.activeDateKey
                                        ? cs.primary.withValues(alpha: 0.14)
                                        : null,
                                    child: Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Text(
                                          DateFormat('E')
                                              .format(tz.parseDateKey(key))
                                              .toUpperCase()
                                              .substring(0, 1),
                                          style: TextStyle(
                                            fontSize: 9.5,
                                            fontWeight: key == widget.activeDateKey
                                                ? FontWeight.w800
                                                : FontWeight.w500,
                                            color: key == widget.activeDateKey
                                                ? cs.primary
                                                : cs.onSurfaceVariant,
                                          ),
                                        ),
                                        Text(
                                          '${tz.parseDateKey(key).day}',
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: key == widget.activeDateKey
                                                ? FontWeight.w900
                                                : FontWeight.w600,
                                            color: key == widget.activeDateKey
                                                ? cs.primary
                                                : cs.onSurface,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const Divider(height: 1),
                        for (var i = 0; i < widget.stats.length; i++) ...[
                          Builder(builder: (context) {
                            final stat = widget.stats[i];
                            final h = stat.habit;
                            final pillarName = PillarAnalyticsEngine.resolvePillar(
                                h.categoryName, widget.lifeCategories);
                            final pm = pillarName != null ? MithPillars.byName(pillarName) : null;
                            final accent = pm != null
                                ? pm.badgeText(brightness)
                                : CategoryIcons.parseHex(h.colorHex, cs.primary);
                            return SizedBox(
                              height: rowH,
                              child: Row(
                                children: [
                                  for (final key in days)
                                    Container(
                                      width: dayColW,
                                      height: rowH,
                                      color: key == widget.activeDateKey
                                          ? cs.primary.withValues(alpha: 0.06)
                                          : null,
                                      child: InkWell(
                                        borderRadius: BorderRadius.circular(8),
                                        onTap: () {
                                          if (stat.isMeasurable && key == widget.activeDateKey) {
                                            _promptLoopMeasurable(context, stat);
                                          } else {
                                            widget.repo.toggleHabitCompletion(habitId: h.id, dateKey: key);
                                          }
                                        },
                                        child: Center(
                                          child: stat.completedDateKeys.contains(key)
                                              ? Icon(LucideIcons.check, size: 19, color: accent)
                                              : stat.skippedDateKeys.contains(key)
                                                  ? Icon(
                                                      LucideIcons.minus,
                                                      size: 17,
                                                      color: const Color(0xFFF59E0B),
                                                    )
                                                  : Icon(
                                                      LucideIcons.x,
                                                      size: 14,
                                                      color: cs.onSurfaceVariant.withValues(alpha: 0.32),
                                                    ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            );
                          }),
                          if (i < widget.stats.length - 1) const Divider(height: 1),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              // Pinned Right Actions Column (never clipped!)
              SizedBox(
                width: 40,
                child: Column(
                  children: [
                    Container(
                      height: headerH,
                      decoration: BoxDecoration(
                        color: cs.surfaceContainerHighest.withValues(alpha: 0.4),
                        border: Border(
                          left: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.4)),
                        ),
                      ),
                      child: const Center(
                        child: Icon(LucideIcons.ellipsis_vertical, size: 15),
                      ),
                    ),
                    const Divider(height: 1),
                    for (var i = 0; i < widget.stats.length; i++) ...[
                      Container(
                        height: rowH,
                        decoration: BoxDecoration(
                          border: Border(
                            left: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.35)),
                          ),
                        ),
                        child: Center(
                          child: PopupMenuButton<String>(
                            icon: const Icon(LucideIcons.ellipsis_vertical, size: 16),
                            padding: EdgeInsets.zero,
                            onSelected: (v) => widget.onOpenMenu(widget.stats[i].habit, v),
                            itemBuilder: (_) => [
                              const PopupMenuItem(value: 'edit', child: Text('Edit')),
                              const PopupMenuItem(value: 'heatmap', child: Text('Heatmap')),
                              const PopupMenuItem(value: 'move_up', child: Text('Move Up')),
                              const PopupMenuItem(value: 'move_down', child: Text('Move Down')),
                              if (!widget.stats[i].habit.isSystemWater)
                                const PopupMenuItem(value: 'delete', child: Text('Delete')),
                            ],
                          ),
                        ),
                      ),
                      if (i < widget.stats.length - 1) const Divider(height: 1),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _promptLoopMeasurable(BuildContext context, HabitStats stat) async {
    final ctrl = TextEditingController(text: '${stat.todayProgress}');
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${stat.habit.name} (${stat.habit.unit})'),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          autofocus: true,
          decoration: InputDecoration(
            labelText: 'Progress / ${stat.habit.targetValue} ${stat.habit.unit}',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              final val = int.tryParse(ctrl.text.trim());
              if (val == null) return;
              await widget.repo.setMeasurableProgress(
                habitId: stat.habit.id,
                dateKey: widget.activeDateKey,
                progressValue: val,
              );
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    ctrl.dispose();
  }
}

/// Jotsy-inspired minimalist habit card with a 36-day consistency heatmap.
class _JotsyHabitTile extends StatelessWidget {
  const _JotsyHabitTile({
    required this.stat,
    this.pillarName,
    required this.repo,
    required this.activeDateKey,
    required this.selectMode,
    required this.selected,
    required this.onToggleSelect,
    required this.onAction,
  });

  final HabitStats stat;
  final String? pillarName;
  final HabitsRepository repo;
  final String activeDateKey;
  final bool selectMode;
  final bool selected;
  final VoidCallback onToggleSelect;
  final ValueChanged<String> onAction;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    final h = stat.habit;
    final pm = pillarName != null ? MithPillars.byName(pillarName) : null;
    final accent = pm != null
        ? (pm.name == 'Life' ? const Color(0xFF475569) : pm.color)
        : CategoryIcons.parseHex(h.colorHex, cs.primary);
    final tz = TimezoneService.instance;
    final anchor = tz.parseDateKey(activeDateKey);
    final gridKeys = List.generate(
      36,
      (i) => tz.dateKeyFor(anchor.subtract(Duration(days: 35 - i))),
    );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (selectMode) ...[
                  IconButton(
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    icon: Icon(
                      h.isSystemWater
                          ? LucideIcons.lock
                          : (selected
                              ? LucideIcons.circle_check
                              : LucideIcons.circle),
                      color: h.isSystemWater
                          ? cs.onSurfaceVariant
                          : (selected ? cs.error : cs.onSurfaceVariant),
                    ),
                    onPressed: h.isSystemWater ? null : onToggleSelect,
                  ),
                  const SizedBox(width: 10),
                ],
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: pm != null
                        ? pm.badgeBg(brightness)
                        : accent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                    border: pm != null
                        ? Border.all(color: pm.ringColor, width: 1.4)
                        : null,
                  ),
                  child: Icon(
                    CategoryIcons.forName(h.iconName),
                    color: pm != null ? pm.badgeText(brightness) : accent,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        h.name,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                      Text(
                        pm != null
                            ? '${pm.name} · ${h.categoryName} • ${stat.currentStreak}d • ${stat.totalCompletions} total'
                            : '${h.categoryName} • ${stat.currentStreak}d • ${stat.totalCompletions} total',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                FilledButton.tonalIcon(
                  onPressed: () => repo.toggleHabitCompletion(
                    habitId: h.id,
                    dateKey: activeDateKey,
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: stat.completedToday
                        ? accent
                        : (stat.skippedToday
                            ? const Color(0xFFF59E0B).withValues(alpha: 0.2)
                            : cs.surfaceContainerHighest),
                    foregroundColor: stat.completedToday
                        ? Colors.white
                        : (stat.skippedToday
                            ? const Color(0xFFD97706)
                            : cs.onSurface),
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 6),
                  ),
                  icon: Icon(
                    stat.completedToday
                        ? LucideIcons.circle_check
                        : (stat.skippedToday
                            ? LucideIcons.minus
                            : LucideIcons.circle),
                    size: 16,
                  ),
                  label: Text(
                    stat.isMeasurable
                        ? '${stat.todayProgress}/${h.targetValue}'
                        : (stat.completedToday
                            ? 'Done'
                            : (stat.skippedToday ? 'Skipped' : 'Log')),
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
                PopupMenuButton<String>(
                  onSelected: onAction,
                  itemBuilder: (_) => [
                    const PopupMenuItem(
                        value: 'move_up', child: Text('Move Up')),
                    const PopupMenuItem(
                        value: 'move_down', child: Text('Move Down')),
                    const PopupMenuItem(
                        value: 'heatmap', child: Text('Activity Heatmap')),
                    const PopupMenuItem(
                        value: 'focus', child: Text('Start Focus Session')),
                    const PopupMenuItem(value: 'edit', child: Text('Edit')),
                    if (!h.isSystemWater)
                      const PopupMenuItem(
                          value: 'delete', child: Text('Delete')),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: 36,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 12,
                mainAxisSpacing: 4,
                crossAxisSpacing: 4,
                childAspectRatio: 1,
              ),
              itemBuilder: (context, idx) {
                final key = gridKeys[idx];
                final done = stat.completedDateKeys.contains(key);
                final skipped = stat.skippedDateKeys.contains(key);
                final isToday = key == activeDateKey;
                return InkWell(
                  borderRadius: BorderRadius.circular(4),
                  onTap: stat.isMeasurable
                      ? null
                      : () => repo.toggleHabitCompletion(
                            habitId: h.id,
                            dateKey: key,
                          ),
                  child: Container(
                    decoration: BoxDecoration(
                      color: done
                          ? accent
                          : (skipped
                              ? const Color(0xFFF59E0B).withValues(alpha: 0.45)
                              : cs.surfaceContainerHighest.withValues(alpha: 0.5)),
                      borderRadius: BorderRadius.circular(4),
                      border: isToday
                          ? Border.all(color: cs.onSurface, width: 1.4)
                          : null,
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _HabitCard extends StatelessWidget {
  const _HabitCard({
    required this.stat,
    this.pillarName,
    required this.repo,
    required this.activeDateKey,
    required this.last7,
    required this.selectMode,
    required this.selected,
    required this.onToggleSelect,
    required this.onAction,
  });

  final HabitStats stat;
  final String? pillarName;
  final HabitsRepository repo;
  final String activeDateKey;
  final List<String> last7;
  final bool selectMode;
  final bool selected;
  final VoidCallback onToggleSelect;
  final ValueChanged<String> onAction;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    final tz = TimezoneService.instance;
    final h = stat.habit;
    final pm = pillarName != null ? MithPillars.byName(pillarName) : null;
    final accent = pm != null
        ? (pm.name == 'Life' ? const Color(0xFF475569) : pm.color)
        : CategoryIcons.parseHex(h.colorHex, cs.primary);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (selectMode) ...[
                  IconButton(
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    icon: Icon(
                      h.isSystemWater
                          ? LucideIcons.lock
                          : (selected
                              ? LucideIcons.circle_check
                              : LucideIcons.circle),
                      color: h.isSystemWater
                          ? cs.onSurfaceVariant
                          : (selected ? cs.error : cs.onSurfaceVariant),
                    ),
                    onPressed: h.isSystemWater ? null : onToggleSelect,
                  ),
                  const SizedBox(width: 10),
                ],
                InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => repo.toggleHabitCompletion(
                    habitId: h.id,
                    dateKey: activeDateKey,
                  ),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 120),
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: stat.completedToday
                          ? accent
                          : (stat.skippedToday
                              ? const Color(0xFFF59E0B).withValues(alpha: 0.2)
                              : (pm != null
                                  ? pm.badgeBg(brightness)
                                  : cs.surfaceContainerHighest)),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: stat.skippedToday
                            ? const Color(0xFFF59E0B)
                            : (pm != null
                                ? pm.ringColor
                                : accent.withValues(alpha: 0.35)),
                        width: 1.5,
                      ),
                    ),
                    child: Icon(
                      stat.completedToday
                          ? LucideIcons.check
                          : (stat.skippedToday
                              ? LucideIcons.minus
                              : CategoryIcons.forName(h.iconName)),
                      color: stat.completedToday
                          ? Colors.white
                          : (stat.skippedToday
                              ? const Color(0xFFD97706)
                              : (pm != null ? pm.badgeText(brightness) : accent)),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 1),
                            margin: const EdgeInsets.only(right: 6),
                            decoration: BoxDecoration(
                              color: h.tier == 1
                                  ? cs.primary.withValues(alpha: 0.14)
                                  : cs.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              h.tier == 3
                                  ? 'III'
                                  : (h.tier == 2 ? 'II' : 'I'),
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w900,
                                color: h.tier == 1
                                    ? cs.primary
                                    : cs.onSurfaceVariant,
                              ),
                            ),
                          ),
                          Expanded(
                            child: Text(
                              h.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 15.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                      Row(
                        children: [
                          if (pm != null) ...[
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 1),
                              margin: const EdgeInsets.only(right: 5),
                              decoration: BoxDecoration(
                                color: pm.badgeBg(brightness),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                    color: pm.badgeBorder(brightness)),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 6,
                                    height: 6,
                                    decoration: BoxDecoration(
                                      color: pm.dotColor,
                                      shape: BoxShape.circle,
                                      border: Border.all(color: pm.ringColor),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    pm.name,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: pm.badgeText(brightness),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          Text(
                            '${h.categoryName} • ',
                            style: TextStyle(
                              color: cs.onSurfaceVariant,
                              fontSize: 12.5,
                            ),
                          ),
                          Icon(
                            LucideIcons.flame,
                            size: 14,
                            color: cs.primary,
                          ),
                          const SizedBox(width: 2),
                          Expanded(
                            child: Text(
                              '${stat.currentStreak}d (best ${stat.longestStreak}d)',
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
                PopupMenuButton<String>(
                  onSelected: onAction,
                  itemBuilder: (_) => [
                    const PopupMenuItem(
                        value: 'move_up', child: Text('Move Up')),
                    const PopupMenuItem(
                        value: 'move_down', child: Text('Move Down')),
                    const PopupMenuItem(
                        value: 'heatmap', child: Text('Activity Heatmap')),
                    const PopupMenuItem(
                        value: 'focus', child: Text('Start Focus Session')),
                    const PopupMenuItem(value: 'edit', child: Text('Edit')),
                    if (!h.isSystemWater)
                      const PopupMenuItem(
                          value: 'delete', child: Text('Delete')),
                  ],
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
                final skipped = stat.skippedDateKeys.contains(key);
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
                              : (skipped
                                  ? const Color(0xFFF59E0B).withValues(alpha: 0.25)
                                  : cs.surfaceContainerHighest
                                      .withValues(alpha: 0.55)),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: done
                            ? const Icon(LucideIcons.check,
                                size: 14, color: Colors.white)
                            : (skipped
                                ? const Icon(LucideIcons.minus,
                                    size: 14, color: Color(0xFFD97706))
                                : null),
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
            icon: LucideIcons.chart_column,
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
                    trailing: PopupMenuButton<String>(
                      onSelected: (v) async {
                        if (v == 'edit') {
                          showModalBottomSheet(
                            context: context,
                            isScrollControlled: true,
                            builder: (_) => HabitFormSheet(existing: s.habit),
                          );
                        } else if (v == 'delete' && !s.habit.isSystemWater) {
                          final ok = await showDialog<bool>(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              title: const Text('Delete Habit?'),
                              content: Text(
                                'Delete "${s.habit.name}" and its completion history?',
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(ctx, false),
                                  child: const Text('Cancel'),
                                ),
                                FilledButton(
                                  style: FilledButton.styleFrom(
                                      backgroundColor: cs.error),
                                  onPressed: () => Navigator.pop(ctx, true),
                                  child: const Text('Delete'),
                                ),
                              ],
                            ),
                          );
                          if (ok == true) {
                            await repo.deleteHabit(s.habit.id);
                          }
                        }
                      },
                      itemBuilder: (_) => [
                        const PopupMenuItem(value: 'edit', child: Text('Edit')),
                        if (!s.habit.isSystemWater)
                          const PopupMenuItem(
                              value: 'delete', child: Text('Delete')),
                      ],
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

/// Home-style popping habit boxes view for fast one-tap completion.
class _QuickBoxesHabitsView extends StatelessWidget {
  const _QuickBoxesHabitsView({
    required this.stats,
    required this.lifeCategories,
    required this.repo,
    required this.activeDateKey,
    required this.selectMode,
    required this.selectedIds,
    required this.onToggleSelect,
    required this.onAction,
  });

  final List<HabitStats> stats;
  final List<LifeCategory> lifeCategories;
  final HabitsRepository repo;
  final String activeDateKey;
  final bool selectMode;
  final Set<String> selectedIds;
  final ValueChanged<String> onToggleSelect;
  final void Function(Habit habit, String action) onAction;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: stats.map((s) {
            final h = s.habit;
            final pillar =
                PillarAnalyticsEngine.resolvePillar(h.categoryName, lifeCategories);
            final pm = pillar != null ? MithPillars.byName(pillar) : null;
            final accent = pm != null
                ? pm.badgeText(brightness)
                : CategoryIcons.parseHex(h.colorHex, cs.primary);
            final done = s.completedToday;
            final skipped = s.skippedToday;
            final selected = selectedIds.contains(h.id);
            return InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () {
                if (selectMode) {
                  if (!h.isSystemWater) onToggleSelect(h.id);
                  return;
                }
                if (s.isMeasurable) {
                  final next = (s.todayProgress + (h.targetValue >= 500 ? 250 : 1))
                      .clamp(0, h.targetValue * 2);
                  repo.setMeasurableProgress(
                    habitId: h.id,
                    dateKey: activeDateKey,
                    progressValue: next,
                  );
                } else {
                  repo.toggleHabitCompletion(
                    habitId: h.id,
                    dateKey: activeDateKey,
                  );
                }
              },
              onLongPress: () => onAction(h, 'edit'),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: selectMode && selected
                      ? cs.errorContainer.withValues(alpha: 0.4)
                      : done
                          ? (pm != null
                              ? pm.badgeBg(brightness)
                              : accent.withValues(alpha: 0.18))
                          : (pm != null
                              ? pm.badgeBg(brightness).withValues(alpha: 0.55)
                              : cs.surfaceContainerHighest.withValues(alpha: 0.45)),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: selectMode && selected
                        ? cs.error
                        : (pm != null
                            ? pm.ringColor
                            : (done
                                ? accent
                                : cs.outlineVariant.withValues(alpha: 0.4))),
                    width: (selectMode && selected) || done ? 1.6 : 1.0,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      selectMode
                          ? (h.isSystemWater
                              ? LucideIcons.lock
                              : (selected
                                  ? LucideIcons.circle_check
                                  : LucideIcons.circle))
                          : (done
                              ? LucideIcons.circle_check
                              : (skipped
                                  ? LucideIcons.minus
                                  : CategoryIcons.forName(h.iconName))),
                      size: 18,
                      color: selectMode
                          ? (selected ? cs.error : cs.onSurfaceVariant)
                          : (done
                              ? accent
                              : (skipped
                                  ? const Color(0xFFD97706)
                                  : cs.onSurfaceVariant)),
                    ),
                    const SizedBox(width: 7),
                    Text(
                      s.isMeasurable
                          ? '${h.name} (${s.todayProgress}/${h.targetValue})'
                          : h.name,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13.5,
                        color: done ? accent : cs.onSurface,
                      ),
                    ),
                    if (s.currentStreak > 0) ...[
                      const SizedBox(width: 6),
                      Text(
                        '${s.currentStreak}d',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: done ? accent : cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }
}


class _ScorecardSheet extends StatefulWidget {
  const _ScorecardSheet({required this.repo});
  final HabitsRepository repo;

  @override
  State<_ScorecardSheet> createState() => _ScorecardSheetState();
}

class _ScorecardSheetState extends State<_ScorecardSheet> {
  final _ctrl = TextEditingController();
  String _rating = '+';

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.72,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Habit Scorecard',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                ),
                IconButton(
                  icon: const Icon(LucideIcons.x),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            Text(
              'Atomic Habits: classify daily behaviors strictly as + (Keep) or − (Regulate).',
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _ctrl,
                    decoration: const InputDecoration(
                      isDense: true,
                      hintText: 'Add a daily behavior...',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                ChoiceChip(
                  label: const Text('+', style: TextStyle(fontWeight: FontWeight.w900)),
                  selected: _rating == '+',
                  onSelected: (_) => setState(() => _rating = '+'),
                ),
                const SizedBox(width: 4),
                ChoiceChip(
                  label: const Text('−', style: TextStyle(fontWeight: FontWeight.w900)),
                  selected: _rating == '-',
                  onSelected: (_) => setState(() => _rating = '-'),
                ),
                const SizedBox(width: 6),
                IconButton.filled(
                  icon: const Icon(LucideIcons.plus, size: 18),
                  onPressed: () async {
                    final text = _ctrl.text.trim();
                    if (text.isEmpty) return;
                    await widget.repo.addScorecardItem(title: text, rating: _rating);
                    _ctrl.clear();
                  },
                ),
              ],
            ),
            const SizedBox(height: 14),
            Expanded(
              child: StreamBuilder<List<HabitScorecardData>>(
                stream: widget.repo.watchScorecard(),
                builder: (context, snap) {
                  final items = snap.data ?? const [];
                  final plus = items.where((i) => i.rating != '-').toList();
                  final minus = items.where((i) => i.rating == '-').toList();
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: _ScorecardColumn(
                          title: '+ Keep (${plus.length})',
                          color: const Color(0xFF16A36A),
                          items: plus,
                          onToggle: (it) => widget.repo.updateScorecardRating(it.id, '-'),
                          onDelete: (it) => widget.repo.deleteScorecardItem(it.id),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _ScorecardColumn(
                          title: '− Regulate (${minus.length})',
                          color: const Color(0xFFDC6B54),
                          items: minus,
                          onToggle: (it) => widget.repo.updateScorecardRating(it.id, '+'),
                          onDelete: (it) => widget.repo.deleteScorecardItem(it.id),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ScorecardColumn extends StatelessWidget {
  const _ScorecardColumn({
    required this.title,
    required this.color,
    required this.items,
    required this.onToggle,
    required this.onDelete,
  });

  final String title;
  final Color color;
  final List<HabitScorecardData> items;
  final void Function(HabitScorecardData) onToggle;
  final void Function(HabitScorecardData) onDelete;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: color),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: items.isEmpty
                ? const Center(
                    child: Text('Empty', style: TextStyle(fontSize: 11)),
                  )
                : ListView.builder(
                    itemCount: items.length,
                    itemBuilder: (_, idx) {
                      final it = items[idx];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Row(
                          children: [
                            Expanded(
                              child: GestureDetector(
                                onTap: () => onToggle(it),
                                child: Text(
                                  it.title,
                                  style: const TextStyle(
                                      fontSize: 12, fontWeight: FontWeight.w600),
                                ),
                              ),
                            ),
                            InkWell(
                              onTap: () => onDelete(it),
                              child: const Icon(LucideIcons.trash, size: 13),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
