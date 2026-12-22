import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/providers/module_providers.dart';
import '../../../core/services/timezone_service.dart';
import '../../../core/utils/category_icons.dart';
import '../../../core/widgets/empty_state.dart';
import '../../focus/presentation/focus_screen.dart';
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

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(habitsRepositoryProvider);
    final activeDateKey = ref.watch(selectedDateKeyProvider);
    final viewMode = ref.watch(habitViewModeProvider);
    final floatingNav = ref.watch(navBarFloatingProvider);
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Habits'),
        actions: [
          if (_tab == 'habits') ...[
            IconButton(
              tooltip: _reorderMode ? 'Done Reordering' : 'Custom Order',
              icon: Icon(
                _reorderMode ? Icons.check_rounded : Icons.swap_vert_rounded,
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
                    icon: Icons.view_agenda_outlined,
                    label: 'Cards View (Current)',
                    selected: viewMode == 'cards',
                  ),
                ),
                PopupMenuItem(
                  value: 'loop',
                  child: _ViewMenuRow(
                    icon: Icons.table_rows_outlined,
                    label: 'Loop View (Matrix)',
                    selected: viewMode == 'loop',
                  ),
                ),
                PopupMenuItem(
                  value: 'jotsy',
                  child: _ViewMenuRow(
                    icon: Icons.grid_view_rounded,
                    label: 'Jotsy View (Heatmap)',
                    selected: viewMode == 'jotsy',
                  ),
                ),
                PopupMenuItem(
                  value: 'boxes',
                  child: _ViewMenuRow(
                    icon: Icons.apps_rounded,
                    label: 'Today\'s Boxes (Quick Tap)',
                    selected: viewMode == 'boxes',
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
      floatingActionButton: _tab != 'habits' || _reorderMode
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
                icon: const Icon(Icons.add_rounded),
                label: const Text('New Habit'),
              ),
            ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: SegmentedButton<String>(
              segments: const [
                ButtonSegment(
                  value: 'habits',
                  label: Text('Habits'),
                  icon: Icon(Icons.repeat_rounded, size: 17),
                ),
                ButtonSegment(
                  value: 'zones',
                  label: Text('Zones'),
                  icon: Icon(Icons.trending_up_rounded, size: 17),
                ),
                ButtonSegment(
                  value: 'stats',
                  label: Text('Stats'),
                  icon: Icon(Icons.bar_chart_rounded, size: 17),
                ),
              ],
              selected: {_tab},
              onSelectionChanged: (s) => setState(() {
                _tab = s.first;
                if (_tab != 'habits') _reorderMode = false;
              }),
            ),
          ),
          Expanded(
            child: switch (_tab) {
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
                  onCategoryChanged: (cat) =>
                      setState(() => _selectedCategory = cat),
                  onExitReorder: () => setState(() => _reorderMode = false),
                  cs: cs,
                ),
            },
          ),
        ],
      ),
    );
  }

  IconData _viewModeIcon(String mode) {
    return switch (mode) {
      'loop' => Icons.table_rows_outlined,
      'jotsy' => Icons.grid_view_rounded,
      'boxes' => Icons.apps_rounded,
      _ => Icons.view_agenda_outlined,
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
        if (selected) Icon(Icons.check_rounded, size: 16, color: cs.primary),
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
    required this.onCategoryChanged,
    required this.onExitReorder,
    required this.cs,
  });

  final HabitsRepository repo;
  final String activeDateKey;
  final String viewMode;
  final String? selectedCategory;
  final bool reorderMode;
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
                    Icon(Icons.drag_indicator_rounded,
                        size: 18, color: cs.primary),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Drag habits to set your custom order',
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
                    final accent =
                        CategoryIcons.parseHex(s.habit.colorHex, cs.primary);
                    return Card(
                      key: ValueKey(s.habit.id),
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: accent.withValues(alpha: 0.15),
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
                          '${s.habit.categoryName} • ${s.currentStreak}d streak',
                        ),
                        trailing: ReorderableDragStartListener(
                          index: index,
                          child: const Icon(Icons.drag_handle_rounded),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          );
        }

        // Collect dynamic categories present in habits
        final usedCategories = <String>{
          for (final s in allStats) s.habit.categoryName.trim(),
        }.where((c) => c.isNotEmpty).toList();

        final q = _search.trim().toLowerCase();
        final stats = allStats.where((s) {
          final matchesSearch = q.isEmpty ||
              s.habit.name.toLowerCase().contains(q) ||
              s.habit.categoryName.toLowerCase().contains(q);
          final matchesCat = widget.selectedCategory == null ||
              s.habit.categoryName.trim().toLowerCase() ==
                  widget.selectedCategory!.trim().toLowerCase();
          return matchesSearch && matchesCat;
        }).toList();

        final doneCount = stats.where((s) => s.completedToday).length;
        final pct =
            stats.isEmpty ? 0 : ((doneCount / stats.length) * 100).round();

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 112),
          children: [
            // Search + Quick 3-Way View Switcher
            Row(
              children: [
                Expanded(
                  child: TextField(
                    decoration: const InputDecoration(
                      hintText: 'Search habits...',
                      prefixIcon: Icon(Icons.search_rounded, size: 18),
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
            if (usedCategories.isNotEmpty) ...[
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: FilterChip(
                        label: const Text('All'),
                        selected: widget.selectedCategory == null,
                        onSelected: (_) => widget.onCategoryChanged(null),
                      ),
                    ),
                    for (final cat in usedCategories)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: FilterChip(
                          label: Text(cat),
                          selected: widget.selectedCategory?.toLowerCase() ==
                              cat.toLowerCase(),
                          onSelected: (sel) =>
                              widget.onCategoryChanged(sel ? cat : null),
                        ),
                      ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 8),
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
            if (stats.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: Center(child: Text('No habits match this filter.')),
              )
            else if (widget.viewMode == 'loop')
              _LoopHabitsMatrixView(
                stats: stats,
                repo: repo,
                activeDateKey: activeDateKey,
                onOpenMenu: (h, v) => _handleHabitAction(context, ref, h, v),
              )
            else if (widget.viewMode == 'jotsy')
              for (final s in stats)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _JotsyHabitTile(
                    stat: s,
                    repo: repo,
                    activeDateKey: activeDateKey,
                    onAction: (v) =>
                        _handleHabitAction(context, ref, s.habit, v),
                  ),
                )
            else if (widget.viewMode == 'boxes')
              _QuickBoxesHabitsView(
                stats: stats,
                repo: repo,
                activeDateKey: activeDateKey,
                onAction: (h, v) => _handleHabitAction(context, ref, h, v),
              )
            else
              for (final s in stats)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _HabitCard(
                    stat: s,
                    repo: repo,
                    activeDateKey: activeDateKey,
                    last7: last7,
                    onAction: (v) =>
                        _handleHabitAction(context, ref, s.habit, v),
                  ),
                ),
          ],
        );
      },
    );
  }

  void _handleHabitAction(
    BuildContext context,
    WidgetRef ref,
    Habit h,
    String action,
  ) {
    if (action == 'focus') {
      ref.read(focusTimerProvider.notifier).configure(
            label: h.name,
            categoryName: h.categoryName,
          );
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const FocusScreen()),
      );
    } else if (action == 'edit') {
      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        builder: (_) => HabitFormSheet(existing: h),
      );
    } else if (action == 'delete') {
      widget.repo.deleteHabit(h.id);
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
            icon: Icons.view_agenda_outlined,
            tooltip: 'Cards',
            selected: viewMode == 'cards',
            onTap: () => onSelect('cards'),
          ),
          _pillBtn(
            context,
            icon: Icons.table_rows_outlined,
            tooltip: 'Loop',
            selected: viewMode == 'loop',
            onTap: () => onSelect('loop'),
          ),
          _pillBtn(
            context,
            icon: Icons.grid_view_rounded,
            tooltip: 'Jotsy',
            selected: viewMode == 'jotsy',
            onTap: () => onSelect('jotsy'),
          ),
          _pillBtn(
            context,
            icon: Icons.apps_rounded,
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

/// Loop Habit Tracker inspired compact multi-day matrix view.
class _LoopHabitsMatrixView extends StatelessWidget {
  const _LoopHabitsMatrixView({
    required this.stats,
    required this.repo,
    required this.activeDateKey,
    required this.onOpenMenu,
  });

  final List<HabitStats> stats;
  final HabitsRepository repo;
  final String activeDateKey;
  final void Function(Habit habit, String action) onOpenMenu;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tz = TimezoneService.instance;
    final anchor = tz.parseDateKey(activeDateKey);
    final days = List.generate(
      5,
      (i) => tz.dateKeyFor(anchor.subtract(Duration(days: 4 - i))),
    );

    return Card(
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(14, 10, 10, 8),
            decoration: BoxDecoration(
              color: cs.surfaceContainerHighest.withValues(alpha: 0.4),
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(18)),
            ),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'HABIT',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.6,
                    ),
                  ),
                ),
                for (final key in days)
                  SizedBox(
                    width: 38,
                    child: Column(
                      children: [
                        Text(
                          DateFormat('E')
                              .format(tz.parseDateKey(key))
                              .toUpperCase()
                              .substring(0, 3),
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: key == activeDateKey
                                ? FontWeight.w800
                                : FontWeight.w500,
                            color: key == activeDateKey
                                ? cs.primary
                                : cs.onSurfaceVariant,
                          ),
                        ),
                        Text(
                          '${tz.parseDateKey(key).day}',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: key == activeDateKey
                                ? FontWeight.w800
                                : FontWeight.w600,
                            color: key == activeDateKey
                                ? cs.primary
                                : cs.onSurface,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const Divider(height: 1),
          for (var i = 0; i < stats.length; i++) ...[
            _LoopHabitRow(
              stat: stats[i],
              days: days,
              activeDateKey: activeDateKey,
              repo: repo,
              onOpenMenu: (v) => onOpenMenu(stats[i].habit, v),
            ),
            if (i < stats.length - 1) const Divider(height: 1),
          ],
        ],
      ),
    );
  }
}

