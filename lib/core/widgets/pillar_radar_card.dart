import 'dart:convert';
import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../database/app_database.dart';
import '../services/timezone_service.dart';
import 'mith_glossy_ui.dart';

class MithPillarStats {
  const MithPillarStats({
    required this.meta,
    required this.habitsCount,
    required this.tasksCount,
    required this.focusMinutes,
    required this.learningsCount,
    required this.journalCount,
    required this.spentMinor,
    required this.rawScore,
    required this.normalizedScore,
  });

  final MithPillarMeta meta;
  final int habitsCount;
  final int tasksCount;
  final int focusMinutes;
  final int learningsCount;
  final int journalCount;
  final int spentMinor;
  final double rawScore;
  final int normalizedScore;
}

class PillarAnalyticsEngine {
  static String? resolvePillar(
    String? categoryName,
    List<LifeCategory> lifeCategories,
  ) {
    final norm = (categoryName ?? '').trim().toLowerCase();
    if (norm.isEmpty) return null;
    for (final p in MithPillars.all) {
      if (norm == p.name.toLowerCase()) return p.name;
    }
    for (final c in lifeCategories) {
      if (c.name.trim().toLowerCase() == norm && c.pillar.trim().isNotEmpty) {
        return MithPillars.resolveFromName(c.name, explicitPillar: c.pillar);
      }
    }
    return MithPillars.resolveFromName(categoryName);
  }

