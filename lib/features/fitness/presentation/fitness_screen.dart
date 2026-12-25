import 'dart:convert';

import 'package:drift/drift.dart' show OrderingTerm, Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/services/timezone_service.dart';
import '../../../core/widgets/empty_state.dart';
import '../../ai/presentation/ai_assistant_sheet.dart';

class FitnessScreen extends ConsumerStatefulWidget {
  const FitnessScreen({super.key});

  @override
  ConsumerState<FitnessScreen> createState() => _FitnessScreenState();
}

class _FitnessScreenState extends ConsumerState<FitnessScreen> {
  static const _uuid = Uuid();
  String _selectedType = 'All';

  static const _workoutTypes = [
    'All',
    'Strength',
    'Cardio',
    'Running',
    'Mobility',
    'Sports',
  ];

  @override
  Widget build(BuildContext context) {
    final db = ref.watch(appDatabaseProvider);
    final cs = Theme.of(context).colorScheme;
    final tz = TimezoneService.instance;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Fitness'),
        actions: [
          IconButton(
            tooltip: 'Mitty Fitness Coach',
            icon: const Icon(Icons.auto_awesome_rounded),
            onPressed: () => _openMittyCoach(context, const []),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openWorkoutLogger(context),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Log Workout'),
      ),
      body: StreamBuilder<List<ActivityEvent>>(
        stream: (db.select(db.activityEvents)
              ..where((e) => e.eventType.equals('FITNESS_WORKOUT'))
              ..orderBy([(e) => OrderingTerm.desc(e.occurredAt)]))
            .watch(),
        builder: (context, snap) {
          final allEvents = snap.data ?? const [];
          final filtered = _selectedType == 'All'
              ? allEvents
              : allEvents.where((e) {
                  final meta = _decodeMeta(e.metadataJson);
                  return (meta['workoutType'] ?? 'Strength') == _selectedType;
                }).toList();

          final weekAgo = DateTime.now().toUtc().subtract(const Duration(days: 7));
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
              // Weekly Body Pillar Summary
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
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
                        value: '${weekCalories} kcal',
                        color: const Color(0xFFEAB308),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Mitty AI Fitness Tools
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    ActionChip(
                      avatar: Icon(Icons.auto_awesome_rounded,
                          size: 16, color: cs.primary),
                      label: const Text('Mitty: Generate Workout'),
                      onPressed: () => _openMittyPrompt(
                        context,
                        allEvents,
                        'Mitty — Workout Generator',
                        'Design a 35-minute progressive workout for today (warm-up, main sets, cool-down) based on my recent sessions.',
                      ),
                    ),
                    const SizedBox(width: 8),
                    ActionChip(
                      avatar: Icon(Icons.healing_rounded,
                          size: 16, color: cs.primary),
                      label: const Text('Mitty: Recovery & Mobility'),
                      onPressed: () => _openMittyPrompt(
                        context,
                        allEvents,
                        'Mitty — Recovery Coach',
                        'Review my recent workouts and suggest a 15-minute recovery, stretching, and hydration plan.',
                      ),
                    ),
                    const SizedBox(width: 8),
                    ActionChip(
                      avatar: Icon(Icons.insights_rounded,
                          size: 16, color: cs.primary),
                      label: const Text('Mitty: Weekly Review'),
                      onPressed: () => _openMittyPrompt(
                        context,
                        allEvents,
                        'Mitty — Fitness Review',
                        'Analyze my 7-day workout volume, consistency, and what to focus on next week.',
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // Filter Chips
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: _workoutTypes.map((t) {
                    return Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text(t),
                        selected: _selectedType == t,
                        visualDensity: VisualDensity.compact,
                        onSelected: (_) => setState(() => _selectedType = t),
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 12),

              if (filtered.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 32),
                  child: EmptyState(
                    icon: Icons.fitness_center_rounded,
                    title: 'No workouts logged yet',
                    subtitle:
                        'Tap Log Workout or ask Mitty to generate a session for your Body pillar.',
                  ),
                )
              else
                for (final e in filtered) ...[
                  Builder(builder: (_) {
                    final meta = _decodeMeta(e.metadataJson);
                    final title = (meta['title'] as String?) ?? 'Workout';
                    final type = (meta['workoutType'] as String?) ?? 'Strength';
                    final mins = (meta['durationMinutes'] as num?)?.toInt() ?? 0;
                    final setsInfo = (meta['details'] as String?) ?? '';
                    final intensity = (meta['intensity'] as String?) ?? 'Moderate';
                    final dateLabel = DateFormat('dd-MM-yyyy, h:mm a')
                        .format(tz.toLocal(e.occurredAt));

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Card(
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: cs.primaryContainer,
                            child: Icon(Icons.fitness_center_rounded,
                                color: cs.primary, size: 20),
                          ),
                          title: Text(title,
                              style: const TextStyle(fontWeight: FontWeight.w600)),
                          subtitle: Text(
                            '$type • ${mins}m • $intensity${setsInfo.isNotEmpty ? '\n$setsInfo' : ''}\n$dateLabel',
                          ),
                          isThreeLine: true,
                          trailing: IconButton(
                            icon: const Icon(Icons.delete_outline_rounded, size: 18),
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
            ],
          );
        },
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

  void _openMittyCoach(BuildContext context, List<ActivityEvent> events) {
    _openMittyPrompt(
      context,
      events,
      'Mitty — Fitness Coach',
      'Give me a smart workout recommendation for today.',
    );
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
                        value: workoutType,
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
                  value: intensity,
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
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