class _LoopHabitRow extends StatelessWidget {
  const _LoopHabitRow({
    required this.stat,
    required this.days,
    required this.activeDateKey,
    required this.repo,
    required this.onOpenMenu,
  });

  final HabitStats stat;
  final List<String> days;
  final String activeDateKey;
  final HabitsRepository repo;
  final ValueChanged<String> onOpenMenu;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final h = stat.habit;
    final accent = CategoryIcons.parseHex(h.colorHex, cs.primary);
    final scoreRatio = days.isEmpty
        ? 0.0
        : stat.completedDateKeys.where(days.contains).length / days.length;

    return InkWell(
      onTap: () => onOpenMenu('edit'),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
        child: Row(
          children: [
            SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                key: ValueKey('${h.id}_${scoreRatio.toStringAsFixed(2)}'),
                value: scoreRatio.clamp(0.0, 1.0),
                strokeWidth: 3,
                color: accent,
                backgroundColor: cs.surfaceContainerHighest,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    h.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 13.5,
                    ),
                  ),
                  Text(
                    '${h.categoryName} • ${stat.currentStreak}d',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            for (final key in days)
              SizedBox(
                width: 38,
                height: 36,
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () {
                    if (stat.isMeasurable && key == activeDateKey) {
                      _promptMeasurable(context);
                    } else {
                      repo.toggleHabitCompletion(habitId: h.id, dateKey: key);
                    }
                  },
                  child: Center(
                    child: stat.completedDateKeys.contains(key)
                        ? Icon(Icons.check_rounded, size: 20, color: accent)
                        : Icon(
                            Icons.close_rounded,
                            size: 16,
                            color: cs.onSurfaceVariant.withValues(alpha: 0.35),
                          ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _promptMeasurable(BuildContext context) async {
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
            labelText:
                'Progress / ${stat.habit.targetValue} ${stat.habit.unit}',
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

/// Jotsy-inspired minimalist habit card with a 36-day consistency heatmap.
class _JotsyHabitTile extends StatelessWidget {
  const _JotsyHabitTile({
    required this.stat,
    required this.repo,
    required this.activeDateKey,
    required this.onAction,
  });

  final HabitStats stat;
  final HabitsRepository repo;
  final String activeDateKey;
  final ValueChanged<String> onAction;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final h = stat.habit;
    final accent = CategoryIcons.parseHex(h.colorHex, cs.primary);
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
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    CategoryIcons.forName(h.iconName),
                    color: accent,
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
                        '${h.categoryName} • ${stat.currentStreak}d streak • ${stat.totalCompletions} total',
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
                        : cs.surfaceContainerHighest,
                    foregroundColor:
                        stat.completedToday ? Colors.white : cs.onSurface,
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 6),
                  ),
                  icon: Icon(
                    stat.completedToday
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked_rounded,
                    size: 16,
                  ),
                  label: Text(
                    stat.isMeasurable
                        ? '${stat.todayProgress}/${h.targetValue}'
                        : (stat.completedToday ? 'Done' : 'Log'),
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
                PopupMenuButton<String>(
                  onSelected: onAction,
                  itemBuilder: (_) => [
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
                          : cs.surfaceContainerHighest.withValues(alpha: 0.5),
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
    required this.repo,
    required this.activeDateKey,
    required this.last7,
    required this.onAction,
  });

  final HabitStats stat;
  final HabitsRepository repo;
  final String activeDateKey;
  final List<String> last7;
  final ValueChanged<String> onAction;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tz = TimezoneService.instance;
    final h = stat.habit;
    final accent = CategoryIcons.parseHex(h.colorHex, cs.primary);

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
                          : CategoryIcons.forName(h.iconName),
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
                PopupMenuButton<String>(
                  onSelected: onAction,
                  itemBuilder: (_) => [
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

/// Home-style popping habit boxes view for fast one-tap completion.
class _QuickBoxesHabitsView extends StatelessWidget {
  const _QuickBoxesHabitsView({
    required this.stats,
    required this.repo,
    required this.activeDateKey,
    required this.onAction,
  });

  final List<HabitStats> stats;
  final HabitsRepository repo;
  final String activeDateKey;
  final void Function(Habit habit, String action) onAction;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: stats.map((s) {
            final h = s.habit;
            final accent = CategoryIcons.parseHex(h.colorHex, cs.primary);
            final done = s.completedToday;
            return InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () {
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
                  color: done
                      ? accent.withValues(alpha: 0.18)
                      : cs.surfaceContainerHighest.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: done
                        ? accent
                        : cs.outlineVariant.withValues(alpha: 0.4),
                    width: done ? 1.5 : 1.0,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      done
                          ? Icons.check_circle_rounded
                          : CategoryIcons.forName(h.iconName),
                      size: 18,
                      color: done ? accent : cs.onSurfaceVariant,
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
