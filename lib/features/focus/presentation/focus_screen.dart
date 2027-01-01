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

  Future<void> _savePresetDialog(
    BuildContext context,
    FocusTimerController ctrl,
    FocusTimerState state,
  ) async {
    final nameCtrl = TextEditingController(
      text: state.label.trim().isNotEmpty
          ? state.label.trim()
          : '${state.plannedSeconds ~/ 60}m ${state.mode.displayName}',
    );
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Save Focus Preset'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: nameCtrl,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Preset Name',
                hintText: 'e.g. 30m Coding Session',
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Duration: ${state.plannedSeconds ~/ 60} min • Mode: ${state.mode.displayName}',
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(ctx).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              final name = nameCtrl.text.trim();
              if (name.isEmpty) return;
              await ctrl.savePreset(
                FocusPreset(
                  id: 'preset_${DateTime.now().millisecondsSinceEpoch}',
                  name: name,
                  modeCode: state.mode.code,
                  durationMinutes: (state.plannedSeconds ~/ 60).clamp(1, 180),
                  linkedHabitId: state.linkedHabitId,
                ),
              );
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Save Preset'),
          ),
        ],
      ),
    );
    nameCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<FocusTimerState>(focusTimerProvider, (prev, next) {
      if (next.completionNonce > (prev?.completionNonce ?? 0) && mounted) {
        final lbl = next.lastCompletedLabel ?? next.label;
        showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            icon: const Icon(LucideIcons.circle_check,
                size: 40, color: Color(0xFF16A34A)),
            title: const Text('Timer Complete!'),
            content: Text(
              next.linkedHabitId != null && next.linkedHabitId!.isNotEmpty
                  ? '"$lbl" finished and your linked habit was marked complete.'
                  : '"$lbl" session completed.',
            ),
            actions: [
              FilledButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Done'),
              ),
            ],
          ),
        );
      }
    });

    final timerState = ref.watch(focusTimerProvider);
    final timerCtrl = ref.read(focusTimerProvider.notifier);
    final focusRepo = ref.watch(focusRepositoryProvider);
    final habitsRepo = ref.watch(habitsRepositoryProvider);
    final presets = timerCtrl.getPresets();
    final cs = Theme.of(context).colorScheme;
    final tz = TimezoneService.instance;

    final displaySeconds = timerState.isStopwatch
        ? timerState.elapsedSeconds
        : timerState.remainingSeconds;

    final pattern = ZenBreathingPattern.byId(timerState.breathingPatternId);
    final breathInfo = pattern.phaseAt(timerState.elapsedSeconds);
    final isZenMode = timerState.mode.isZen;
    final zenAccent = const Color(0xFF0D9488);

    if (_labelCtrl.text != timerState.label && !timerState.isActive) {
      _labelCtrl.text = timerState.label;
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Focus & Zen'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: FilledButton.tonalIcon(
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const _ZenSanctuaryScreen(),
                  ),
                );
              },
              icon: const Icon(LucideIcons.sparkles, size: 16),
              label: const Text('Zen Mode'),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ...FocusModeType.values.map((m) {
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
                }),
                for (final p in presets)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: InputChip(
                      avatar: const Icon(LucideIcons.bookmark, size: 14),
                      label: Text('${p.name} (${p.durationMinutes}m)'),
                      selected: timerState.label == p.name &&
                          timerState.plannedSeconds == p.durationMinutes * 60,
                      onSelected: timerState.isActive
                          ? null
                          : (_) {
                              final mode = FocusModeType.values.firstWhere(
                                (m) => m.code == p.modeCode,
                                orElse: () => FocusModeType.countdown,
                              );
                              timerCtrl.configure(
                                mode: mode,
                                label: p.name,
                                durationMinutes: p.durationMinutes,
                                linkedHabitId: p.linkedHabitId,
                                clearLinkedHabit: p.linkedHabitId == null,
                              );
                            },
                      onDeleted: timerState.isActive
                          ? null
                          : () => timerCtrl.deletePreset(p.id),
                    ),
                  ),
                if (!timerState.isActive && !timerState.isStopwatch)
                  ActionChip(
                    avatar: const Icon(LucideIcons.plus, size: 15),
                    label: const Text('Save Preset'),
                    onPressed: () =>
                        _savePresetDialog(context, timerCtrl, timerState),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
              child: Column(
                children: [
                  if (timerState.mode == FocusModeType.breathing) ...[
                    const SizedBox(height: 6),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 900),
                      curve: Curves.easeInOut,
                      width: 170 * (timerState.isRunning ? breathInfo.$3 : 0.72),
                      height: 170 * (timerState.isRunning ? breathInfo.$3 : 0.72),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          colors: [
                            zenAccent.withValues(alpha: 0.85),
                            cs.primary.withValues(alpha: 0.85),
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: zenAccent.withValues(alpha: 0.25),
                            blurRadius: 28,
                            spreadRadius: 4,
                          ),
                        ],
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            timerState.isRunning ? breathInfo.$1 : 'Ready',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            timerState.isRunning
                                ? '${breathInfo.$2}s'
                                : _formatClock(displaySeconds),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 28,
                              fontWeight: FontWeight.w900,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      '${pattern.name} • ${_formatClock(displaySeconds)} left • ${breathInfo.$4} cycles',
                      style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                    ),
                    if (!timerState.isActive) ...[
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        alignment: WrapAlignment.center,
                        children: ZenBreathingPattern.all.map((p) {
                          return ChoiceChip(
                            label: Text('${p.name} (${p.badge})'),
                            selected: timerState.breathingPatternId == p.id,
                            onSelected: (_) =>
                                timerCtrl.configure(breathingPatternId: p.id, label: p.name),
                          );
                        }).toList(),
                      ),
                    ],
                  ] else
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
                              color: isZenMode ? zenAccent : null,
                              backgroundColor:
                                  cs.surfaceContainerHighest.withValues(alpha: 0.5),
                            ),
                          ),
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (timerState.mode == FocusModeType.meditation)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 4),
                                  child: Icon(
                                    LucideIcons.flower_2,
                                    size: 20,
                                    color: zenAccent,
                                  ),
                                ),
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
                                FocusModeType.breathing
                            ? [2, 5, 10, 15]
                            : timerState.mode == FocusModeType.meditation
                                ? [5, 10, 15, 20, 30]
                                : timerState.mode == FocusModeType.shortBreak ||
                                        timerState.mode ==
                                            FocusModeType.longBreak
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
                  StreamBuilder<List<Habit>>(
                    stream: habitsRepo.watchHabits(),
                    builder: (context, hSnap) {
                      final habits = hSnap.data ?? const <Habit>[];
                      final currentLink = habits.any(
                              (h) => h.id == timerState.linkedHabitId)
                          ? timerState.linkedHabitId
                          : null;
                      return DropdownButtonFormField<String?>(
                        isExpanded: true,
                        value: currentLink,
                        decoration: const InputDecoration(
                          isDense: true,
                          labelText: 'Link to Habit (auto-complete when done)',
                          prefixIcon: Icon(LucideIcons.repeat, size: 18),
                          border: OutlineInputBorder(),
                        ),
                        items: [
                          const DropdownMenuItem<String?>(
                            value: null,
                            child: Text('No linked habit'),
                          ),
                          ...habits.map((h) => DropdownMenuItem<String?>(
                                value: h.id,
                                child: Text(h.name),
                              )),
                        ],
                        onChanged: timerState.isActive
                            ? null
                            : (v) => timerCtrl.setModeLinkedHabit(
                                  timerState.mode,
                                  v,
                                ),
                      );
                    },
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
                        )
                      else if (timerState.isActive)
                        FilledButton.tonalIcon(
                          onPressed: timerCtrl.stopAndLogEarly,
                          icon: const Icon(LucideIcons.check),
                          label: const Text('Finish'),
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
                          final isZenRow = s.sessionType == 'breathing' ||
                              s.sessionType == 'meditation';
                          final rowColor =
                              isZenRow ? const Color(0xFF0D9488) : cs.primary;
                          return ListTile(
                            leading: CircleAvatar(
                              backgroundColor:
                                  rowColor.withValues(alpha: 0.12),
                              child: Icon(
                                s.sessionType == 'breathing'
                                    ? LucideIcons.wind
                                    : s.sessionType == 'meditation'
                                        ? LucideIcons.flower_2
                                        : LucideIcons.timer,
                                color: rowColor,
                                size: 20,
                              ),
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
                                color: rowColor,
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

class _ZenSanctuaryScreen extends ConsumerWidget {
  const _ZenSanctuaryScreen();

  String _formatClock(int totalSeconds) {
    final m = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final s = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final timerState = ref.watch(focusTimerProvider);
    final timerCtrl = ref.read(focusTimerProvider.notifier);
    final pattern = ZenBreathingPattern.byId(timerState.breathingPatternId);
    final breathInfo = pattern.phaseAt(timerState.elapsedSeconds);
    final displaySeconds = timerState.isStopwatch
        ? timerState.elapsedSeconds
        : timerState.remainingSeconds;

    return Scaffold(
      body: Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF071124), Color(0xFF0B1C2C), Color(0xFF082224)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        const Icon(LucideIcons.sparkles,
                            color: Color(0xFF34D399), size: 20),
                        const SizedBox(width: 8),
                        Text(
                          'Zen Mode • ${timerState.mode.displayName}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                          ),
                        ),
                      ],
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(LucideIcons.x, color: Colors.white70),
                    ),
                  ],
                ),
                const Spacer(),
                if (timerState.mode == FocusModeType.breathing) ...[
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 900),
                    curve: Curves.easeInOut,
                    width: 240 * (timerState.isRunning ? breathInfo.$3 : 0.72),
                    height: 240 * (timerState.isRunning ? breathInfo.$3 : 0.72),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: const LinearGradient(
                        colors: [Color(0xFF10B981), Color(0xFF0EA5E9)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color:
                              const Color(0xFF10B981).withValues(alpha: 0.35),
                          blurRadius: 48,
                          spreadRadius: 8,
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          timerState.isRunning ? breathInfo.$1 : 'Breathe',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          timerState.isRunning
                              ? '${breathInfo.$2}s'
                              : _formatClock(displaySeconds),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 38,
                            fontWeight: FontWeight.w900,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    '${pattern.name} (${pattern.badge}) • ${_formatClock(displaySeconds)} left',
                    style: const TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                ] else ...[
                  Container(
                    width: 240,
                    height: 240,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white.withValues(alpha: 0.06),
                      border: Border.all(
                        color: const Color(0xFF34D399).withValues(alpha: 0.4),
                        width: 2,
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          _formatClock(displaySeconds),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 52,
                            fontWeight: FontWeight.w900,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          timerState.label,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const Spacer(),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: const Color(0xFF0F172A),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 28, vertical: 14),
                      ),
                      onPressed: timerState.isRunning
                          ? timerCtrl.pause
                          : timerCtrl.start,
                      icon: Icon(timerState.isRunning
                          ? LucideIcons.pause
                          : LucideIcons.play),
                      label: Text(timerState.isRunning
                          ? 'Pause'
                          : (timerState.isPaused ? 'Resume' : 'Start')),
                    ),
                    if (timerState.isActive) ...[
                      const SizedBox(width: 12),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: const BorderSide(color: Colors.white30),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 20, vertical: 14),
                        ),
                        onPressed: () async {
                          await timerCtrl.stopAndLogEarly();
                          if (context.mounted) Navigator.of(context).pop();
                        },
                        icon: const Icon(LucideIcons.check),
                        label: const Text('Finish'),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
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
