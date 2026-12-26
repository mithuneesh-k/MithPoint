import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/module_providers.dart';
import '../../../core/services/timezone_service.dart';
import '../../../core/utils/category_icons.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/section_header.dart';
import '../data/focus_timer_controller.dart';

class FocusScreen extends ConsumerStatefulWidget {
  const FocusScreen({super.key});

  @override
  ConsumerState<FocusScreen> createState() => _FocusScreenState();
}

class _FocusScreenState extends ConsumerState<FocusScreen> {
  final _labelCtrl = TextEditingController();
  String _historySearch = '';

  @override
  void initState() {
    super.initState();
    _labelCtrl.text = ref.read(focusTimerProvider).label;
  }

  @override
  void dispose() {
    _labelCtrl.dispose();
    super.dispose();
  }

  String _formatClock(int totalSeconds) {
    final m = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final s = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Future<void> _pickCustomMinutes(
    BuildContext context,
    FocusTimerController ctrl,
    int currentMins,
  ) async {
    final c = TextEditingController(text: '$currentMins');
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Custom Duration (minutes)'),
        content: TextField(
          controller: c,
          keyboardType: TextInputType.number,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Minutes (1–180)'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              final mins = int.tryParse(c.text.trim());
              if (mins == null || mins < 1 || mins > 180) return;
              ctrl.configure(durationMinutes: mins);
              Navigator.pop(ctx);
            },
            child: const Text('Set'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final timerState = ref.watch(focusTimerProvider);
    final timerCtrl = ref.read(focusTimerProvider.notifier);
    final focusRepo = ref.watch(focusRepositoryProvider);
    final cs = Theme.of(context).colorScheme;
    final tz = TimezoneService.instance;

    final displaySeconds = timerState.isStopwatch
        ? timerState.elapsedSeconds
        : timerState.remainingSeconds;

    return Scaffold(
      appBar: AppBar(title: const Text('Focus & Time')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: FocusModeType.values.map((m) {
                final selected = timerState.mode == m;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(m.displayName),
                    selected: selected,
                    onSelected: timerState.isActive
                        ? null
                        : (_) => timerCtrl.configure(mode: m),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 18),
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
              child: Column(
                children: [
                  SizedBox(
                    width: 210,
                    height: 210,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        SizedBox(
                          width: 210,
                          height: 210,
                          child: CircularProgressIndicator(
                            value: timerState.isStopwatch
                                ? (timerState.isRunning ? null : 0)
                                : (1.0 - timerState.progress),
                            strokeWidth: 10,
                            backgroundColor:
                                cs.surfaceContainerHighest.withValues(alpha: 0.5),
                          ),
                        ),
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _formatClock(displaySeconds),
                              style: const TextStyle(
                                fontSize: 42,
                                fontWeight: FontWeight.w800,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              timerState.mode.displayName,
                              style: TextStyle(color: cs.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (!timerState.isStopwatch && !timerState.isActive) ...[
                    const SizedBox(height: 16),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 6,
                      children: [
                        for (final mins in (timerState.mode ==
                                    FocusModeType.shortBreak ||
                                timerState.mode == FocusModeType.longBreak
                            ? [5, 10, 15, 20]
                            : [15, 25, 30, 45, 60]))
                          ActionChip(
                            label: Text('${mins}m'),
                            onPressed: () =>
                                timerCtrl.configure(durationMinutes: mins),
                          ),
                        ActionChip(
                          label: const Text('Custom'),
                          onPressed: () => _pickCustomMinutes(
                            context,
                            timerCtrl,
                            timerState.plannedSeconds ~/ 60,
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 18),
                  TextField(
                    controller: _labelCtrl,
                    enabled: !timerState.isActive,
                    decoration: const InputDecoration(
                      labelText: 'Session Label',
                      prefixIcon: Icon(LucideIcons.tag),
                    ),
                    onChanged: (v) => timerCtrl.configure(label: v),
                  ),
                  const SizedBox(height: 10),
                  StreamBuilder<List<LifeCategory>>(
                    stream: ref.watch(categoryRepositoryProvider).watchCategories(),
                    builder: (context, catSnap) {
                      final cats = catSnap.data ?? const [];
                      if (cats.isEmpty) return const SizedBox.shrink();
                      return SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (final cat in cats)
                              Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: ChoiceChip(
                                  avatar: Icon(
                                    CategoryIcons.forName(cat.iconName),
                                    size: 15,
                                  ),
                                  label: Text(cat.name),
                                  selected: timerState.categoryName
                                          .toLowerCase() ==
                                      cat.name.toLowerCase(),
                                  onSelected: timerState.isActive
                                      ? null
                                      : (sel) => timerCtrl.configure(
                                            categoryName: sel ? cat.name : '',
                                          ),
                                ),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
                  if (timerState.mode == FocusModeType.pomodoro ||
                      timerState.mode == FocusModeType.shortBreak ||
                      timerState.mode == FocusModeType.longBreak)
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Auto-transition to break / next round'),
                      value: timerCtrl.autoTransition,
                      onChanged: (v) => timerCtrl.setAutoTransition(v),
                    ),
                  const SizedBox(height: 18),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (!timerState.isRunning)
                        FilledButton.icon(
                          onPressed: timerCtrl.start,
                          icon: const Icon(LucideIcons.play),
                          label: Text(timerState.isPaused ? 'Resume' : 'Start'),
                        )
                      else
                        FilledButton.tonalIcon(
                          onPressed: timerCtrl.pause,
                          icon: const Icon(LucideIcons.pause),
                          label: const Text('Pause'),
                        ),
                      const SizedBox(width: 10),
                      if (timerState.isStopwatch && timerState.isActive)
                        FilledButton.icon(
                          onPressed: timerCtrl.finishStopwatch,
                          icon: const Icon(LucideIcons.check),
                          label: const Text('Save'),
                        ),
                      if (timerState.isActive) ...[
                        const SizedBox(width: 10),
                        OutlinedButton.icon(
                          onPressed: timerCtrl.reset,
                          icon: const Icon(LucideIcons.refresh_cw),
                          label: const Text('Reset'),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          StreamBuilder<List<FocusSession>>(
            stream: focusRepo.watchSessions(),
            builder: (context, snap) {
              final all = snap.data ?? const [];
              final todayKey = tz.todayKey();
              final now = tz.now();
              final weekCutoff = now.subtract(const Duration(days: 7));
              final monthCutoff = DateTime(now.year, now.month, 1);

              final todayMins = all
                      .where((s) => s.dateKey == todayKey)
                      .fold<int>(0, (sum, s) => sum + s.actualDurationSeconds) ~/
                  60;
              final weekMins = all
                      .where((s) => s.startedAt.isAfter(weekCutoff.toUtc()))
                      .fold<int>(0, (sum, s) => sum + s.actualDurationSeconds) ~/
                  60;
              final monthMins = all
                      .where((s) => s.startedAt.isAfter(monthCutoff.toUtc()))
                      .fold<int>(0, (sum, s) => sum + s.actualDurationSeconds) ~/
                  60;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SectionHeader(title: 'Focus Reports'),
                  Row(
                    children: [
                      _FocusStatCard(label: 'Today', minutes: todayMins),
                      const SizedBox(width: 8),
                      _FocusStatCard(label: '7 Days', minutes: weekMins),
                      const SizedBox(width: 8),
                      _FocusStatCard(label: 'This Month', minutes: monthMins),
                    ],
                  ),
                  const SizedBox(height: 18),
                  SectionHeader(
                    title: 'Session History',
                    subtitle: '${all.length} completed',
                  ),
                  if (all.isNotEmpty) ...[
                    TextField(
                      decoration: const InputDecoration(
                        hintText: 'Search focus sessions...',
                        prefixIcon: Icon(LucideIcons.search, size: 18),
                        isDense: true,
                      ),
                      onChanged: (v) => setState(() => _historySearch = v),
                    ),
                    const SizedBox(height: 8),
                  ],
                  if (all.isEmpty)
                    const Card(
                      child: EmptyState(
                        icon: LucideIcons.timer,
                        title: 'No focus sessions yet',
                        subtitle:
                            'Complete a Pomodoro, timer, or stopwatch session to log it automatically.',
                      ),
                    )
                  else
                    Builder(builder: (context) {
                      final q = _historySearch.trim().toLowerCase();
                      final filtered = q.isEmpty
                          ? all
                          : all
                              .where((s) =>
                                  s.label.toLowerCase().contains(q) ||
                                  s.sessionType.toLowerCase().contains(q))
                              .toList();
                      return Card(
                        child: ListView.separated(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: filtered.length.clamp(0, 30),
                          separatorBuilder: (_, __) => Divider(
                            height: 1,
                            color: cs.outlineVariant.withValues(alpha: 0.3),
                          ),
                          itemBuilder: (context, i) {
                            final s = filtered[i];
                          final mins = (s.actualDurationSeconds / 60).round();
                          return ListTile(
                            leading: CircleAvatar(
                              backgroundColor:
                                  cs.primary.withValues(alpha: 0.12),
                              child: Icon(LucideIcons.timer,
                                  color: cs.primary, size: 20),
                            ),
                            title: Text(s.label,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600)),
                            subtitle: Text(
                              '${s.sessionType} • ${DateFormat('dd-MM-yyyy, h:mm a').format(tz.toLocal(s.startedAt))}',
                            ),
                            trailing: Text(
                              '${mins}m',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: cs.primary,
                              ),
                            ),
                          );
                        },
                      ),
                    );
                    }),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _FocusStatCard extends StatelessWidget {
  const _FocusStatCard({required this.label, required this.minutes});
  final String label;
  final int minutes;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
              const SizedBox(height: 4),
              Text(
                '${minutes}m',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: cs.primary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