  static Future<List<MithPillarStats>> compute(
    AppDatabase db, {
    required String period, // week, month, all
  }) async {
    final tz = TimezoneService.instance;
    final today = tz.parseDateKey(tz.todayKey());
    final String? minDate = switch (period) {
      'week' => tz.dateKeyFor(today.subtract(const Duration(days: 6))),
      'month' => tz.dateKeyFor(today.subtract(const Duration(days: 29))),
      _ => null,
    };
    bool inRange(String? dk) =>
        minDate == null || (dk != null && dk.compareTo(minDate) >= 0);

    final lifeCats = await db.select(db.lifeCategories).get();
    final finCats = await db.select(db.financeCategories).get();
    final habitsList = await db.select(db.habits).get();
    final completions = await db.select(db.habitCompletions).get();
    final tasksList = await db.select(db.tasks).get();
    final sessions = await db.select(db.focusSessions).get();
    final learnings = await db.select(db.learningResources).get();
    final notes = await db.select(db.knowledgeNotes).get();
    final entries = await db.select(db.journalEntries).get();
    final txs = await db.select(db.transactions).get();

    final habitMap = {for (final h in habitsList) h.id: h};
    final finCatMap = {for (final c in finCats) c.id: c};

    final habitsCount = {for (final p in MithPillars.all) p.name: 0};
    final tasksCount = {for (final p in MithPillars.all) p.name: 0};
    final focusMins = {for (final p in MithPillars.all) p.name: 0};
    final learningsCount = {for (final p in MithPillars.all) p.name: 0};
    final journalCount = {for (final p in MithPillars.all) p.name: 0};
    final spentMinor = {for (final p in MithPillars.all) p.name: 0};

    for (final hc in completions) {
      if (!inRange(hc.dateKey)) continue;
      final h = habitMap[hc.habitId];
      final p = resolvePillar(h?.categoryName, lifeCats);
      if (p != null) habitsCount[p] = (habitsCount[p] ?? 0) + 1;
    }

    for (final t in tasksList) {
      if (!t.isCompleted) continue;
      final dk = t.completedDateKey ?? t.dueDateKey;
      if (!inRange(dk)) continue;
      final p = resolvePillar(t.categoryName, lifeCats);
      if (p != null) tasksCount[p] = (tasksCount[p] ?? 0) + 1;
    }

    for (final s in sessions) {
      if (!inRange(s.dateKey)) continue;
      final raw = s.categoryName.trim().isNotEmpty ? s.categoryName : s.label;
      final p = resolvePillar(raw, lifeCats);
      if (p != null) {
        focusMins[p] = (focusMins[p] ?? 0) + (s.actualDurationSeconds ~/ 60);
      }
    }

    for (final l in learnings) {
      if (!inRange(l.dateKey)) continue;
      final p = resolvePillar(l.category, lifeCats);
      if (p != null) learningsCount[p] = (learningsCount[p] ?? 0) + 1;
    }

    for (final n in notes) {
      final dk = tz.dateKeyFor(tz.toLocal(n.updatedAt));
      if (!inRange(dk)) continue;
      final p = resolvePillar(n.topicName, lifeCats);
      if (p != null) learningsCount[p] = (learningsCount[p] ?? 0) + 1;
    }

    for (final j in entries) {
      if (!inRange(j.dateKey)) continue;
      try {
        final tags = (jsonDecode(j.tagsJson) as List<dynamic>)
            .map((e) => e.toString())
            .toList();
        final matched = <String>{};
        for (final tag in tags) {
          final p = resolvePillar(tag, lifeCats);
          if (p != null) matched.add(p);
        }
        for (final p in matched) {
          journalCount[p] = (journalCount[p] ?? 0) + 1;
        }
      } catch (_) {}
    }

    for (final tx in txs) {
      if (tx.type != 'expense' || !inRange(tx.dateKey)) continue;
      final fc = tx.categoryId != null ? finCatMap[tx.categoryId!] : null;
      final p = fc != null
          ? MithPillars.resolveFromName(fc.name, explicitPillar: fc.pillar)
          : resolvePillar('${tx.title} ${tx.note}', lifeCats);
      if (p != null) {
        spentMinor[p] = (spentMinor[p] ?? 0) + tx.amountMinor;
      }
    }

    final rawScores = <String, double>{};
    var maxRaw = 0.0;
    for (final p in MithPillars.all) {
      final name = p.name;
      final spent = spentMinor[name] ?? 0;
      final spendBonus =
          spent > 0 ? math.min(20.0, math.log(spent / 100.0 + 1) / math.ln10 * 6.0) : 0.0;
      final raw = (habitsCount[name] ?? 0) * 10.0 +
          (tasksCount[name] ?? 0) * 12.0 +
          (focusMins[name] ?? 0) * 0.5 +
          (learningsCount[name] ?? 0) * 15.0 +
          (journalCount[name] ?? 0) * 10.0 +
          spendBonus;
      rawScores[name] = raw;
      if (raw > maxRaw) maxRaw = raw;
    }

    final minScale = switch (period) {
      'week' => 50.0,
      'month' => 150.0,
      _ => 300.0,
    };
    final scaleMax = math.max(maxRaw, minScale);

    return MithPillars.all.map((meta) {
      final name = meta.name;
      final raw = rawScores[name] ?? 0.0;
      final norm = maxRaw > 0 ? ((raw / scaleMax) * 100).round().clamp(0, 100) : 0;
      return MithPillarStats(
        meta: meta,
        habitsCount: habitsCount[name] ?? 0,
        tasksCount: tasksCount[name] ?? 0,
        focusMinutes: focusMins[name] ?? 0,
        learningsCount: learningsCount[name] ?? 0,
        journalCount: journalCount[name] ?? 0,
        spentMinor: spentMinor[name] ?? 0,
        rawScore: raw,
        normalizedScore: norm,
      );
    }).toList();
  }

  static Stream<List<MithPillarStats>> watch(
    AppDatabase db, {
    required String period,
  }) async* {
    yield await compute(db, period: period);
    await for (final _ in db.tableUpdates()) {
      yield await compute(db, period: period);
    }
  }
}

class PillarRadarCard extends StatefulWidget {
  const PillarRadarCard({
    super.key,
    required this.db,
    this.compact = false,
    this.onOpenPillar,
  });

  final AppDatabase db;
  final bool compact;
  final ValueChanged<String>? onOpenPillar;

  @override
  State<PillarRadarCard> createState() => _PillarRadarCardState();
}

