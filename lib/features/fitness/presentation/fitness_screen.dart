import 'dart:convert';

import 'package:drift/drift.dart' show OrderingTerm, Value;
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/providers/module_providers.dart';
import '../../../core/services/timezone_service.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/mith_glossy_ui.dart';
import '../../ai/presentation/ai_assistant_sheet.dart';
import '../../habits/data/habits_repository.dart';
import '../../journal/data/journal_repository.dart';

class FitnessScreen extends ConsumerStatefulWidget {
  const FitnessScreen({super.key});

  @override
  ConsumerState<FitnessScreen> createState() => _FitnessScreenState();
}

class _FitnessScreenState extends ConsumerState<FitnessScreen>
    with SingleTickerProviderStateMixin {
  static const _uuid = Uuid();
  late final TabController _tabs;
  String _selectedWorkoutType = 'All';
  String _issueDomainFilter = 'all'; // all, physical, mental

  static const _workoutTypes = [
    'All',
    'Strength',
    'Cardio',
    'Running',
    'Mobility',
    'Sports',
    'Yoga',
  ];

  static const _healthImpacts = <String, ({String label, Color bg, Color fg})>{
    'nourishing': (
      label: 'Nourishing',
      bg: Color(0xFFECFDF5),
      fg: Color(0xFF047857)
    ),
    'high_protein': (
      label: 'High Protein',
      bg: Color(0xFFEFF6FF),
      fg: Color(0xFF2563EB)
    ),
    'hydrating': (
      label: 'Hydrating',
      bg: Color(0xFFF0F9FF),
      fg: Color(0xFF0284C7)
    ),
    'balanced': (
      label: 'Balanced',
      bg: Color(0xFFF0FDFA),
      fg: Color(0xFF0F766E)
    ),
    'treat': (
      label: 'Treat',
      bg: Color(0xFFFFFBEB),
      fg: Color(0xFFB45309)
    ),
    'trigger': (
      label: 'Trigger',
      bg: Color(0xFFFEF2F2),
      fg: Color(0xFFB91C1C)
    ),
    'neutral': (
      label: 'Regular',
      bg: Color(0xFFF8FAFC),
      fg: Color(0xFF64748B)
    ),
  };

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 4, vsync: this);
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  String _computeSleepLabel(int? yesterdaySleepMin, int? todayWakeMin) {
    if (yesterdaySleepMin == null || todayWakeMin == null) {
      return 'Log Sleep & Wake';
    }
    int totalMins;
    if (yesterdaySleepMin >= 12 * 60) {
      totalMins = (24 * 60 - yesterdaySleepMin) + todayWakeMin;
    } else {
      totalMins = todayWakeMin >= yesterdaySleepMin
          ? todayWakeMin - yesterdaySleepMin
          : (24 * 60 - yesterdaySleepMin) + todayWakeMin;
    }
    if (totalMins <= 0 || totalMins > 16 * 60) return 'Log Sleep & Wake';
    final h = totalMins ~/ 60;
    final m = totalMins % 60;
    return '${h}h ${m.toString().padLeft(2, '0')}m';
  }

  @override
  Widget build(BuildContext context) {
    final db = ref.watch(appDatabaseProvider);
    final dateKey = ref.watch(selectedDateKeyProvider);
    final journalRepo = ref.watch(journalRepositoryProvider);
    final habitsRepo = ref.watch(habitsRepositoryProvider);
    final lifestyleRepo = ref.watch(lifestyleRepositoryProvider);
    final cs = Theme.of(context).colorScheme;
    final tz = TimezoneService.instance;
    final yesterdayKey =
        tz.dateKeyFor(tz.parseDateKey(dateKey).subtract(const Duration(days: 1)));

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Health & Fitness'),
            Text(
              'Mental & Physical Health · ${tz.formatDdMmYyyy(tz.parseDateKey(dateKey))}',
              style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Mitty Health & Fitness Coach',
            icon: const Icon(LucideIcons.sparkles),
            onPressed: () => _openMittyPrompt(
              context,
              const [],
              'Mitty — Health & Fitness Coach',
              'Review my sleep, water, food, health issues and suggest one focused Body step today.',
            ),
          ),
        ],
        bottom: TabBar(
          controller: _tabs,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          tabs: const [
            Tab(text: 'Vitals & Body'),
            Tab(text: 'Health Issues'),
            Tab(text: 'Fitness & Ideas'),
            Tab(text: 'Food & Health'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          // TAB 1: BODY VITALS (Sleep Auto-Calc, Water, Body Goals, Body Metrics)
          _buildVitalsTab(
            context,
            db,
            dateKey,
            yesterdayKey,
            journalRepo,
            habitsRepo,
            cs,
            tz,
          ),
          // TAB 2: HEALTH ISSUES (Physical + Mental -> Symptoms, Why, Fix, Assigned Habits)
          _buildIssuesTab(context, db, dateKey, habitsRepo, cs),
          // TAB 3: FITNESS UNDER HEALTH (Multiple Ideas/Plans + Workouts + Mitty)
          _buildFitnessTab(context, db, dateKey, cs, tz),
          // TAB 4: FOOD & HEALTH CONNECTION
          _buildFoodHealthTab(context, db, dateKey, lifestyleRepo, cs),
        ],
      ),
    );
  }

  Widget _buildVitalsTab(
    BuildContext context,
    AppDatabase db,
    String dateKey,
    String yesterdayKey,
    JournalRepository journalRepo,
    HabitsRepository habitsRepo,
    ColorScheme cs,
    TimezoneService tz,
  ) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
      children: [
        // 1. Auto-Calculated Sleep Card (Synced with Journal)
        StreamBuilder<JournalEntry?>(
          stream: journalRepo.watchDailyEntry(dateKey),
          builder: (context, todaySnap) {
            return StreamBuilder<JournalEntry?>(
              stream: journalRepo.watchDailyEntry(yesterdayKey),
              builder: (context, ySnap) {
                final tEntry = todaySnap.data;
                final yEntry = ySnap.data;
                final sleepDur = _computeSleepLabel(
                  yEntry?.sleepTimeMinutes,
                  tEntry?.wakeUpTimeMinutes,
                );
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(LucideIcons.moon_star,
                                color: cs.primary, size: 20),
                            const SizedBox(width: 8),
                            const Text('Sleep Duration (Auto from Journal)',
                                style: TextStyle(fontWeight: FontWeight.w700)),
                            const Spacer(),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: cs.primaryContainer,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                sleepDur,
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: cs.onPrimaryContainer,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () async {
                                  final mins = await _pickMinutes(
                                    context,
                                    yEntry?.sleepTimeMinutes ?? 23 * 60,
                                  );
                                  if (mins != null) {
                                    await journalRepo.saveDailyEntry(
                                      dateKey: yesterdayKey,
                                      sleepTimeMinutes: mins,
                                    );
                                    ref
                                        .read(mithDbSyncServiceProvider)
                                        .scheduleSync();
                                  }
                                },
                                icon: const Icon(LucideIcons.moon, size: 17),
                                label: Text(
                                  'Slept: ${JournalRepository.formatMinutesOfDay(yEntry?.sleepTimeMinutes)}',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () async {
                                  final mins = await _pickMinutes(
                                    context,
                                    tEntry?.wakeUpTimeMinutes ?? 7 * 60,
                                  );
                                  if (mins != null) {
                                    await journalRepo.saveDailyEntry(
                                      dateKey: dateKey,
                                      wakeUpTimeMinutes: mins,
                                    );
                                    ref
                                        .read(mithDbSyncServiceProvider)
                                        .scheduleSync();
                                  }
                                },
                                icon:
                                    const Icon(LucideIcons.sun, size: 17),
                                label: Text(
                                  'Woke: ${JournalRepository.formatMinutesOfDay(tEntry?.wakeUpTimeMinutes)}',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            );
          },
        ),
        const SizedBox(height: 10),

        // 2. Water Intake Card (Synced 1:1 with habit_water_target)
        StreamBuilder<WaterStatus>(
          stream: habitsRepo.watchWaterStatus(dateKey),
          builder: (context, wSnap) {
            final w = wSnap.data ??
                const WaterStatus(
                  consumedMl: 0,
                  targetMl: 3000,
                  isTargetReached: false,
                );
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(LucideIcons.droplets,
                            color: const Color(0xFF0284C7), size: 20),
                        const SizedBox(width: 8),
                        Text(
                          'Water: ${w.consumedMl} / ${w.targetMl} ml',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        const Spacer(),
                        Text(
                          '${(w.ratio * 100).round()}%',
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF0284C7),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    LinearProgressIndicator(value: w.ratio),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      children: [
                        ActionChip(
                          label: const Text('+250 ml'),
                          onPressed: () => habitsRepo.addWater(dateKey, 250),
                        ),
                        ActionChip(
                          label: const Text('+500 ml'),
                          onPressed: () => habitsRepo.addWater(dateKey, 500),
                        ),
                        if (w.consumedMl >= 250)
                          ActionChip(
                            label: const Text('-250 ml'),
                            onPressed: () => habitsRepo.addWater(dateKey, -250),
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

        // 3. Major Body Pillar Goals (from MithDB goals)
        StreamBuilder<List<Goal>>(
          stream: (db.select(db.goals)
                ..where((g) => g.pillar.equals('Body')))
              .watch(),
          builder: (context, gSnap) {
            final bodyGoals = (gSnap.data ?? const [])
                .where((g) => g.parentGoalId == null && g.status == 'active')
                .toList();
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(LucideIcons.flag, color: cs.primary, size: 20),
                        const SizedBox(width: 8),
                        const Text('Major Body Goals',
                            style: TextStyle(fontWeight: FontWeight.w700)),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (bodyGoals.isEmpty)
                      Text(
                        'Create a Body-pillar Goal in MithQuest & Fitness Plans will link directly to it.',
                        style: TextStyle(
                            fontSize: 12.5, color: cs.onSurfaceVariant),
                      )
                    else
                      for (final g in bodyGoals) ...[
                        const SizedBox(height: 6),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(g.name,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600)),
                            ),
                            Text(
                              '${g.currentValue} / ${g.targetValue} ${g.unit}',
                              style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: cs.primary),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        LinearProgressIndicator(
                          value: g.targetValue <= 0
                              ? 0
                              : (g.currentValue / g.targetValue).clamp(0.0, 1.0),
                        ),
                      ],
                  ],
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 10),

        // 3b. Dedicated Weight Plan & Trend Tracker
        _buildWeightPlanSection(context, db, dateKey, cs),
        const SizedBox(height: 10),

        // 4. Body Metrics / Weight Records
        StreamBuilder<List<HealthRecord>>(
          stream: (db.select(db.healthRecords)
                ..orderBy([(r) => OrderingTerm.desc(r.recordedDate)]))
              .watch(),
          builder: (context, hrSnap) {
            final recs = hrSnap.data ?? const [];
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(LucideIcons.scale,
                            color: cs.primary, size: 20),
                        const SizedBox(width: 8),
                        const Text('Body Metrics & Measurements',
                            style: TextStyle(fontWeight: FontWeight.w700)),
                        const Spacer(),
                        TextButton.icon(
                          onPressed: () => _openAddMetricDialog(context, db, dateKey),
                          icon: const Icon(LucideIcons.plus, size: 17),
                          label: const Text('Log'),
                        ),
                      ],
                    ),
                    if (recs.isEmpty)
                      Text('No body metrics recorded yet.',
                          style: TextStyle(
                              fontSize: 12.5, color: cs.onSurfaceVariant))
                    else
                      for (final r in recs.take(8))
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text('${r.title}: ${r.valueText} ${r.unit}',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600)),
                          subtitle: Text(r.recordedDate),
                          trailing: IconButton(
                            icon: const Icon(LucideIcons.trash,
                                size: 18),
                            onPressed: () async {
                              await (db.delete(db.healthRecords)
                                    ..where((x) => x.id.equals(r.id)))
                                  .go();
                              ref
                                  .read(mithDbSyncServiceProvider)
                                  .triggerImmediateSync();
                            },
                          ),
                        ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildIssuesTab(
    BuildContext context,
    AppDatabase db,
    String dateKey,
    HabitsRepository habitsRepo,
    ColorScheme cs,
  ) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openCreateIssueSheet(context, db, habitsRepo),
        icon: const Icon(LucideIcons.plus),
        label: const Text('Add Health Issue'),
      ),
      body: StreamBuilder<List<HealthIssue>>(
        stream: (db.select(db.healthIssues)
              ..orderBy([(i) => OrderingTerm.desc(i.updatedAt)]))
            .watch(),
        builder: (context, snap) {
          final all = snap.data ?? const [];
          final filtered = _issueDomainFilter == 'all'
              ? all
              : all.where((i) => i.domain == _issueDomainFilter).toList();

          return StreamBuilder<List<HabitStats>>(
            stream: habitsRepo.watchHabitsWithStats(dateKey),
            builder: (context, hSnap) {
              final habitStats = hSnap.data ?? const [];
              final statsById = {for (final s in habitStats) s.habit.id: s};

              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                children: [
                  Row(
                    children: [
                      for (final dom in const ['all', 'physical', 'mental'])
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(
                              dom == 'all'
                                  ? 'All'
                                  : dom == 'physical'
                                      ? 'Physical'
                                      : 'Mental',
                            ),
                            selected: _issueDomainFilter == dom,
                            onSelected: (_) =>
                                setState(() => _issueDomainFilter = dom),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (filtered.isEmpty)
                    const EmptyState(
                      icon: LucideIcons.heart_handshake,
                      title: 'No health issues documented',
                      subtitle:
                          'Track physical or mental health issues, why they happen, how to fix them, and assign habits.',
                    )
                  else
                    for (final issue in filtered)
                      _HealthIssueCard(
                        issue: issue,
                        statsById: statsById,
                        onCycleStatus: () async {
                          final next = switch (issue.status) {
                            'active' => 'improving',
                            'improving' => 'resolved',
                            _ => 'active',
                          };
                          await (db.update(db.healthIssues)
                                ..where((r) => r.id.equals(issue.id)))
                              .write(HealthIssuesCompanion(
                            status: Value(next),
                            updatedAt: Value(DateTime.now().toUtc()),
                          ));
                          ref
                              .read(mithDbSyncServiceProvider)
                              .triggerImmediateSync();
                        },
                        onToggleHabit: (hid) => habitsRepo.toggleHabitCompletion(
                          habitId: hid,
                          dateKey: dateKey,
                        ),
                        onDelete: () async {
                          await (db.delete(db.healthIssues)
                                ..where((r) => r.id.equals(issue.id)))
                              .go();
                          ref
                              .read(mithDbSyncServiceProvider)
                              .triggerImmediateSync();
                        },
                      ),
                ],
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildFitnessTab(
    BuildContext context,
    AppDatabase db,
    String dateKey,
    ColorScheme cs,
    TimezoneService tz,
  ) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openWorkoutLogger(context),
        icon: const Icon(LucideIcons.plus),
        label: const Text('Log Workout'),
      ),
      body: StreamBuilder<List<FitnessPlan>>(
        stream: (db.select(db.fitnessPlans)
              ..orderBy([(f) => OrderingTerm.desc(f.updatedAt)]))
            .watch(),
        builder: (context, planSnap) {
          final plans = planSnap.data ?? const [];
          return StreamBuilder<List<ActivityEvent>>(
            stream: (db.select(db.activityEvents)
                  ..where((e) => e.eventType.equals('FITNESS_WORKOUT'))
                  ..orderBy([(e) => OrderingTerm.desc(e.occurredAt)]))
                .watch(),
            builder: (context, snap) {
              final allEvents = snap.data ?? const [];
              final filtered = _selectedWorkoutType == 'All'
                  ? allEvents
                  : allEvents.where((e) {
                      final meta = _decodeMeta(e.metadataJson);
                      return (meta['workoutType'] ?? 'Strength') ==
                          _selectedWorkoutType;
                    }).toList();

              final weekAgo =
                  DateTime.now().toUtc().subtract(const Duration(days: 7));
              final weekEvents =
                  allEvents.where((e) => e.occurredAt.isAfter(weekAgo)).toList();
              final weekMinutes = weekEvents.fold<int>(0, (sum, e) {
                final meta = _decodeMeta(e.metadataJson);
                return sum + ((meta['durationMinutes'] as num?)?.toInt() ?? 0);
              });
              final weekCalories = weekEvents.fold<int>(0, (sum, e) {
                final meta = _decodeMeta(e.metadataJson);
                return sum + ((meta['calories'] as num?)?.toInt() ?? 0);
              });

              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          _MetricTile(
                            label: '7d Workouts',
                            value: '${weekEvents.length}',
                            color: cs.primary,
                          ),
                          _MetricTile(
                            label: 'Active Min',
                            value: '${weekMinutes}m',
                            color: const Color(0xFF0284C7),
                          ),
                          _MetricTile(
                            label: 'Est. Burn',
                            value: '$weekCalories kcal',
                            color: const Color(0xFFEAB308),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),

                  // Mitty AI + Create Fitness Idea/Plan
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        FilledButton.tonalIcon(
                          onPressed: () => _openCreateFitnessPlanSheet(context, db),
                          icon: const Icon(LucideIcons.plus, size: 17),
                          label: const Text('New Fitness Idea / Plan'),
                        ),
                        const SizedBox(width: 8),
                        ActionChip(
                          avatar: Icon(LucideIcons.sparkles,
                              size: 16, color: cs.primary),
                          label: const Text('Mitty: Generate Workout'),
                          onPressed: () => _openMittyPrompt(
                            context,
                            allEvents,
                            'Mitty — Workout Generator',
                            'Design a 35-minute workout based on my recent sessions.',
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  if (plans.isNotEmpty) ...[
                    Text('Fitness Ideas & Plans (${plans.length})',
                        style: const TextStyle(
                            fontWeight: FontWeight.w800, fontSize: 13.5)),
                    const SizedBox(height: 8),
                    for (final p in plans) ...[
                      _FitnessPlanCard(
                        plan: p,
                        onLogSession: () => _logSessionFromPlan(db, p),
                        onDelete: () async {
                          await (db.delete(db.fitnessPlans)
                                ..where((r) => r.id.equals(p.id)))
                              .go();
                          ref
                              .read(mithDbSyncServiceProvider)
                              .triggerImmediateSync();
                        },
                      ),
                      const SizedBox(height: 8),
                    ],
                    const SizedBox(height: 6),
                  ],

                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: _workoutTypes.map((t) {
                        return Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: Text(t),
                            selected: _selectedWorkoutType == t,
                            visualDensity: VisualDensity.compact,
                            onSelected: (_) =>
                                setState(() => _selectedWorkoutType = t),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: 10),

                  if (filtered.isEmpty)
                    const EmptyState(
                      icon: LucideIcons.dumbbell,
                      title: 'No workouts logged yet',
                      subtitle: 'Tap Log Workout or start from a Fitness Idea.',
                    )
                  else
                    for (final e in filtered)
                      Builder(builder: (_) {
                        final meta = _decodeMeta(e.metadataJson);
                        final title = (meta['title'] as String?) ?? 'Workout';
                        final type = (meta['workoutType'] as String?) ?? 'Strength';
                        final mins = (meta['durationMinutes'] as num?)?.toInt() ?? 0;
                        final details = (meta['details'] as String?) ?? '';
                        final intensity = (meta['intensity'] as String?) ?? 'Moderate';
                        final dateLabel = DateFormat('dd-MM-yyyy, h:mm a')
                            .format(tz.toLocal(e.occurredAt));

                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Card(
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: cs.primaryContainer,
                                child: Icon(LucideIcons.dumbbell,
                                    color: cs.primary, size: 20),
                              ),
                              title: Text(title,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600)),
                              subtitle: Text(
                                '$type • ${mins}m • $intensity${details.isNotEmpty ? '\n$details' : ''}\n$dateLabel',
                              ),
                              isThreeLine: true,
                              trailing: IconButton(
                                icon: const Icon(LucideIcons.trash,
                                    size: 18),
                                onPressed: () async {
                                  await (db.delete(db.activityEvents)
                                        ..where((r) => r.id.equals(e.id)))
                                      .go();
                                  ref
                                      .read(mithDbSyncServiceProvider)
                                      .triggerImmediateSync();
                                },
                              ),
                            ),
                          ),
                        );
                      }),
                ],
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildFoodHealthTab(
    BuildContext context,
    AppDatabase db,
    String dateKey,
    dynamic lifestyleRepo,
    ColorScheme cs,
  ) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openLogFoodWithHealthSheet(context, db, dateKey),
        icon: const Icon(LucideIcons.plus),
        label: const Text('Log Food'),
      ),
      body: StreamBuilder<List<DailyFoodLog>>(
        stream: lifestyleRepo.watchFoodLogsForDate(dateKey),
        builder: (context, fSnap) {
          final logs = fSnap.data ?? const <DailyFoodLog>[];
          final totalCals =
              logs.fold<int>(0, (s, l) => s + (l.calories ?? 0));
          final totalProt =
              logs.fold<int>(0, (s, l) => s + (l.proteinG ?? 0));
          final nourishingCount = logs
              .where((l) => [
                    'nourishing',
                    'high_protein',
                    'hydrating',
                    'balanced'
                  ].contains(l.healthImpact))
              .length;
          final triggerCount =
              logs.where((l) => l.healthImpact == 'trigger').length;

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _MetricTile(
                        label: 'Meals',
                        value: '${logs.length}',
                        color: cs.primary,
                      ),
                      _MetricTile(
                        label: 'Nourishing',
                        value: '$nourishingCount',
                        color: const Color(0xFF059669),
                      ),
                      _MetricTile(
                        label: 'Triggers',
                        value: '$triggerCount',
                        color: const Color(0xFFDC2626),
                      ),
                      if (totalCals > 0 || totalProt > 0)
                        _MetricTile(
                          label: 'Protein / Cal',
                          value: '${totalProt}g · $totalCals',
                          color: const Color(0xFF0284C7),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              if (logs.isEmpty)
                const EmptyState(
                  icon: LucideIcons.utensils,
                  title: 'No meals logged today',
                  subtitle:
                      'Log food in Daily Journal or tap Log Food here to track nutrition & triggers.',
                )
              else
                for (final log in logs) ...[
                  Builder(builder: (_) {
                    final impact = _healthImpacts[log.healthImpact] ??
                        _healthImpacts['neutral']!;
                    return Card(
                      child: ListTile(
                        title: Row(
                          children: [
                            Expanded(
                              child: Text(log.foodName,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700)),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: impact.bg,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                impact.label,
                                style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: impact.fg),
                              ),
                            ),
                          ],
                        ),
                        subtitle: Text(
                          '${log.mealCategory.toUpperCase()}'
                          '${log.calories != null ? ' • ${log.calories} kcal' : ''}'
                          '${log.proteinG != null ? ' • ${log.proteinG}g protein' : ''}'
                          '${log.healthNote.isNotEmpty ? '\n${log.healthNote}' : ''}',
                        ),
                        onTap: () =>
                            _editFoodHealthDialog(context, lifestyleRepo, log),
                        trailing: IconButton(
                          icon:
                              const Icon(LucideIcons.trash, size: 18),
                          onPressed: () => lifestyleRepo.removeFoodLog(log.id),
                        ),
                      ),
                    );
                  }),
                  const SizedBox(height: 6),
                ],
            ],
          );
        },
      ),
    );
  }

  Future<int?> _pickMinutes(BuildContext context, int initial) async {
    final res = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: (initial ~/ 60) % 24, minute: initial % 60),
    );
    if (res == null) return null;
    return res.hour * 60 + res.minute;
  }

  DateTime? _parseFlexDate(String raw) {
    final s = raw.trim();
    if (s.isEmpty) return null;
    if (RegExp(r'^\d{2}-\d{2}-\d{4}$').hasMatch(s)) {
      final p = s.split('-');
      return DateTime.tryParse('${p[2]}-${p[1]}-${p[0]}');
    }
    if (RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(s)) {
      return DateTime.tryParse(s.substring(0, 10));
    }
    return DateTime.tryParse(s);
  }

  String _formatDmySafe(String raw) {
    final dt = _parseFlexDate(raw);
    if (dt != null) return DateFormat('dd-MM-yyyy').format(dt);
    return raw;
  }

  List<Map<String, String>> _decodeWeightPlanSteps(String raw) {
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .whereType<Map>()
          .map((m) => m.map((k, v) => MapEntry('$k', '$v')))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Widget _buildWeightPlanSection(
    BuildContext context,
    AppDatabase db,
    String dateKey,
    ColorScheme cs,
  ) {
    return StreamBuilder<List<FitnessPlan>>(
      stream: (db.select(db.fitnessPlans)
            ..where((f) => f.planType.equals('weight_plan'))
            ..orderBy([(f) => OrderingTerm.desc(f.updatedAt)]))
          .watch(),
      builder: (context, wpSnap) {
        final plans = wpSnap.data ?? const <FitnessPlan>[];
        final activePlan = plans.isNotEmpty ? plans.first : null;
        final steps =
            activePlan != null ? _decodeWeightPlanSteps(activePlan.exercisesJson) : const <Map<String, String>>[];
        final planMeta = steps.isNotEmpty ? steps.first : const <String, String>{};
        final targetKg = double.tryParse(
          RegExp(r'[\d.]+').firstMatch(planMeta['sets_reps'] ?? '')?.group(0) ?? '',
        );

        return StreamBuilder<List<HealthRecord>>(
          stream: (db.select(db.healthRecords)
                ..where((r) => r.recordType.equals('weight'))
                ..orderBy([(r) => OrderingTerm.asc(r.createdAt)]))
              .watch(),
          builder: (context, wSnap) {
            final weightRecs = (wSnap.data ?? const <HealthRecord>[]).toList()
              ..sort((a, b) {
                final da = _parseFlexDate(a.recordedDate) ?? a.createdAt;
                final dbDate = _parseFlexDate(b.recordedDate) ?? b.createdAt;
                return da.compareTo(dbDate);
              });

            final parsedWeights = weightRecs
                .map((r) => (
                      rec: r,
                      kg: double.tryParse(
                        RegExp(r'[\d.]+').firstMatch(r.valueText)?.group(0) ?? '',
                      ),
                    ))
                .where((e) => e.kg != null)
                .toList();

            final latestKg =
                parsedWeights.isNotEmpty ? parsedWeights.last.kg : null;
            final prevKg = parsedWeights.length >= 2
                ? parsedWeights[parsedWeights.length - 2].kg
                : null;
            final deltaKg = (latestKg != null && prevKg != null)
                ? latestKg - prevKg
                : null;
            final toTargetKg = (latestKg != null && targetKg != null)
                ? targetKg - latestKg
                : null;

            return MithGlossyCard(
              accentBorder: cs.primary.withValues(alpha: 0.3),
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(LucideIcons.trending_down,
                          color: cs.primary, size: 20),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Weight Plan & Progress',
                          style: TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 15),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () =>
                            _openSetWeightPlanDialog(context, db, activePlan),
                        icon: const Icon(LucideIcons.target, size: 15),
                        label: Text(activePlan == null ? 'Set Plan' : 'Edit Plan'),
                      ),
                    ],
                  ),
                  if (activePlan != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      activePlan.title,
                      style: const TextStyle(
                          fontWeight: FontWeight.w700, fontSize: 13.5),
                    ),
                    if (activePlan.description.isNotEmpty)
                      Text(
                        activePlan.description,
                        style: TextStyle(
                            fontSize: 12, color: cs.onSurfaceVariant),
                      ),
                  ],
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      MithGlassPill(
                        icon: LucideIcons.scale,
                        label: latestKg != null
                            ? 'Now: ${latestKg.toStringAsFixed(1)} kg'
                            : 'No weigh-ins yet',
                        color: cs.primary,
                      ),
                      if (targetKg != null)
                        MithGlassPill(
                          icon: LucideIcons.target,
                          label: 'Target: ${targetKg.toStringAsFixed(1)} kg',
                          color: const Color(0xFF16A36A),
                        ),
                      if (toTargetKg != null)
                        MithGlassPill(
                          label:
                              '${toTargetKg >= 0 ? '+' : ''}${toTargetKg.toStringAsFixed(1)} kg to goal',
                          color: toTargetKg.abs() <= 0.5
                              ? const Color(0xFF16A36A)
                              : const Color(0xFF0284C7),
                        ),
                      if (deltaKg != null)
                        MithGlassPill(
                          label:
                              'Last: ${deltaKg >= 0 ? '+' : ''}${deltaKg.toStringAsFixed(1)} kg',
                        ),
                    ],
                  ),
                  if (parsedWeights.length >= 2) ...[
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 92,
                      child: LineChart(
                        LineChartData(
                          gridData: const FlGridData(show: false),
                          titlesData: const FlTitlesData(show: false),
                          borderData: FlBorderData(show: false),
                          lineBarsData: [
                            LineChartBarData(
                              isCurved: true,
                              color: cs.primary,
                              barWidth: 2.8,
                              dotData: const FlDotData(show: true),
                              belowBarData: BarAreaData(
                                show: true,
                                color: cs.primary.withValues(alpha: 0.12),
                              ),
                              spots: [
                                for (var i = 0; i < parsedWeights.length; i++)
                                  FlSpot(i.toDouble(), parsedWeights[i].kg!),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      if (weightRecs.isNotEmpty)
                        Expanded(
                          child: Text(
                            'Last logged: ${_formatDmySafe(weightRecs.last.recordedDate)}',
                            style: TextStyle(
                                fontSize: 11.5, color: cs.onSurfaceVariant),
                          ),
                        )
                      else
                        const Spacer(),
                      FilledButton.tonalIcon(
                        onPressed: () =>
                            _openQuickWeightLogDialog(context, db, dateKey),
                        icon: const Icon(LucideIcons.plus, size: 16),
                        label: const Text('Log Weight'),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _openSetWeightPlanDialog(
    BuildContext context,
    AppDatabase db,
    FitnessPlan? existing,
  ) async {
    final steps = existing != null ? _decodeWeightPlanSteps(existing.exercisesJson) : const <Map<String, String>>[];
    final existingTarget = steps.isNotEmpty
        ? (RegExp(r'[\d.]+').firstMatch(steps.first['sets_reps'] ?? '')?.group(0) ?? '')
        : '';
    final titleCtrl = TextEditingController(
      text: existing?.title ?? 'Lean Body Weight Plan',
    );
    final targetCtrl = TextEditingController(text: existingTarget);
    final descCtrl = TextEditingController(text: existing?.description ?? '');
    final nutCtrl = TextEditingController(text: existing?.nutritionNotes ?? '');

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? 'Create Weight Plan' : 'Update Weight Plan'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleCtrl,
                decoration: const InputDecoration(labelText: 'Plan Title'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: targetCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Target Weight (kg)'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: descCtrl,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'Weekly Strategy / Milestones'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: nutCtrl,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'Calorie / Nutrition Target'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              final title = titleCtrl.text.trim();
              if (title.isEmpty) return;
              final now = DateTime.now().toUtc();
              final tStr = targetCtrl.text.trim();
              final payload = jsonEncode([
                {
                  'name': 'Target Weight',
                  'sets_reps': tStr.isNotEmpty ? '$tStr kg' : '',
                },
              ]);
              if (existing == null) {
                await db.into(db.fitnessPlans).insert(
                      FitnessPlansCompanion.insert(
                        id: _uuid.v4(),
                        title: title,
                        planType: const Value('weight_plan'),
                        focusArea: const Value('Weight Plan'),
                        status: const Value('active'),
                        description: Value(descCtrl.text.trim()),
                        exercisesJson: Value(payload),
                        nutritionNotes: Value(nutCtrl.text.trim()),
                        createdAt: now,
                      ),
                    );
              } else {
                await (db.update(db.fitnessPlans)
                      ..where((p) => p.id.equals(existing.id)))
                    .write(
                  FitnessPlansCompanion(
                    title: Value(title),
                    description: Value(descCtrl.text.trim()),
                    exercisesJson: Value(payload),
                    nutritionNotes: Value(nutCtrl.text.trim()),
                    updatedAt: Value(now),
                  ),
                );
              }
              ref.read(mithDbSyncServiceProvider).triggerImmediateSync();
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Save Plan'),
          ),
        ],
      ),
    );
  }

  Future<void> _openQuickWeightLogDialog(
    BuildContext context,
    AppDatabase db,
    String dateKey,
  ) async {
    final valCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    var chosenDate = DateTime.now();

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) {
          final dmy = DateFormat('dd-MM-yyyy').format(chosenDate);
          return AlertDialog(
            title: const Text('Log Body Weight'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: valCtrl,
                  autofocus: true,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Weight (kg)'),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () async {
                    final picked = await showDatePicker(
                      context: ctx,
                      initialDate: chosenDate,
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2035),
                    );
                    if (picked != null) setD(() => chosenDate = picked);
                  },
                  icon: const Icon(LucideIcons.calendar, size: 16),
                  label: Text('Date: $dmy'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: noteCtrl,
                  decoration:
                      const InputDecoration(labelText: 'Optional note'),
                ),
              ],
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel')),
              FilledButton(
                onPressed: () async {
                  if (valCtrl.text.trim().isEmpty) return;
                  final now = DateTime.now().toUtc();
                  await db.into(db.healthRecords).insert(
                        HealthRecordsCompanion.insert(
                          id: _uuid.v4(),
                          recordType: const Value('weight'),
                          title: 'Weight',
                          valueText: Value(valCtrl.text.trim()),
                          unit: const Value('kg'),
                          recordedDate: dmy,
                          notes: Value(noteCtrl.text.trim()),
                          source: const Value('weight_tracker'),
                          createdAt: now,
                        ),
                      );
                  ref.read(mithDbSyncServiceProvider).triggerImmediateSync();
                  if (ctx.mounted) Navigator.pop(ctx);
                },
                child: const Text('Save'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _openAddMetricDialog(
      BuildContext context, AppDatabase db, String dateKey) async {
    final titleCtrl = TextEditingController(text: 'Weight');
    final valCtrl = TextEditingController();
    final unitCtrl = TextEditingController(text: 'kg');
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Log Body Metric'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titleCtrl,
              decoration: const InputDecoration(labelText: 'Metric (e.g. Weight)'),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: valCtrl,
                    decoration: const InputDecoration(labelText: 'Value'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: unitCtrl,
                    decoration: const InputDecoration(labelText: 'Unit'),
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              if (valCtrl.text.trim().isEmpty) return;
              final now = DateTime.now().toUtc();
              await db.into(db.healthRecords).insert(
                    HealthRecordsCompanion.insert(
                      id: _uuid.v4(),
                      recordType: Value(titleCtrl.text
                              .toLowerCase()
                              .contains('weight')
                          ? 'weight'
                          : 'observation'),
                      title: titleCtrl.text.trim(),
                      valueText: Value(valCtrl.text.trim()),
                      unit: Value(unitCtrl.text.trim()),
                      recordedDate: dateKey,
                      source: const Value('health_hub'),
                      createdAt: now,
                    ),
                  );
              ref.read(mithDbSyncServiceProvider).triggerImmediateSync();
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Future<void> _openCreateIssueSheet(
    BuildContext context,
    AppDatabase db,
    HabitsRepository habitsRepo,
  ) async {
    final titleCtrl = TextEditingController();
    final detailsCtrl = TextEditingController();
    final whyCtrl = TextEditingController();
    final fixCtrl = TextEditingController();
    final trigCtrl = TextEditingController();
    final helpCtrl = TextEditingController();
    final newHabitCtrl = TextEditingController();
    var domain = 'physical';
    var severity = 'moderate';
    String? selectedHabitId;
    final habits = await habitsRepo.watchHabits().first;

    if (!context.mounted) return;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 12,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Document Health Issue',
                    style: Theme.of(ctx)
                        .textTheme
                        .titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 10),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'physical', label: Text('Physical')),
                    ButtonSegment(value: 'mental', label: Text('Mental')),
                  ],
                  selected: {domain},
                  onSelectionChanged: (s) => setS(() => domain = s.first),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(labelText: 'Issue Title'),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: severity,
                  decoration: const InputDecoration(labelText: 'Severity'),
                  items: const [
                    DropdownMenuItem(value: 'mild', child: Text('Mild')),
                    DropdownMenuItem(value: 'moderate', child: Text('Moderate')),
                    DropdownMenuItem(value: 'high', child: Text('High')),
                  ],
                  onChanged: (v) => setS(() => severity = v ?? 'moderate'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: detailsCtrl,
                  decoration: const InputDecoration(labelText: 'Details / Symptoms'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: whyCtrl,
                  decoration:
                      const InputDecoration(labelText: 'Why do I have this?'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: fixCtrl,
                  decoration:
                      const InputDecoration(labelText: 'What can I do to fix it?'),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: trigCtrl,
                        decoration:
                            const InputDecoration(labelText: 'Trigger Foods'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: helpCtrl,
                        decoration:
                            const InputDecoration(labelText: 'Helpful Foods'),
                      ),
                    ),
                  ],
                ),
                if (habits.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: selectedHabitId,
                    decoration:
                        const InputDecoration(labelText: 'Assign Existing Habit'),
                    items: habits
                        .map((h) => DropdownMenuItem(
                            value: h.id, child: Text(h.name)))
                        .toList(),
                    onChanged: (v) => setS(() => selectedHabitId = v),
                  ),
                ],
                const SizedBox(height: 8),
                TextField(
                  controller: newHabitCtrl,
                  decoration: const InputDecoration(
                      labelText: 'Or create a new Habit for this issue'),
                ),
                const SizedBox(height: 14),
                FilledButton(
                  onPressed: () async {
                    if (titleCtrl.text.trim().isEmpty) return;
                    final now = DateTime.now().toUtc();
                    final linkedIds = <String>[
                      if (selectedHabitId != null) selectedHabitId!,
                    ];
                    if (newHabitCtrl.text.trim().isNotEmpty) {
                      final hid = await habitsRepo.createHabit(
                        name: newHabitCtrl.text.trim(),
                        categoryName: domain == 'mental' ? 'Mind' : 'Body',
                      );
                      linkedIds.add(hid);
                    }
                    await db.into(db.healthIssues).insert(
                          HealthIssuesCompanion.insert(
                            id: _uuid.v4(),
                            domain: Value(domain),
                            title: titleCtrl.text.trim(),
                            severity: Value(severity),
                            details: Value(detailsCtrl.text.trim()),
                            rootCause: Value(whyCtrl.text.trim()),
                            actionPlan: Value(fixCtrl.text.trim()),
                            triggerFoods: Value(trigCtrl.text.trim()),
                            helpfulFoods: Value(helpCtrl.text.trim()),
                            linkedHabitIdsJson: Value(jsonEncode(linkedIds)),
                            createdAt: now,
                          ),
                        );
                    ref.read(mithDbSyncServiceProvider).triggerImmediateSync();
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                  child: const Text('Save Health Issue'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openCreateFitnessPlanSheet(
      BuildContext context, AppDatabase db) async {
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final exercisesCtrl = TextEditingController();
    final nutritionCtrl = TextEditingController();
    var planType = 'idea';
    var focus = 'Strength';

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 12,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('New Fitness Idea / Routine',
                    style: Theme.of(ctx)
                        .textTheme
                        .titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 10),
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(labelText: 'Title'),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: planType,
                        decoration: const InputDecoration(labelText: 'Type'),
                        items: const [
                          DropdownMenuItem(value: 'idea', child: Text('Idea')),
                          DropdownMenuItem(
                              value: 'routine', child: Text('Routine')),
                          DropdownMenuItem(
                              value: 'program', child: Text('Program')),
                          DropdownMenuItem(
                              value: 'weight_plan',
                              child: Text('Weight Plan')),
                        ],
                        onChanged: (v) => setS(() => planType = v ?? 'idea'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: focus,
                        decoration: const InputDecoration(labelText: 'Focus'),
                        items: _workoutTypes
                            .where((t) => t != 'All')
                            .map((t) =>
                                DropdownMenuItem(value: t, child: Text(t)))
                            .toList(),
                        onChanged: (v) => setS(() => focus = v ?? 'Strength'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: descCtrl,
                  decoration: const InputDecoration(labelText: 'Description'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: exercisesCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Exercises (one per line)',
                    hintText: 'Push-ups — 3x15\nPlank — 60s',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: nutritionCtrl,
                  decoration: const InputDecoration(
                      labelText: 'Connected Nutrition Note'),
                ),
                const SizedBox(height: 14),
                FilledButton(
                  onPressed: () async {
                    if (titleCtrl.text.trim().isEmpty) return;
                    final steps = exercisesCtrl.text
                        .split('\n')
                        .map((l) => l.trim())
                        .where((l) => l.isNotEmpty)
                        .map((l) {
                      final parts = l.split('—');
                      return {
                        'name': parts[0].trim(),
                        'sets_reps': parts.length > 1 ? parts[1].trim() : '',
                      };
                    }).toList();
                    final now = DateTime.now().toUtc();
                    await db.into(db.fitnessPlans).insert(
                          FitnessPlansCompanion.insert(
                            id: _uuid.v4(),
                            title: titleCtrl.text.trim(),
                            planType: Value(planType),
                            focusArea: Value(focus),
                            status: Value(planType == 'idea' ? 'idea' : 'active'),
                            description: Value(descCtrl.text.trim()),
                            exercisesJson: Value(jsonEncode(steps)),
                            nutritionNotes: Value(nutritionCtrl.text.trim()),
                            createdAt: now,
                          ),
                        );
                    ref.read(mithDbSyncServiceProvider).triggerImmediateSync();
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                  child: const Text('Save Idea / Plan'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _logSessionFromPlan(AppDatabase db, FitnessPlan p) async {
    final now = DateTime.now().toUtc();
    final dateKey = TimezoneService.instance.todayKey();
    final id = _uuid.v4();
    await db.into(db.activityEvents).insert(
          ActivityEventsCompanion.insert(
            id: id,
            eventType: 'FITNESS_WORKOUT',
            occurredAt: now,
            dateKey: dateKey,
            sourceModule: 'fitness',
            referenceId: id,
            dedupeKey: 'FITNESS_WORKOUT:$id',
            metadataJson: Value(jsonEncode({
              'title': p.title,
              'workoutType': p.focusArea,
              'durationMinutes': 35,
              'intensity': 'Moderate',
              'calories': 210,
              'details': p.description,
              'pillar': 'Body',
              'plan_id': p.id,
            })),
            createdAt: now,
          ),
        );
    ref.read(mithDbSyncServiceProvider).triggerImmediateSync();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Logged session from "${p.title}"')),
      );
    }
  }

  Future<void> _openLogFoodWithHealthSheet(
      BuildContext context, AppDatabase db, String dateKey) async {
    final nameCtrl = TextEditingController();
    final calsCtrl = TextEditingController();
    final protCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    var meal = 'lunch';
    var impact = 'nourishing';

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 12,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Log Meal & Health Connection',
                    style: Theme.of(ctx)
                        .textTheme
                        .titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: meal,
                        decoration: const InputDecoration(labelText: 'Meal'),
                        items: const [
                          DropdownMenuItem(
                              value: 'breakfast', child: Text('Breakfast')),
                          DropdownMenuItem(value: 'lunch', child: Text('Lunch')),
                          DropdownMenuItem(
                              value: 'snacks', child: Text('Snacks')),
                          DropdownMenuItem(
                              value: 'dinner', child: Text('Dinner')),
                        ],
                        onChanged: (v) => setS(() => meal = v ?? 'lunch'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: impact,
                        decoration:
                            const InputDecoration(labelText: 'Health Impact'),
                        items: _healthImpacts.entries
                            .map((e) => DropdownMenuItem(
                                value: e.key, child: Text(e.value.label)))
                            .toList(),
                        onChanged: (v) =>
                            setS(() => impact = v ?? 'nourishing'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Food Name'),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: calsCtrl,
                        keyboardType: TextInputType.number,
                        decoration:
                            const InputDecoration(labelText: 'Calories'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: protCtrl,
                        keyboardType: TextInputType.number,
                        decoration:
                            const InputDecoration(labelText: 'Protein (g)'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: noteCtrl,
                  decoration: const InputDecoration(
                      labelText: 'How it affected your health / energy'),
                ),
                const SizedBox(height: 14),
                FilledButton(
                  onPressed: () async {
                    if (nameCtrl.text.trim().isEmpty) return;
                    await ref.read(lifestyleRepositoryProvider).logFoodItem(
                          dateKey: dateKey,
                          mealCategory: meal,
                          foodName: nameCtrl.text.trim(),
                          healthImpact: impact,
                          calories: int.tryParse(calsCtrl.text.trim()),
                          proteinG: int.tryParse(protCtrl.text.trim()),
                          healthNote: noteCtrl.text.trim(),
                        );
                    ref.read(mithDbSyncServiceProvider).triggerImmediateSync();
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                  child: const Text('Save Meal'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _editFoodHealthDialog(
      BuildContext context, dynamic lifestyleRepo, DailyFoodLog log) async {
    var impact = log.healthImpact.isEmpty ? 'neutral' : log.healthImpact;
    final noteCtrl = TextEditingController(text: log.healthNote);
    final calCtrl =
        TextEditingController(text: log.calories?.toString() ?? '');
    final protCtrl =
        TextEditingController(text: log.proteinG?.toString() ?? '');

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text(log.foodName),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: impact,
                decoration: const InputDecoration(labelText: 'Health Impact'),
                items: _healthImpacts.entries
                    .map((e) => DropdownMenuItem(
                        value: e.key, child: Text(e.value.label)))
                    .toList(),
                onChanged: (v) => setS(() => impact = v ?? 'neutral'),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: calCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Calories'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: protCtrl,
                      keyboardType: TextInputType.number,
                      decoration:
                          const InputDecoration(labelText: 'Protein (g)'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: noteCtrl,
                decoration: const InputDecoration(labelText: 'Health Note'),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                await lifestyleRepo.updateFoodLogHealth(
                  id: log.id,
                  healthImpact: impact,
                  calories: int.tryParse(calCtrl.text.trim()),
                  proteinG: int.tryParse(protCtrl.text.trim()),
                  healthNote: noteCtrl.text.trim(),
                );
                ref.read(mithDbSyncServiceProvider).triggerImmediateSync();
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  Map<String, dynamic> _decodeMeta(String raw) {
    try {
      return jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return const {};
    }
  }

  void _openMittyPrompt(
    BuildContext context,
    List<ActivityEvent> events,
    String title,
    String prompt,
  ) {
    final recentSummary = events.take(10).map((e) {
      final m = _decodeMeta(e.metadataJson);
      return '${e.dateKey}: ${m['title']} (${m['workoutType']}, ${m['durationMinutes']}m)';
    }).join('\n');

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => AiAssistantSheet(
        title: title,
        contextData: recentSummary.isEmpty
            ? 'No workouts logged yet.'
            : 'Recent Workouts:\n$recentSummary',
        defaultPrompt: prompt,
      ),
    );
  }

  Future<void> _openWorkoutLogger(BuildContext context) async {
    final titleCtrl = TextEditingController();
    final minsCtrl = TextEditingController(text: '35');
    final detailsCtrl = TextEditingController();
    var workoutType = 'Strength';
    var intensity = 'Moderate';

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 8,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Log Workout',
                    style: Theme.of(ctx)
                        .textTheme
                        .titleLarge
                        ?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 12),
                TextField(
                  controller: titleCtrl,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'Workout / Exercise',
                    hintText: 'e.g. Push Day, 5K Run, Core & Mobility',
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: workoutType,
                        decoration: const InputDecoration(labelText: 'Type'),
                        items: _workoutTypes
                            .where((t) => t != 'All')
                            .map((t) =>
                                DropdownMenuItem(value: t, child: Text(t)))
                            .toList(),
                        onChanged: (v) =>
                            setModalState(() => workoutType = v ?? 'Strength'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: minsCtrl,
                        keyboardType: TextInputType.number,
                        decoration:
                            const InputDecoration(labelText: 'Duration (min)'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: intensity,
                  decoration: const InputDecoration(labelText: 'Intensity'),
                  items: const [
                    DropdownMenuItem(value: 'Light', child: Text('Light')),
                    DropdownMenuItem(value: 'Moderate', child: Text('Moderate')),
                    DropdownMenuItem(value: 'Intense', child: Text('Intense')),
                  ],
                  onChanged: (v) =>
                      setModalState(() => intensity = v ?? 'Moderate'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: detailsCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Sets / Reps / Distance (Optional)',
                    hintText: 'e.g. 4x10 Bench, 3x12 Rows',
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () async {
                    final title = titleCtrl.text.trim();
                    if (title.isEmpty) return;
                    final mins = int.tryParse(minsCtrl.text.trim()) ?? 30;
                    final calFactor = switch (intensity) {
                      'Intense' => 9,
                      'Light' => 4,
                      _ => 6,
                    };
                    final now = DateTime.now().toUtc();
                    final dateKey = TimezoneService.instance.todayKey();
                    final id = _uuid.v4();
                    final db = ref.read(appDatabaseProvider);
                    await db.into(db.activityEvents).insert(
                          ActivityEventsCompanion.insert(
                            id: id,
                            eventType: 'FITNESS_WORKOUT',
                            occurredAt: now,
                            dateKey: dateKey,
                            sourceModule: 'fitness',
                            referenceId: id,
                            dedupeKey: 'FITNESS_WORKOUT:$id',
                            metadataJson: Value(jsonEncode({
                              'title': title,
                              'workoutType': workoutType,
                              'durationMinutes': mins,
                              'intensity': intensity,
                              'calories': mins * calFactor,
                              'details': detailsCtrl.text.trim(),
                              'pillar': 'Body',
                            })),
                            createdAt: now,
                          ),
                        );
                    ref.read(mithDbSyncServiceProvider).triggerImmediateSync();
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                  child: const Text('Save Workout'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HealthIssueCard extends StatelessWidget {
  const _HealthIssueCard({
    required this.issue,
    required this.statsById,
    required this.onCycleStatus,
    required this.onToggleHabit,
    required this.onDelete,
  });

  final HealthIssue issue;
  final Map<String, HabitStats> statsById;
  final VoidCallback onCycleStatus;
  final Future<bool> Function(String habitId) onToggleHabit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final linkedIds = _decodeStringList(issue.linkedHabitIdsJson);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Chip(
                  label: Text(issue.domain.toUpperCase(),
                      style: const TextStyle(
                          fontSize: 10, fontWeight: FontWeight.w800)),
                  visualDensity: VisualDensity.compact,
                ),
                const SizedBox(width: 6),
                ActionChip(
                  label: Text(issue.status.toUpperCase(),
                      style: const TextStyle(
                          fontSize: 10, fontWeight: FontWeight.w800)),
                  visualDensity: VisualDensity.compact,
                  onPressed: onCycleStatus,
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(LucideIcons.trash, size: 18),
                  onPressed: onDelete,
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(issue.title,
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            if (issue.details.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(issue.details,
                  style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
            ],
            if (issue.rootCause.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text('Why: ${issue.rootCause}',
                  style: const TextStyle(
                      fontSize: 12.5, fontWeight: FontWeight.w600)),
            ],
            if (issue.actionPlan.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text('Fix: ${issue.actionPlan}',
                  style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF047857))),
            ],
            if (issue.triggerFoods.isNotEmpty ||
                issue.helpfulFoods.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                '${issue.triggerFoods.isNotEmpty ? 'Avoid: ${issue.triggerFoods}  ' : ''}'
                '${issue.helpfulFoods.isNotEmpty ? 'Helpful: ${issue.helpfulFoods}' : ''}',
                style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
              ),
            ],
            if (linkedIds.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final hid in linkedIds)
                    if (statsById[hid] != null)
                      FilterChip(
                        label: Text(statsById[hid]!.habit.name),
                        selected: statsById[hid]!.completedToday,
                        onSelected: (_) => onToggleHabit(hid),
                      ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  List<String> _decodeStringList(String raw) {
    try {
      return (jsonDecode(raw) as List<dynamic>).map((e) => '$e').toList();
    } catch (_) {
      return const [];
    }
  }
}

class _FitnessPlanCard extends StatelessWidget {
  const _FitnessPlanCard({
    required this.plan,
    required this.onLogSession,
    required this.onDelete,
  });

  final FitnessPlan plan;
  final VoidCallback onLogSession;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final steps = _decodeSteps(plan.exercisesJson);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Chip(
                  label: Text(plan.planType.toUpperCase(),
                      style: const TextStyle(
                          fontSize: 10, fontWeight: FontWeight.w800)),
                  visualDensity: VisualDensity.compact,
                ),
                const SizedBox(width: 6),
                Text(plan.focusArea,
                    style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: cs.primary)),
                const Spacer(),
                TextButton(
                  onPressed: onLogSession,
                  child: const Text('Log Session'),
                ),
                IconButton(
                  icon: const Icon(LucideIcons.trash, size: 18),
                  onPressed: onDelete,
                ),
              ],
            ),
            Text(plan.title,
                style:
                    const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
            if (plan.description.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(plan.description,
                  style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
            ],
            if (steps.isNotEmpty) ...[
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final s in steps)
                    Chip(
                      label: Text(
                          '${s['name']}${s['sets_reps']?.isNotEmpty == true ? ' · ${s['sets_reps']}' : ''}'),
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
            ],
            if (plan.nutritionNotes.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text('Nutrition: ${plan.nutritionNotes}',
                  style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF047857))),
            ],
          ],
        ),
      ),
    );
  }

  List<Map<String, String>> _decodeSteps(String raw) {
    try {
      return (jsonDecode(raw) as List<dynamic>)
          .map((e) => {
                'name': '${(e as Map)['name'] ?? ''}',
                'sets_reps': '${e['sets_reps'] ?? ''}',
              })
          .toList();
    } catch (_) {
      return const [];
    }
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
