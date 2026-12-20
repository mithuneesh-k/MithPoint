import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/providers/module_providers.dart';
import '../../../core/utils/category_icons.dart';
import '../../../core/widgets/empty_state.dart';
import '../data/category_repository.dart';

class CategoryImprovementZone extends ConsumerWidget {
  const CategoryImprovementZone({
    super.key,
    required this.activeDateKey,
    this.onFilterCategory,
  });

  final String activeDateKey;
  final ValueChanged<String>? onFilterCategory;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catRepo = ref.watch(categoryRepositoryProvider);
    final currency = ref.watch(currencySymbolProvider);
    final cs = Theme.of(context).colorScheme;

    return StreamBuilder<List<CategoryZoneAnalytics>>(
      stream: catRepo.watchCategoryZoneAnalytics(activeDateKey),
      builder: (context, snap) {
        final zones = snap.data ?? const [];
        if (zones.isEmpty) {
          return const EmptyState(
            icon: Icons.trending_up_rounded,
            title: 'No category zones yet',
            subtitle:
                'Create habits, tasks, or focus sessions to see improvement analytics.',
          );
        }

        final activeZones = zones.where((z) => z.hasAnyActivity).toList();
        final avgScore = activeZones.isEmpty
            ? 0
            : (activeZones.fold<int>(0, (s, z) => s + z.zoneScore) /
                    activeZones.length)
                .round();
        final avgDelta = activeZones.isEmpty
            ? 0
            : (activeZones.fold<int>(0, (s, z) => s + z.improvementDelta) /
                    activeZones.length)
                .round();

        final topImproving = activeZones.isEmpty
            ? null
            : activeZones.reduce(
                (a, b) => a.improvementDelta >= b.improvementDelta ? a : b);

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
          children: [
            Card(
              color: cs.primaryContainer.withValues(alpha: 0.45),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.auto_graph_rounded,
                            color: cs.primary, size: 22),
                        const SizedBox(width: 8),
                        const Text(
                          'Improvement Analytics Zones',
                          style: TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 16),
                        ),
                        const Spacer(),
                        _DeltaBadge(delta: avgDelta),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        _SummaryStat(
                          label: 'Avg Zone Score',
                          value: '$avgScore%',
                        ),
                        _SummaryStat(
                          label: 'Active Zones',
                          value: '${activeZones.length} / ${zones.length}',
                        ),
                        if (topImproving != null)
                          _SummaryStat(
                            label: 'Top Momentum',
                            value: topImproving.category.name,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            for (final z in zones)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _CategoryZoneCard(
                  zone: z,
                  currencySymbol: currency,
                  onFilter: onFilterCategory == null
                      ? null
                      : () => onFilterCategory!(z.category.name),
                  onConfigure: () => _openConfigureSheet(context, ref, z),
                ),
              ),
          ],
        );
      },
    );
  }

  Future<void> _openConfigureSheet(
    BuildContext context,
    WidgetRef ref,
    CategoryZoneAnalytics zone,
  ) async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => _ConfigureCategorySheet(zone: zone),
    );
  }
}

class _SummaryStat extends StatelessWidget {
  const _SummaryStat({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
          ),
        ],
      ),
    );
  }
}

class _DeltaBadge extends StatelessWidget {
  const _DeltaBadge({required this.delta});
  final int delta;

  @override
  Widget build(BuildContext context) {
    final isUp = delta > 0;
    final isDown = delta < 0;
    final color = isUp
        ? Colors.green.shade700
        : (isDown ? Colors.orange.shade800 : Theme.of(context).colorScheme.outline);
    final bg = isUp
        ? Colors.green.withValues(alpha: 0.14)
        : (isDown
            ? Colors.orange.withValues(alpha: 0.14)
            : Theme.of(context).colorScheme.surfaceContainerHighest);
    final prefix = isUp ? '+' : '';
    final icon = isUp
        ? Icons.trending_up_rounded
        : (isDown ? Icons.trending_down_rounded : Icons.trending_flat_rounded);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
          Text(
            '$prefix$delta% 7d',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoryZoneCard extends StatelessWidget {
  const _CategoryZoneCard({
    required this.zone,
    required this.currencySymbol,
    required this.onConfigure,
    this.onFilter,
  });

  final CategoryZoneAnalytics zone;
  final String currencySymbol;
  final VoidCallback onConfigure;
  final VoidCallback? onFilter;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final cat = zone.category;
    final accent = CategoryIcons.parseHex(cat.colorHex, cs.primary);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    CategoryIcons.forName(cat.iconName),
                    color: accent,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        cat.name,
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 15.5),
                      ),
                      Text(
                        'Zone Score: ${zone.zoneScore}% • 30d Habits: ${(zone.habitRate30d * 100).round()}%',
                        style: TextStyle(
                            fontSize: 12, color: cs.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                _DeltaBadge(delta: zone.improvementDelta),
                IconButton(
                  tooltip: 'Configure & Link Category',
                  icon: const Icon(Icons.tune_rounded, size: 19),
                  onPressed: onConfigure,
                ),
              ],
            ),
            const SizedBox(height: 12),
            // 14-day pulse bars
            SizedBox(
              height: 28,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var i = 0; i < zone.dailyPulse14d.length; i++)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 1.5),
                        child: Tooltip(
                          message: 'Day ${i + 1}',
                          child: Container(
                            height: maxHeight(zone.dailyPulse14d[i]),
                            decoration: BoxDecoration(
                              color: zone.dailyPulse14d[i] > 0
                                  ? accent.withValues(
                                      alpha: 0.35 +
                                          0.65 * zone.dailyPulse14d[i])
                                  : cs.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            // Interlinked Cross-Module Metrics
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _LinkPill(
                  icon: Icons.repeat_rounded,
                  label:
                      '${zone.habitCount} habits (${(zone.habitRate7d * 100).round()}% 7d)',
                  color: accent,
                ),
                if (zone.taskTotal > 0)
                  _LinkPill(
                    icon: Icons.task_alt_rounded,
                    label: '${zone.taskDone}/${zone.taskTotal} tasks',
                    color: cs.secondary,
                  ),
                if (zone.focusMinutesTotal > 0)
                  _LinkPill(
                    icon: Icons.timer_rounded,
                    label: '${zone.focusMinutes7d}m focus (7d)',
                    color: cs.tertiary,
                  ),
                if (zone.learningCount > 0)
                  _LinkPill(
                    icon: Icons.menu_book_rounded,
                    label: '${zone.learningCount} learnings',
                    color: Colors.indigo,
                  ),
                if (zone.linkedFinanceCategoryName != null)
                  _LinkPill(
                    icon: Icons.account_balance_wallet_rounded,
                    label:
                        '${zone.linkedFinanceCategoryName}: $currencySymbol${(zone.financeSpent30dMinor / 100).toStringAsFixed(0)} (30d)',
                    color: Colors.teal,
                  ),
                if (zone.avgMoodOnActiveDays != null)
                  _LinkPill(
                    icon: Icons.mood_rounded,
                    label:
                        'Mood ${zone.avgMoodOnActiveDays!.toStringAsFixed(1)}/10',
                    color: Colors.amber.shade800,
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: cs.surfaceContainerHighest.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  Icon(Icons.lightbulb_outline_rounded,
                      size: 16, color: accent),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      zone.insight,
                      style: TextStyle(
                          fontSize: 12, color: cs.onSurfaceVariant),
                    ),
                  ),
                ],
              ),
            ),
            if (onFilter != null && zone.habitCount > 0) ...[
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: onFilter,
                  icon: const Icon(Icons.filter_alt_outlined, size: 16),
                  label: Text('View ${cat.name} Habits'),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  double maxHeight(double ratio) => 5.0 + (ratio.clamp(0.0, 1.0) * 23.0);
}