class _PillarRadarCardState extends State<PillarRadarCard> {
  String _period = 'week';
  String? _selectedPillar;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return MithGlossyCard(
      padding: EdgeInsets.all(widget.compact ? 14 : 18),
      child: StreamBuilder<List<MithPillarStats>>(
        stream: PillarAnalyticsEngine.watch(widget.db, period: _period),
        builder: (context, snap) {
          final stats = snap.data ?? const <MithPillarStats>[];
          final focused = stats.isEmpty
              ? null
              : stats.firstWhere(
                  (s) => s.meta.name == _selectedPillar,
                  orElse: () => ([...stats]
                        ..sort((a, b) => b.rawScore.compareTo(a.rawScore)))
                      .first,
                );

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          '5-Pillar Life Growth',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.3,
                          ),
                        ),
                        Text(
                          'Habits, Focus, Learnings, Journal & Finance',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  SegmentedButton<String>(
                    showSelectedIcon: false,
                    style: SegmentedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      textStyle: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    segments: const [
                      ButtonSegment(value: 'week', label: Text('7D')),
                      ButtonSegment(value: 'month', label: Text('30D')),
                      ButtonSegment(value: 'all', label: Text('All')),
                    ],
                    selected: {_period},
                    onSelectionChanged: (s) =>
                        setState(() => _period = s.first),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (stats.isNotEmpty)
                SizedBox(
                  height: widget.compact ? 200 : 230,
                  child: RadarChart(
                    RadarChartData(
                      radarShape: RadarShape.polygon,
                      tickCount: 3,
                      ticksTextStyle: const TextStyle(fontSize: 0),
                      tickBorderData: BorderSide(
                        color: cs.outlineVariant.withValues(alpha: 0.35),
                      ),
                      gridBorderData: BorderSide(
                        color: cs.outlineVariant.withValues(alpha: 0.35),
                      ),
                      radarBorderData: BorderSide(
                        color: cs.primary.withValues(alpha: 0.3),
                      ),
                      titleTextStyle: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: cs.onSurface,
                      ),
                      getTitle: (idx, _) {
                        final s = stats[idx];
                        return RadarChartTitle(
                          text: '${s.meta.name} (${s.normalizedScore}%)',
                        );
                      },
                      dataSets: [
                        RadarDataSet(
                          fillColor: Colors.transparent,
                          borderColor: Colors.transparent,
                          borderWidth: 0,
                          entryRadius: 0,
                          dataEntries: List.filled(
                            stats.length,
                            const RadarEntry(value: 100.0),
                          ),
                        ),
                        RadarDataSet(
                          fillColor:
                              const Color(0xFF0866FF).withValues(alpha: 0.18),
                          borderColor: const Color(0xFF0866FF),
                          borderWidth: 2.5,
                          entryRadius: 4,
                          dataEntries: stats
                              .map((s) => RadarEntry(
                                    value: math.max(
                                      6.0,
                                      s.normalizedScore.toDouble(),
                                    ),
                                  ))
                              .toList(),
                        ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 10),
              // Single-line interactive 5-pillar buttons directly integrated with the Pentagon chart
              Row(
                children: [
                  for (var i = 0; i < stats.length; i++) ...[
                    if (i > 0) const SizedBox(width: 5),
                    Expanded(
                      child: Builder(builder: (_) {
                        final s = stats[i];
                        final selected = focused?.meta.name == s.meta.name;
                        return InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () {
                            setState(() => _selectedPillar = s.meta.name);
                            widget.onOpenPillar?.call(s.meta.name);
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 4, vertical: 7),
                            decoration: BoxDecoration(
                              color: selected
                                  ? s.meta.color.withValues(alpha: 0.16)
                                  : cs.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: selected
                                    ? s.meta.color
                                    : cs.outlineVariant.withValues(alpha: 0.55),
                              ),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Container(
                                      width: 7,
                                      height: 7,
                                      decoration: BoxDecoration(
                                        color: s.meta.color,
                                        shape: BoxShape.circle,
                                        border:
                                            Border.all(color: s.meta.ringColor),
                                      ),
                                    ),
                                    const SizedBox(width: 3),
                                    Flexible(
                                      child: Text(
                                        s.meta.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 1),
                                Text(
                                  '${s.normalizedScore}%',
                                  style: TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w800,
                                    color: cs.primary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }),
                    ),
                  ],
                ],
              ),
              if (focused != null) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    '${focused.meta.name}: ${focused.habitsCount} habits • ${focused.tasksCount} tasks • ${focused.focusMinutes}m focus • ${focused.learningsCount} learnings • ${focused.journalCount} journal • ₹${(focused.spentMinor / 100).toStringAsFixed(0)} spent',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: cs.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}
