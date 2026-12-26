import 'dart:convert';

import 'package:drift/drift.dart' show OrderingTerm, Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/services/timezone_service.dart';
import '../../../core/widgets/empty_state.dart';

class GoalsReviewsScreen extends ConsumerStatefulWidget {
  const GoalsReviewsScreen({super.key});

  @override
  ConsumerState<GoalsReviewsScreen> createState() => _GoalsReviewsScreenState();
}

class _GoalsReviewsScreenState extends ConsumerState<GoalsReviewsScreen>
    with SingleTickerProviderStateMixin {
  static const _uuid = Uuid();
  late final TabController _tabs;
  String _questFilter = 'goal'; // goal, commitment, passion, dream
  Map<String, dynamic>? _prefill;

  final _wentWellCtrl = TextEditingController();
  final _learnedCtrl = TextEditingController();
  final _objectivesCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 3, vsync: this);
    Future.microtask(_loadReviewPrefill);
  }

  @override
  void dispose() {
    _tabs.dispose();
    _wentWellCtrl.dispose();
    _learnedCtrl.dispose();
    _objectivesCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadReviewPrefill() async {
    final syncSvc = ref.read(mithDbSyncServiceProvider);
    final jwt = await syncSvc.readJwt();
    if (jwt == null || jwt.isEmpty) return;
    try {
      final now = DateTime.now();
      final endStr = now.toIso8601String().substring(0, 10);
      final startStr =
          now.subtract(const Duration(days: 6)).toIso8601String().substring(0, 10);
      final rResp = await http
          .get(
            Uri.parse(
                '${syncSvc.baseUrl}/api/v1/reviews/prefill?period_type=weekly&start_date=$startStr&end_date=$endStr'),
            headers: {'Authorization': 'Bearer $jwt'},
          )
          .timeout(const Duration(seconds: 20));
      if (rResp.statusCode == 200 && mounted) {
        setState(() {
          _prefill = jsonDecode(rResp.body) as Map<String, dynamic>;
        });
      }
    } catch (_) {}
  }

  Map<String, dynamic> _decodeJson(String raw) {
    try {
      return jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return <String, dynamic>{};
    }
  }

  Future<void> _showRewardUnlockedDialog(String goalTitle, String rewardName) async {
    if (!mounted || rewardName.trim().isEmpty) return;
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.card_giftcard_rounded, color: Color(0xFFD97706)),
            SizedBox(width: 8),
            Text('Congratulations!'),
          ],
        ),
        content: Text(
          'You completed "$goalTitle".\n\nYour earned reward from MithNicle:\nYou can enjoy: $rewardName',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Claim & Enjoy!'),
          ),
        ],
      ),
    );
  }

  Future<void> _toggleGoalComplete(Goal g) async {
    final db = ref.read(appDatabaseProvider);
    final nextStatus = g.status == 'completed' ? 'active' : 'completed';
    await (db.update(db.goals)..where((r) => r.id.equals(g.id))).write(
      GoalsCompanion(
        status: Value(nextStatus),
        revision: Value(g.revision + 1),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
    ref.read(mithDbSyncServiceProvider).triggerImmediateSync();
    if (nextStatus == 'completed') {
      final cfg = _decodeJson(g.sourceConfigJson);
      final reward = '${cfg['jar_reward'] ?? ''}';
      if (reward.trim().isNotEmpty) {
        await _showRewardUnlockedDialog(g.name, reward.trim());
      }
    }
  }

  Future<void> _deleteGoalCascade(String id, List<Goal> allGoals) async {
    final db = ref.read(appDatabaseProvider);
    final kids = allGoals.where((g) => g.parentGoalId == id).toList();
    for (final k in kids) {
      await _deleteGoalCascade(k.id, allGoals);
    }
    await (db.delete(db.goals)..where((r) => r.id.equals(id))).go();
    ref.read(mithDbSyncServiceProvider).triggerImmediateSync();
  }

  Future<void> _openCreateGoalDialog(List<LifeMemory> happinessItems) async {
    final db = ref.read(appDatabaseProvider);
    final nameCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final rewardCtrl = TextEditingController();
    final capCtrl = TextEditingController(text: '5');
    var questPillar = _questFilter;
    var lifePillar = 'Life';
    var commitType = 'finite';
    var jarStyle = 'liquid';
    String? pickedHappyId;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('New MithQuest Item'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Title'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: descCtrl,
                  decoration:
                      const InputDecoration(labelText: 'Description / Outcome'),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: questPillar,
                        decoration:
                            const InputDecoration(labelText: 'Quest Type'),
                        items: const [
                          DropdownMenuItem(value: 'goal', child: Text('Goal')),
                          DropdownMenuItem(
                              value: 'commitment', child: Text('Commitment')),
                          DropdownMenuItem(
                              value: 'passion', child: Text('Passion')),
                          DropdownMenuItem(value: 'dream', child: Text('Dream')),
                        ],
                        onChanged: (v) =>
                            setD(() => questPillar = v ?? 'goal'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: lifePillar,
                        decoration:
                            const InputDecoration(labelText: 'Life Pillar'),
                        items: const ['Body', 'Mind', 'Heart', 'Career', 'Life']
                            .map((p) =>
                                DropdownMenuItem(value: p, child: Text(p)))
                            .toList(),
                        onChanged: (v) => setD(() => lifePillar = v ?? 'Life'),
                      ),
                    ),
                  ],
                ),
                if (questPillar == 'commitment') ...[
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: commitType,
                    decoration:
                        const InputDecoration(labelText: 'Commitment Type'),
                    items: const [
                      DropdownMenuItem(
                          value: 'finite', child: Text('Finite / Completable')),
                      DropdownMenuItem(
                          value: 'ongoing_jar',
                          child: Text('Lifelong Virtual Jar')),
                    ],
                    onChanged: (v) => setD(() => commitType = v ?? 'finite'),
                  ),
                  if (commitType == 'ongoing_jar') ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: jarStyle,
                            decoration:
                                const InputDecoration(labelText: 'Jar Style'),
                            items: const [
                              DropdownMenuItem(
                                  value: 'liquid', child: Text('Liquid Drops')),
                              DropdownMenuItem(
                                  value: 'coins', child: Text('Gold Coins')),
                            ],
                            onChanged: (v) =>
                                setD(() => jarStyle = v ?? 'liquid'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: capCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                                labelText: 'Jar Capacity'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
                if (happinessItems.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: pickedHappyId,
                    decoration: const InputDecoration(
                        labelText: 'Reward from MithNicle Happiness'),
                    items: happinessItems
                        .map((h) => DropdownMenuItem(
                            value: h.id, child: Text(h.title)))
                        .toList(),
                    onChanged: (v) {
                      setD(() {
                        pickedHappyId = v;
                        final found = happinessItems
                            .where((h) => h.id == v)
                            .firstOrNull;
                        if (found != null) rewardCtrl.text = found.title;
                      });
                    },
                  ),
                ],
                const SizedBox(height: 8),
                TextField(
                  controller: rewardCtrl,
                  decoration: const InputDecoration(
                      labelText: 'Reward (optional)',
                      hintText: 'e.g. Watch a sitcom episode'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                if (nameCtrl.text.trim().isEmpty) return;
                final now = DateTime.now().toUtc();
                final cap = (int.tryParse(capCtrl.text.trim()) ?? 5).clamp(1, 999);
                final cfg = <String, dynamic>{
                  'commitment_type':
                      questPillar == 'commitment' ? commitType : 'finite',
                  'jar_style': jarStyle,
                  'jar_capacity': cap,
                  'jar_current': 0,
                  'jar_lifetime_total': 0,
                  'jars_completed': 0,
                  'completed_jars': <dynamic>[],
                  'jar_logs': <dynamic>[],
                  'jar_reward': rewardCtrl.text.trim(),
                  if (pickedHappyId != null)
                    'reward_happiness_id': pickedHappyId,
                };
                await db.into(db.goals).insert(
                      GoalsCompanion.insert(
                        id: _uuid.v4(),
                        name: nameCtrl.text.trim(),
                        description: Value(descCtrl.text.trim()),
                        pillar: Value(lifePillar),
                        category: Value(lifePillar),
                        questPillar: Value(questPillar),
                        startDate: Value(TimezoneService.instance.todayKey()),
                        targetValue: Value(
                            questPillar == 'commitment' &&
                                    commitType == 'ongoing_jar'
                                ? cap
                                : 100),
                        sourceConfigJson: Value(jsonEncode(cfg)),
                        createdAt: now,
                      ),
                    );
                ref.read(mithDbSyncServiceProvider).triggerImmediateSync();
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Create'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openGoalDetailSheet(
    Goal g,
    List<Goal> allGoals,
  ) async {
    final db = ref.read(appDatabaseProvider);
    final cfg = _decodeJson(g.sourceConfigJson);
    final isJar = g.questPillar == 'commitment' &&
        cfg['commitment_type'] == 'ongoing_jar';

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 14,
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
        ),
        child: StreamBuilder<Goal?>(
          stream: (db.select(db.goals)..where((r) => r.id.equals(g.id)))
              .watchSingleOrNull(),
          builder: (ctx, gSnap) {
            final curGoal = gSnap.data ?? g;
            final curCfg = _decodeJson(curGoal.sourceConfigJson);
            final kids = allGoals
                .where((x) => x.parentGoalId == curGoal.id)
                .toList();
            final jarCap = ((curCfg['jar_capacity'] as num?)?.toInt() ?? 5)
                .clamp(1, 999);
            final jarCur = (curCfg['jar_current'] as num?)?.toInt() ?? 0;
            final jarLifetime =
                (curCfg['jar_lifetime_total'] as num?)?.toInt() ?? jarCur;
            final jarsCompleted =
                (curCfg['jars_completed'] as num?)?.toInt() ?? 0;
            final completedJars =
                (curCfg['completed_jars'] as List<dynamic>?) ?? const [];
            final jarLogs = (curCfg['jar_logs'] as List<dynamic>?) ?? const [];
            final reward = '${curCfg['jar_reward'] ?? ''}';
            final style =
                curCfg['jar_style'] == 'coins' ? 'coins' : 'liquid';

            return SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(curGoal.name,
                            style: const TextStyle(
                                fontSize: 18, fontWeight: FontWeight.w800)),
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline_rounded,
                            color: Colors.red),
                        onPressed: () async {
                          await _deleteGoalCascade(curGoal.id, allGoals);
                          if (ctx.mounted) Navigator.pop(ctx);
                        },
                      ),
                    ],
                  ),
                  Text(
                    '${curGoal.questPillar.toUpperCase()} • ${curGoal.pillar} • ${curGoal.status}',
                    style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(ctx).colorScheme.onSurfaceVariant),
                  ),
                  if (reward.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Chip(
                      avatar: const Icon(Icons.card_giftcard_rounded,
                          size: 16, color: Color(0xFFD97706)),
                      label: Text('Reward: $reward'),
                    ),
                  ],
                  if (isJar) ...[
                    const SizedBox(height: 12),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Jar Progress: $jarCur / $jarCap ($style) · Lifetime: $jarLifetime',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 6),
                            LinearProgressIndicator(
                              value: (jarCur / jarCap).clamp(0.0, 1.0),
                            ),
                            if (jarsCompleted > 0) ...[
                              const SizedBox(height: 6),
                              Text(
                                'Completed Jars: $jarsCompleted '
                                '(Liquid: ${completedJars.where((c) => (c as Map)['style'] == 'liquid').length}, '
                                'Coins: ${completedJars.where((c) => (c as Map)['style'] == 'coins').length})',
                                style: const TextStyle(
                                    fontSize: 12, fontWeight: FontWeight.w600),
                              ),
                            ],
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              children: [
                                FilledButton.icon(
                                  onPressed: () =>
                                      _openAddJarDropDialog(curGoal, curCfg),
                                  icon: const Icon(Icons.add_rounded, size: 17),
                                  label: Text(
                                      'Add ${style == 'coins' ? 'Coin' : 'Drop'}'),
                                ),
                                if (jarCur >= jarCap)
                                  FilledButton.tonal(
                                    onPressed: () async {
                                      final nextJars = jarsCompleted + 1;
                                      final overflow =
                                          (jarCur - jarCap).clamp(0, 99999);
                                      final updatedCfg =
                                          Map<String, dynamic>.from(curCfg);
                                      updatedCfg['jar_current'] = overflow;
                                      updatedCfg['jars_completed'] = nextJars;
                                      updatedCfg['completed_jars'] = [
                                        {
                                          'id': _uuid.v4(),
                                          'jar_number': nextJars,
                                          'style': style,
                                          'capacity': jarCap,
                                          'reward': reward,
                                          'completed_date':
                                              TimezoneService.instance.todayKey(),
                                        },
                                        ...completedJars,
                                      ];
                                      await (db.update(db.goals)
                                            ..where((r) =>
                                                r.id.equals(curGoal.id)))
                                          .write(GoalsCompanion(
                                        currentValue: Value(overflow),
                                        sourceConfigJson:
                                            Value(jsonEncode(updatedCfg)),
                                        updatedAt:
                                            Value(DateTime.now().toUtc()),
                                      ));
                                      ref
                                          .read(mithDbSyncServiceProvider)
                                          .triggerImmediateSync();
                                      if (reward.isNotEmpty) {
                                        await _showRewardUnlockedDialog(
                                            curGoal.name, reward);
                                      }
                                    },
                                    child: const Text('Claim Jar Reward'),
                                  ),
                              ],
                            ),
                            if (jarLogs.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              const Text('Contributions:',
                                  style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700)),
                              for (final rawLog in jarLogs.take(8))
                                Builder(builder: (_) {
                                  final log = rawLog as Map<String, dynamic>;
                                  final lid = '${log['id'] ?? ''}';
                                  final calId = log['calendar_event_id'];
                                  return ListTile(
                                    dense: true,
                                    contentPadding: EdgeInsets.zero,
                                    title: Text(
                                      '${log['date_key'] ?? ''} ${log['location'] ?? ''}'
                                          .trim(),
                                    ),
                                    subtitle: Text(
                                      '${log['metric'] ?? ''} ${log['note'] ?? ''}'
                                          .trim(),
                                    ),
                                    trailing: IconButton(
                                      icon: const Icon(
                                          Icons.delete_outline_rounded,
                                          size: 17),
                                      onPressed: () async {
                                        final updatedCfg =
                                            Map<String, dynamic>.from(curCfg);
                                        updatedCfg['jar_logs'] = jarLogs
                                            .where((x) =>
                                                (x as Map)['id'] != lid)
                                            .toList();
                                        updatedCfg['jar_current'] =
                                            (jarCur - 1).clamp(0, 99999);
                                        updatedCfg['jar_lifetime_total'] =
                                            (jarLifetime - 1).clamp(0, 999999);
                                        if (calId is String &&
                                            calId.isNotEmpty) {
                                          await (db.delete(db.calendarEvents)
                                                ..where((c) => c.id.equals(calId)))
                                              .go();
                                        }
                                        await (db.update(db.goals)
                                              ..where((r) =>
                                                  r.id.equals(curGoal.id)))
                                            .write(GoalsCompanion(
                                          currentValue: Value(
                                              (jarCur - 1).clamp(0, 99999)),
                                          sourceConfigJson:
                                              Value(jsonEncode(updatedCfg)),
                                          updatedAt:
                                              Value(DateTime.now().toUtc()),
                                        ));
                                        ref
                                            .read(mithDbSyncServiceProvider)
                                            .triggerImmediateSync();
                                      },
                                    ),
                                  );
                                }),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Sub-goals & Actions (${kids.length})',
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                      TextButton.icon(
                        onPressed: () => _openAddSubgoalDialog(curGoal),
                        icon: const Icon(Icons.add_rounded, size: 17),
                        label: const Text('Add'),
                      ),
                    ],
                  ),
                  for (final child in kids)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Checkbox(
                        value: child.status == 'completed',
                        onChanged: (_) => _toggleGoalComplete(child),
                      ),
                      title: Text(child.name,
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                      onTap: () => _openGoalDetailSheet(child, allGoals),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete_outline_rounded, size: 17),
                        onPressed: () => _deleteGoalCascade(child.id, allGoals),
                      ),
                    ),
                  if (!isJar) ...[
                    const SizedBox(height: 10),
                    FilledButton.icon(
                      onPressed: () => _toggleGoalComplete(curGoal),
                      icon: const Icon(Icons.check_rounded),
                      label: Text(curGoal.status == 'completed'
                          ? 'Completed (Tap to Reopen)'
                          : 'Mark Completed'),
                    ),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Future<void> _openAddJarDropDialog(
      Goal g, Map<String, dynamic> curCfg) async {
    final db = ref.read(appDatabaseProvider);
    final locCtrl = TextEditingController();
    final metricCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    var dateKey = TimezoneService.instance.todayKey();

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text('Log to ${g.name}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                OutlinedButton.icon(
                  onPressed: () async {
                    final picked = await showDatePicker(
                      context: ctx,
                      initialDate:
                          TimezoneService.instance.parseDateKey(dateKey),
                      firstDate: DateTime(2015),
                      lastDate: DateTime(2035),
                    );
                    if (picked != null) {
                      setD(() => dateKey =
                          TimezoneService.instance.dateKeyFor(picked));
                    }
                  },
                  icon: const Icon(Icons.calendar_today_rounded, size: 16),
                  label: Text('Date (Calendar): $dateKey'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: locCtrl,
                  decoration: const InputDecoration(
                      labelText: 'Location', hintText: 'e.g. Apollo Hospital'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: metricCtrl,
                  decoration: const InputDecoration(
                      labelText: 'Metric / Amount', hintText: 'e.g. 350 ml'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: noteCtrl,
                  decoration: const InputDecoration(labelText: 'Optional Note'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                final now = DateTime.now().toUtc();
                final calId = _uuid.v4();
                final metric = metricCtrl.text.trim();
                final loc = locCtrl.text.trim();
                final note = noteCtrl.text.trim();
                await db.into(db.calendarEvents).insert(
                      CalendarEventsCompanion.insert(
                        id: calId,
                        calendarId: const Value('mithos_commitments'),
                        title: metric.isNotEmpty
                            ? '${g.name} ($metric)'
                            : g.name,
                        description: Value(note),
                        location: Value(loc),
                        startTime: DateTime.parse('${dateKey}T09:00:00Z'),
                        endTime: DateTime.parse('${dateKey}T10:00:00Z'),
                        isAllDay: const Value(true),
                        dateKey: dateKey,
                        syncedAt: now,
                      ),
                    );

                final jarCur =
                    ((curCfg['jar_current'] as num?)?.toInt() ?? 0) + 1;
                final jarLife =
                    ((curCfg['jar_lifetime_total'] as num?)?.toInt() ?? 0) + 1;
                final logs = (curCfg['jar_logs'] as List<dynamic>?) ?? const [];
                final updated = Map<String, dynamic>.from(curCfg);
                updated['jar_current'] = jarCur;
                updated['jar_lifetime_total'] = jarLife;
                updated['jar_logs'] = [
                  {
                    'id': _uuid.v4(),
                    'date_key': dateKey,
                    'location': loc,
                    'metric': metric,
                    'note': note,
                    'calendar_event_id': calId,
                  },
                  ...logs,
                ];
                await (db.update(db.goals)..where((r) => r.id.equals(g.id)))
                    .write(GoalsCompanion(
                  currentValue: Value(jarCur),
                  sourceConfigJson: Value(jsonEncode(updated)),
                  updatedAt: Value(now),
                ));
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

  Future<void> _openAddSubgoalDialog(Goal parent) async {
    final db = ref.read(appDatabaseProvider);
    final nameCtrl = TextEditingController();
    var isAction = false;
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text('Add inside ${parent.name}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration:
                    const InputDecoration(labelText: 'Sub-goal or Action'),
              ),
              CheckboxListTile(
                value: isAction,
                onChanged: (v) => setD(() => isAction = v == true),
                title: const Text('Mark as Action'),
                contentPadding: EdgeInsets.zero,
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                if (nameCtrl.text.trim().isEmpty) return;
                await db.into(db.goals).insert(
                      GoalsCompanion.insert(
                        id: _uuid.v4(),
                        name: nameCtrl.text.trim(),
                        parentGoalId: Value(parent.id),
                        pillar: Value(parent.pillar),
                        category: Value(parent.category),
                        questPillar: Value(parent.questPillar),
                        sourceConfigJson:
                            Value(jsonEncode({'is_action': isAction})),
                        createdAt: DateTime.now().toUtc(),
                      ),
                    );
                ref.read(mithDbSyncServiceProvider).triggerImmediateSync();
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Add'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openAddVersionDialog(List<LifeVersion> existing) async {
    final db = ref.read(appDatabaseProvider);
    final nameCtrl = TextEditingController();
    final stageCtrl = TextEditingController();
    final quoteCtrl = TextEditingController();
    var makeCurrent = true;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('New Life Version'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'Version Name'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: stageCtrl,
                decoration:
                    const InputDecoration(labelText: 'Life Stage / Era'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: quoteCtrl,
                decoration: const InputDecoration(labelText: 'Defining Quote'),
              ),
              CheckboxListTile(
                value: makeCurrent,
                onChanged: (v) => setD(() => makeCurrent = v == true),
                title: const Text('Declare as Current Version'),
                contentPadding: EdgeInsets.zero,
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                if (nameCtrl.text.trim().isEmpty) return;
                final now = DateTime.now().toUtc();
                if (makeCurrent) {
                  for (final v in existing.where((x) => x.status == 'current')) {
                    await (db.update(db.lifeVersions)
                          ..where((r) => r.id.equals(v.id)))
                        .write(LifeVersionsCompanion(
                      status: const Value('completed'),
                      updatedAt: Value(now),
                    ));
                  }
                }
                final nextNum = existing.fold<int>(
                        0, (m, x) => x.versionNumber > m ? x.versionNumber : m) +
                    1;
                await db.into(db.lifeVersions).insert(
                      LifeVersionsCompanion.insert(
                        id: _uuid.v4(),
                        versionNumber: Value(nextNum),
                        name: nameCtrl.text.trim(),
                        lifeStage: Value(stageCtrl.text.trim()),
                        definingQuote: Value(quoteCtrl.text.trim()),
                        status: Value(makeCurrent ? 'current' : 'completed'),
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
      ),
    );
  }

  Future<void> _openAddHappinessDialog(String? currentVersionId) async {
    final db = ref.read(appDatabaseProvider);
    final titleCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    var kind = 'thing';

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('What Makes Me Happy'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'thing', label: Text('Thing')),
                  ButtonSegment(value: 'place', label: Text('Place')),
                ],
                selected: {kind},
                onSelectionChanged: (s) => setD(() => kind = s.first),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: titleCtrl,
                decoration: const InputDecoration(
                    labelText: 'Thing or Place',
                    hintText: 'e.g. Watch a sitcom episode, Evening walk'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: noteCtrl,
                decoration: const InputDecoration(labelText: 'Optional Note'),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                if (titleCtrl.text.trim().isEmpty) return;
                await db.into(db.lifeMemories).insert(
                      LifeMemoriesCompanion.insert(
                        id: _uuid.v4(),
                        memoryType: const Value('happiness'),
                        title: titleCtrl.text.trim(),
                        content: Value(noteCtrl.text.trim()),
                        eventDate: Value(TimezoneService.instance.todayKey()),
                        datePrecision: Value(kind),
                        lifeVersionId: Value(currentVersionId),
                        createdAt: DateTime.now().toUtc(),
                      ),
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

  Future<void> _saveWeeklyReview() async {
    final syncSvc = ref.read(mithDbSyncServiceProvider);
    final jwt = await syncSvc.readJwt();
    if (jwt == null) return;
    final now = DateTime.now();
    final endStr = now.toIso8601String().substring(0, 10);
    final startStr =
        now.subtract(const Duration(days: 6)).toIso8601String().substring(0, 10);

    final resp = await http.post(
      Uri.parse('${syncSvc.baseUrl}/api/v1/reviews'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $jwt',
      },
      body: jsonEncode({
        'period_type': 'weekly',
        'period_key': 'weekly_$endStr',
        'start_date': startStr,
        'end_date': endStr,
        'stats_snapshot_json': _prefill?['look_back'] ?? {},
        'reflections_json': {
          'wentWell': _wentWellCtrl.text.trim(),
          'learned': _learnedCtrl.text.trim(),
        },
        'objectives_json': _objectivesCtrl.text
            .split('\n')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList(),
        'summary_markdown':
            'Weekly Review ($startStr to $endStr)\n\nWent Well:\n${_wentWellCtrl.text}\n\nLearned:\n${_learnedCtrl.text}',
        'status': 'completed',
      }),
    );

    if (mounted && resp.statusCode == 200) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Weekly review saved to MithDB')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final db = ref.watch(appDatabaseProvider);
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('MithNicle & MithQuest'),
        bottom: TabBar(
          controller: _tabs,
          tabs: const [
            Tab(text: 'MithNicle'),
            Tab(text: 'MithQuest'),
            Tab(text: 'Reviews'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          // TAB 1: MITHNICLE (Versions [Past & Current] + What Makes Me Happy)
          StreamBuilder<List<LifeVersion>>(
            stream: (db.select(db.lifeVersions)
                  ..orderBy([(v) => OrderingTerm.asc(v.versionNumber)]))
                .watch(),
            builder: (context, vSnap) {
              final versions = (vSnap.data ?? const [])
                  .where((v) => v.status != 'future')
                  .toList();
              final currentVer = versions
                      .where((v) => v.status == 'current')
                      .firstOrNull ??
                  (versions.isNotEmpty ? versions.last : null);

              return StreamBuilder<List<LifeMemory>>(
                stream: (db.select(db.lifeMemories)
                      ..orderBy([(m) => OrderingTerm.desc(m.updatedAt)]))
                    .watch(),
                builder: (context, mSnap) {
                  final happiness = (mSnap.data ?? const [])
                      .where((m) =>
                          m.memoryType == 'happiness' ||
                          m.memoryType == 'happiness_thing' ||
                          m.memoryType == 'happiness_place')
                      .toList();

                  return ListView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                    children: [
                      Row(
                        children: [
                          const Text('Life Versions (Past & Current)',
                              style: TextStyle(fontWeight: FontWeight.w800)),
                          const Spacer(),
                          FilledButton.tonalIcon(
                            onPressed: () => _openAddVersionDialog(versions),
                            icon: const Icon(Icons.add_rounded, size: 17),
                            label: const Text('New Version'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      for (final v in versions)
                        Card(
                          child: ListTile(
                            leading: CircleAvatar(
                              backgroundColor: cs.primaryContainer,
                              child: Text('V${v.versionNumber}',
                                  style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      color: cs.primary,
                                      fontSize: 12)),
                            ),
                            title: Row(
                              children: [
                                Expanded(
                                  child: Text(v.name,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700)),
                                ),
                                if (v.status == 'current')
                                  Chip(
                                    label: const Text('CURRENT',
                                        style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w800)),
                                    visualDensity: VisualDensity.compact,
                                  ),
                              ],
                            ),
                            subtitle: Text(
                              '${v.lifeStage}${v.definingQuote.isNotEmpty ? '\n"${v.definingQuote}"' : ''}',
                            ),
                            trailing: PopupMenuButton<String>(
                              onSelected: (act) async {
                                final now = DateTime.now().toUtc();
                                if (act == 'current') {
                                  for (final other in versions
                                      .where((x) => x.status == 'current')) {
                                    await (db.update(db.lifeVersions)
                                          ..where((r) => r.id.equals(other.id)))
                                        .write(LifeVersionsCompanion(
                                      status: const Value('completed'),
                                      updatedAt: Value(now),
                                    ));
                                  }
                                  await (db.update(db.lifeVersions)
                                        ..where((r) => r.id.equals(v.id)))
                                      .write(LifeVersionsCompanion(
                                    status: const Value('current'),
                                    updatedAt: Value(now),
                                  ));
                                } else if (act == 'finish') {
                                  await (db.update(db.lifeVersions)
                                        ..where((r) => r.id.equals(v.id)))
                                      .write(LifeVersionsCompanion(
                                    status: const Value('completed'),
                                    updatedAt: Value(now),
                                  ));
                                } else if (act == 'delete') {
                                  await (db.delete(db.lifeVersions)
                                        ..where((r) => r.id.equals(v.id)))
                                      .go();
                                }
                                ref
                                    .read(mithDbSyncServiceProvider)
                                    .triggerImmediateSync();
                              },
                              itemBuilder: (_) => [
                                if (v.status != 'current')
                                  const PopupMenuItem(
                                      value: 'current',
                                      child: Text('Declare as Current')),
                                if (v.status == 'current')
                                  const PopupMenuItem(
                                      value: 'finish',
                                      child: Text('Finish Version')),
                                const PopupMenuItem(
                                    value: 'delete',
                                    child: Text('Delete Version')),
                              ],
                            ),
                          ),
                        ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          const Text('What Makes Me Happy',
                              style: TextStyle(fontWeight: FontWeight.w800)),
                          const Spacer(),
                          FilledButton.tonalIcon(
                            onPressed: () =>
                                _openAddHappinessDialog(currentVer?.id),
                            icon: const Icon(Icons.add_rounded, size: 17),
                            label: const Text('Add'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (happiness.isEmpty)
                        const EmptyState(
                          icon: Icons.card_giftcard_outlined,
                          title: 'No happiness items yet',
                          subtitle:
                              'Add Things (sitcom, movie, gadget) or Places (walk) to assign as MithQuest rewards.',
                        )
                      else
                        for (final h in happiness)
                          Card(
                            child: ListTile(
                              leading: Icon(
                                h.datePrecision == 'place'
                                    ? Icons.place_outlined
                                    : Icons.card_giftcard_rounded,
                                color: cs.primary,
                              ),
                              title: Text(h.title,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700)),
                              subtitle: Text(
                                '${h.datePrecision == 'place' ? 'Place' : 'Thing'}${h.content.isNotEmpty ? ' • ${h.content}' : ''}',
                              ),
                              trailing: IconButton(
                                icon: const Icon(Icons.delete_outline_rounded,
                                    size: 18),
                                onPressed: () async {
                                  await (db.delete(db.lifeMemories)
                                        ..where((r) => r.id.equals(h.id)))
                                      .go();
                                  ref
                                      .read(mithDbSyncServiceProvider)
                                      .triggerImmediateSync();
                                },
                              ),
                            ),
                          ),
                    ],
                  );
                },
              );
            },
          ),

          // TAB 2: MITHQUEST (Goals, Commitments, Passions, Dreams + Sub-goals + Jars + Rewards)
          StreamBuilder<List<Goal>>(
            stream: (db.select(db.goals)
                  ..orderBy([(g) => OrderingTerm.desc(g.updatedAt)]))
                .watch(),
            builder: (context, gSnap) {
              final allGoals = gSnap.data ?? const [];
              final roots = allGoals
                  .where((g) =>
                      g.parentGoalId == null && g.questPillar == _questFilter)
                  .toList();

              return StreamBuilder<List<LifeMemory>>(
                stream: db.select(db.lifeMemories).watch(),
                builder: (context, mSnap) {
                  final happy = (mSnap.data ?? const [])
                      .where((m) =>
                          m.memoryType == 'happiness' ||
                          m.memoryType == 'happiness_thing' ||
                          m.memoryType == 'happiness_place')
                      .toList();

                  return Scaffold(
                    floatingActionButton: FloatingActionButton.extended(
                      onPressed: () => _openCreateGoalDialog(happy),
                      icon: const Icon(Icons.add_rounded),
                      label: Text('New $_questFilter'),
                    ),
                    body: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                      children: [
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              for (final p in const [
                                ('goal', 'Goals'),
                                ('commitment', 'Commitments'),
                                ('passion', 'Passions'),
                                ('dream', 'Dreams'),
                              ])
                                Padding(
                                  padding: const EdgeInsets.only(right: 8),
                                  child: ChoiceChip(
                                    label: Text(p.$2),
                                    selected: _questFilter == p.$1,
                                    onSelected: (_) =>
                                        setState(() => _questFilter = p.$1),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        if (roots.isEmpty)
                          EmptyState(
                            icon: Icons.explore_outlined,
                            title: 'No ${_questFilter}s yet',
                            subtitle:
                                'Synced seamlessly with MithHQ via MithDB.',
                          )
                        else
                          for (final g in roots)
                            Builder(builder: (_) {
                              final cfg = _decodeJson(g.sourceConfigJson);
                              final reward = '${cfg['jar_reward'] ?? ''}';
                              final isJar = g.questPillar == 'commitment' &&
                                  cfg['commitment_type'] == 'ongoing_jar';
                              return Card(
                                child: ListTile(
                                  leading: IconButton(
                                    icon: Icon(
                                      g.status == 'completed'
                                          ? Icons.check_circle_rounded
                                          : Icons.radio_button_unchecked_rounded,
                                      color: g.status == 'completed'
                                          ? const Color(0xFF16A36A)
                                          : cs.primary,
                                    ),
                                    onPressed: () => _toggleGoalComplete(g),
                                  ),
                                  title: Text(g.name,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700)),
                                  subtitle: Text(
                                    '${g.pillar}${isJar ? ' • Virtual Jar ${cfg['jar_current'] ?? 0}/${cfg['jar_capacity'] ?? 5}' : ''}${reward.isNotEmpty ? ' • Reward: $reward' : ''}',
                                  ),
                                  onTap: () =>
                                      _openGoalDetailSheet(g, allGoals),
                                  trailing: IconButton(
                                    icon: const Icon(
                                        Icons.delete_outline_rounded,
                                        size: 18),
                                    onPressed: () =>
                                        _deleteGoalCascade(g.id, allGoals),
                                  ),
                                ),
                              );
                            }),
                      ],
                    ),
                  );
                },
              );
            },
          ),

          // TAB 3: WEEKLY REVIEW
          ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('1. Look Back (7 Days)',
                          style: TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 15)),
                      const SizedBox(height: 8),
                      Text(
                        'Journal entries: ${_prefill?['look_back']?['journal_entries'] ?? 0} • '
                        'Habit completions: ${_prefill?['look_back']?['habit_completions'] ?? 0}\n'
                        'Focus minutes: ${_prefill?['look_back']?['focus_minutes'] ?? 0}m • '
                        'Expenses: ₹${(((_prefill?['look_back']?['expense_minor'] as num?) ?? 0) / 100).toStringAsFixed(0)}',
                        style:
                            TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _wentWellCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                    labelText: '2. What went well this week?'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _learnedCtrl,
                maxLines: 3,
                decoration:
                    const InputDecoration(labelText: '3. What did I learn?'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _objectivesCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                    labelText: '4. Objectives for next week'),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _saveWeeklyReview,
                icon: const Icon(Icons.check_circle_outline_rounded),
                label: const Text('5. Save & Close Weekly Review'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