class _LinkPill extends StatelessWidget {
  const _LinkPill({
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
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _ConfigureCategorySheet extends ConsumerStatefulWidget {
  const _ConfigureCategorySheet({required this.zone});
  final CategoryZoneAnalytics zone;

  @override
  ConsumerState<_ConfigureCategorySheet> createState() =>
      _ConfigureCategorySheetState();
}

class _ConfigureCategorySheetState
    extends ConsumerState<_ConfigureCategorySheet> {
  late TextEditingController _nameCtrl;
  late String _iconName;
  late String _colorHex;
  String? _linkedFinanceId;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.zone.category.name);
    _iconName = widget.zone.category.iconName;
    _colorHex = widget.zone.category.colorHex;
    _linkedFinanceId = widget.zone.category.linkedFinanceCategoryId;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final finRepo = ref.watch(financeRepositoryProvider);

    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 12,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Configure & Link Category',
              style: Theme.of(context)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _nameCtrl,
              decoration: const InputDecoration(
                labelText: 'Category Name (cascades to Habits, Tasks & Focus)',
              ),
            ),
            const SizedBox(height: 12),
            StreamBuilder<List<FinanceCategory>>(
              stream: finRepo.watchCategories(),
              builder: (context, snap) {
                final finCats = (snap.data ?? const [])
                    .where((c) => !c.isHidden && !c.isIncome)
                    .toList();
                return DropdownButtonFormField<String?>(
                  value: finCats.any((c) => c.id == _linkedFinanceId)
                      ? _linkedFinanceId
                      : null,
                  decoration: const InputDecoration(
                    labelText: 'Link Finance Category (Optional)',
                  ),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('Auto-match by name / None'),
                    ),
                    for (final fc in finCats)
                      DropdownMenuItem<String?>(
                        value: fc.id,
                        child: Text(fc.name),
                      ),
                  ],
                  onChanged: (v) => setState(() => _linkedFinanceId = v),
                );
              },
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 96,
              child: SingleChildScrollView(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: CategoryIcons.selectableIconNames.map((name) {
                    return ChoiceChip(
                      label: Icon(CategoryIcons.forName(name), size: 18),
                      selected: _iconName == name,
                      onSelected: (_) => setState(() => _iconName = name),
                    );
                  }).toList(),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                const Text('Colour', style: TextStyle(fontSize: 13)),
                const Spacer(),
                for (final hex in CategoryRepository.paletteColors)
                  GestureDetector(
                    onTap: () => setState(() => _colorHex = hex),
                    child: Container(
                      width: 26,
                      height: 26,
                      margin: const EdgeInsets.only(left: 6),
                      decoration: BoxDecoration(
                        color: CategoryIcons.parseHex(hex, Colors.blue),
                        shape: BoxShape.circle,
                        border: _colorHex == hex
                            ? Border.all(
                                color: Theme.of(context).colorScheme.onSurface,
                                width: 2.5,
                              )
                            : null,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            FilledButton(
              onPressed: _saving
                  ? null
                  : () async {
                      setState(() => _saving = true);
                      await ref.read(categoryRepositoryProvider).updateCategory(
                            id: widget.zone.category.id,
                            name: _nameCtrl.text,
                            iconName: _iconName,
                            colorHex: _colorHex,
                            linkedFinanceCategoryId: _linkedFinanceId,
                          );
                      if (context.mounted) Navigator.pop(context);
                    },
              child: Text(_saving ? 'Saving...' : 'Save Category'),
            ),
          ],
        ),
      ),
    );
  }
}
