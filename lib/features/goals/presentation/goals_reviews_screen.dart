import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../../core/providers/core_providers.dart';
import '../../../core/widgets/empty_state.dart';

class GoalsReviewsScreen extends ConsumerStatefulWidget {
  const GoalsReviewsScreen({super.key});

  @override
  ConsumerState<GoalsReviewsScreen> createState() => _GoalsReviewsScreenState();
}

class _GoalsReviewsScreenState extends ConsumerState<GoalsReviewsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  List<Map<String, dynamic>> _goals = const [];
  Map<String, dynamic>? _prefill;
  bool _loading = true;
  String? _error;

  final _wentWellCtrl = TextEditingController();
  final _learnedCtrl = TextEditingController();
  final _objectivesCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    Future.microtask(_loadAll);
  }

  @override
  void dispose() {
    _tabs.dispose();
    _wentWellCtrl.dispose();
    _learnedCtrl.dispose();
    _objectivesCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    final syncSvc = ref.read(mithDbSyncServiceProvider);
    final jwt = await syncSvc.readJwt();
    if (jwt == null || jwt.isEmpty) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = 'Unlock MithDB in Settings to load Goals & Reviews.';
        });
      }
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final base = syncSvc.baseUrl;
      final headers = {'Authorization': 'Bearer $jwt'};
      final gResp = await http
          .get(Uri.parse('$base/api/v1/goals'), headers: headers)
          .timeout(const Duration(seconds: 30));
      if (gResp.statusCode == 200) {
        final data = jsonDecode(gResp.body) as Map<String, dynamic>;
        _goals = ((data['goals'] as List<dynamic>?) ?? const [])
            .cast<Map<String, dynamic>>();
      }

      final now = DateTime.now();
      final endStr = now.toIso8601String().substring(0, 10);
      final startStr =
          now.subtract(const Duration(days: 6)).toIso8601String().substring(0, 10);
      final rResp = await http
          .get(
            Uri.parse(
                '$base/api/v1/reviews/prefill?period_type=weekly&start_date=$startStr&end_date=$endStr'),
            headers: headers,
          )
          .timeout(const Duration(seconds: 30));
      if (rResp.statusCode == 200) {
        _prefill = jsonDecode(rResp.body) as Map<String, dynamic>;
      }
    } catch (e) {
      _error = 'Could not reach MithDB: $e';
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _recalculateGoal(String goalId) async {
    final syncSvc = ref.read(mithDbSyncServiceProvider);
    final jwt = await syncSvc.readJwt();
    if (jwt == null) return;
    await http.post(
      Uri.parse('${syncSvc.baseUrl}/api/v1/goals/$goalId/recalculate'),
      headers: {'Authorization': 'Bearer $jwt'},
    );
    await _loadAll();
  }

  Future<void> _openCreateGoalDialog() async {
    final nameCtrl = TextEditingController();
    final targetCtrl = TextEditingController(text: '100');
    final unitCtrl = TextEditingController(text: 'units');
    var pillar = 'Career';
    var method = 'manual';

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('New Self-Updating Goal'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Goal Name'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: pillar,
                  decoration: const InputDecoration(labelText: 'Pillar'),
                  items: const ['Body', 'Mind', 'Heart', 'Career', 'Life']
                      .map((p) => DropdownMenuItem(value: p, child: Text(p)))
                      .toList(),
                  onChanged: (v) => setD(() => pillar = v ?? 'Career'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: method,
                  decoration:
                      const InputDecoration(labelText: 'Progress Method'),
                  items: const [
                    DropdownMenuItem(value: 'manual', child: Text('Manual')),
                    DropdownMenuItem(
                        value: 'transaction_derived',
                        child: Text('Finance Transactions')),
                    DropdownMenuItem(
                        value: 'habit_derived', child: Text('Habit Streak')),
                    DropdownMenuItem(
                        value: 'activity_derived',
                        child: Text('Fitness Activities')),
                  ],
                  onChanged: (v) => setD(() => method = v ?? 'manual'),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: targetCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Target'),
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
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                if (nameCtrl.text.trim().isEmpty) return;
                final syncSvc = ref.read(mithDbSyncServiceProvider);
                final jwt = await syncSvc.readJwt();
                if (jwt == null) return;
                await http.post(
                  Uri.parse('${syncSvc.baseUrl}/api/v1/goals'),
                  headers: {
                    'Content-Type': 'application/json',
                    'Authorization': 'Bearer $jwt',
                  },
                  body: jsonEncode({
                    'name': nameCtrl.text.trim(),
                    'pillar': pillar,
                    'category': pillar,
                    'target_value': int.tryParse(targetCtrl.text.trim()) ?? 100,
                    'unit': unitCtrl.text.trim(),
                    'progress_method': method,
                  }),
                );
                if (ctx.mounted) Navigator.pop(ctx);
                await _loadAll();
              },
              child: const Text('Create'),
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
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Goals & Reviews'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loadAll,
          ),
        ],
        bottom: TabBar(
          controller: _tabs,
          tabs: const [
            Tab(text: 'Goals'),
            Tab(text: 'Weekly Review'),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openCreateGoalDialog,
        icon: const Icon(Icons.add_rounded),
        label: const Text('New Goal'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? EmptyState(
                  icon: Icons.lock_outline_rounded,
                  title: 'MithDB Required',
                  subtitle: _error!,
                )
              : TabBarView(
                  controller: _tabs,
                  children: [
                    // Goals Tab
                    _goals.isEmpty
                        ? const EmptyState(
                            icon: Icons.flag_outlined,
                            title: 'No goals yet',
                            subtitle:
                                'Create a manual or auto-updating goal connected to Finance, Habits, or Fitness.',
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                            itemCount: _goals.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 10),
                            itemBuilder: (_, i) {
                              final g = _goals[i];
                              final cur =
                                  (g['current_value'] as num?)?.toInt() ?? 0;
                              final tgt =
                                  ((g['target_value'] as num?)?.toInt() ?? 100)
                                      .clamp(1, 1000000000);
                              final ratio = (cur / tgt).clamp(0.0, 1.0);
                              return Card(
                                child: Padding(
                                  padding: const EdgeInsets.all(14),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              '${g['name']}',
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w700,
                                                fontSize: 15,
                                              ),
                                            ),
                                          ),
                                          IconButton(
                                            tooltip: 'Recalculate',
                                            icon: Icon(Icons.refresh_rounded,
                                                size: 18, color: cs.primary),
                                            onPressed: () =>
                                                _recalculateGoal('${g['id']}'),
                                          ),
                                        ],
                                      ),
                                      Text(
                                        '${g['pillar']} • ${g['progress_method']}',
                                        style: TextStyle(
                                            fontSize: 12,
                                            color: cs.onSurfaceVariant),
                                      ),
                                      const SizedBox(height: 8),
                                      LinearProgressIndicator(value: ratio),
                                      const SizedBox(height: 6),
                                      Text(
                                        '$cur / $tgt ${g['unit'] ?? ''}',
                                        style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600),
                                      ),
                                      if ((g['formula_explanation'] ?? '')
                                          .toString()
                                          .isNotEmpty)
                                        Text(
                                          '${g['formula_explanation']}',
                                          style: TextStyle(
                                              fontSize: 11,
                                              color: cs.onSurfaceVariant),
                                        ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),

                    // Weekly 5-Stage Review Tab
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
                                        fontWeight: FontWeight.w700,
                                        fontSize: 15)),
                                const SizedBox(height: 8),
                                Text(
                                  'Journal entries: ${_prefill?['look_back']?['journal_entries'] ?? 0} • '
                                  'Habit completions: ${_prefill?['look_back']?['habit_completions'] ?? 0}\n'
                                  'Focus minutes: ${_prefill?['look_back']?['focus_minutes'] ?? 0}m • '
                                  'Expenses: ₹${(((_prefill?['look_back']?['expense_minor'] as num?) ?? 0) / 100).toStringAsFixed(0)}',
                                  style: TextStyle(
                                      fontSize: 13, color: cs.onSurfaceVariant),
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
                            labelText: '2. What went well this week?',
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _learnedCtrl,
                          maxLines: 3,
                          decoration: const InputDecoration(
                            labelText: '3. What did I learn?',
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _objectivesCtrl,
                          maxLines: 3,
                          decoration: const InputDecoration(
                            labelText: '4. Objectives for next week',
                          ),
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
