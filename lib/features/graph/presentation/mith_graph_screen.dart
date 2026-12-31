import 'dart:convert';
import 'dart:math' as math;

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/widgets/mith_glossy_ui.dart';
import '../../goals/presentation/tracker_shelf_widget.dart';

enum MithGraphKind {
  pillar,
  person,
  journal,
  knowledge,
  library,
  habit,
  quest,
  category,
  finance,
}

class _GNode {
  _GNode({
    required this.key,
    required this.id,
    required this.kind,
    required this.label,
    required this.subtitle,
    required this.pillar,
    required this.color,
    required this.radius,
    this.tableName,
  });

  final String key;
  final String id;
  final MithGraphKind kind;
  final String label;
  final String subtitle;
  final String pillar;
  final Color color;
  final double radius;
  final String? tableName;
}

class _GEdge {
  _GEdge({
    required this.id,
    required this.from,
    required this.to,
    required this.label,
    this.isUserLink = false,
    this.entityLinkId,
  });

  final String id;
  final String from;
  final String to;
  final String label;
  final bool isUserLink;
  final String? entityLinkId;
}

class MithGraphScreen extends ConsumerStatefulWidget {
  const MithGraphScreen({super.key});

  @override
  ConsumerState<MithGraphScreen> createState() => _MithGraphScreenState();
}

class _MithGraphScreenState extends ConsumerState<MithGraphScreen> {
  static const _uuid = Uuid();
  String _search = '';
  final Set<String> _enabledPillars = {
    'Body',
    'Mind',
    'Career',
    'Heart',
    'Life',
  };
  final Set<MithGraphKind> _enabledKinds = MithGraphKind.values.toSet();
  bool _showOrphans = true;
  bool _localOneHop = false;
  String? _selectedKey;

  Color _kindColor(MithGraphKind k) {
    switch (k) {
      case MithGraphKind.pillar:
        return const Color(0xFF2563EB);
      case MithGraphKind.person:
        return const Color(0xFFEC4899);
      case MithGraphKind.journal:
        return const Color(0xFF3B82F6);
      case MithGraphKind.knowledge:
        return const Color(0xFF10B981);
      case MithGraphKind.library:
        return const Color(0xFF8B5CF6);
      case MithGraphKind.habit:
        return const Color(0xFFF59E0B);
      case MithGraphKind.quest:
        return const Color(0xFF0866FF);
      case MithGraphKind.category:
        return const Color(0xFF14B8A6);
      case MithGraphKind.finance:
        return const Color(0xFF059669);
    }
  }

  String _kindLabel(MithGraphKind k) {
    switch (k) {
      case MithGraphKind.pillar:
        return 'Pillars';
      case MithGraphKind.person:
        return 'People';
      case MithGraphKind.journal:
        return 'Journals';
      case MithGraphKind.knowledge:
        return 'Knowledge';
      case MithGraphKind.library:
        return 'Library';
      case MithGraphKind.habit:
        return 'Habits';
      case MithGraphKind.quest:
        return 'MithQuest';
      case MithGraphKind.category:
        return 'Categories';
      case MithGraphKind.finance:
        return 'Finance';
    }
  }

  Future<Map<String, dynamic>> _loadGraphData(AppDatabase db) async {
    final contacts = await db.select(db.contacts).get();
    final journals = await db.select(db.journalEntries).get();
    final jLinks = await db.select(db.journalContactLinks).get();
    final kNotes = await db.select(db.knowledgeNotes).get();
    final libItems = await db.select(db.libraryItems).get();
    final habits = await db.select(db.habits).get();
    final goals = await db.select(db.goals).get();
    final gRels = await db.select(db.goalRelationships).get();
    final lifeCats = await db.select(db.lifeCategories).get();
    final accounts = await db.select(db.financialAccounts).get();
    final eLinks = await db.select(db.entityLinks).get();

    final nodes = <_GNode>[];
    final edges = <_GEdge>[];
    final keys = <String>{};

    void addNode(_GNode n) {
      if (keys.add(n.key)) nodes.add(n);
    }

    void addEdge(_GEdge e) {
      if (e.from != e.to && keys.contains(e.from) && keys.contains(e.to)) {
        edges.add(e);
      }
    }

    // Center: 5 Life Pillars
    for (final pm in MithPillars.all) {
      addNode(_GNode(
        key: 'pillar:${pm.name}',
        id: pm.name,
        kind: MithGraphKind.pillar,
        label: pm.name,
        subtitle: 'Central Life Pillar',
        pillar: pm.name,
        color: pm.color,
        radius: 20,
      ));
    }

    for (final c in lifeCats) {
      final p = MithPillars.resolveFromName(c.name, explicitPillar: c.pillar) ??
          'Life';
      final k = 'category:${c.id}';
      addNode(_GNode(
        key: k,
        id: c.id,
        kind: MithGraphKind.category,
        label: c.name,
        subtitle: 'Category · $p',
        pillar: p,
        color: _kindColor(MithGraphKind.category),
        radius: 9,
        tableName: 'life_categories',
      ));
      addEdge(_GEdge(
        id: 'cp_${c.id}',
        from: 'pillar:$p',
        to: k,
        label: 'pillar',
      ));
    }

    for (final c in contacts.where((x) => !x.isArchived).take(100)) {
      final k = 'person:${c.id}';
      addNode(_GNode(
        key: k,
        id: c.id,
        kind: MithGraphKind.person,
        label: c.fullName,
        subtitle: c.relationshipCategory.isNotEmpty
            ? c.relationshipCategory
            : 'Person',
        pillar: 'Heart',
        color: _kindColor(MithGraphKind.person),
        radius: 10,
        tableName: 'contacts',
      ));
      addEdge(_GEdge(
        id: 'pp_${c.id}',
        from: 'pillar:Heart',
        to: k,
        label: 'heart',
      ));
    }

    final recentJournals = [...journals]
      ..sort((a, b) => b.dateKey.compareTo(a.dateKey));
    final jSlice = recentJournals.take(70).toList();
    final jByDate = <String, JournalEntry>{};
    for (final j in jSlice) {
      jByDate[j.dateKey] = j;
      final k = 'journal:${j.id}';
      addNode(_GNode(
        key: k,
        id: j.id,
        kind: MithGraphKind.journal,
        label: j.title.trim().isNotEmpty ? j.title.trim() : j.dateKey,
        subtitle: 'Journal · ${j.dateKey}',
        pillar: 'Life',
        color: _kindColor(MithGraphKind.journal),
        radius: 9,
        tableName: 'journal_entries',
      ));
      addEdge(_GEdge(
        id: 'jp_${j.id}',
        from: 'pillar:Life',
        to: k,
        label: 'life',
      ));
    }

    for (final jl in jLinks) {
      final j = jByDate[jl.dateKey];
      if (j != null) {
        addEdge(_GEdge(
          id: 'jcl_${jl.id}',
          from: 'journal:${j.id}',
          to: 'person:${jl.contactId}',
          label: 'mentions',
        ));
      }
    }

    for (final kn in kNotes.take(80)) {
      final p = MithPillars.resolveFromName(kn.topicName) ?? 'Mind';
      final k = 'knowledge:${kn.id}';
      addNode(_GNode(
        key: k,
        id: kn.id,
        kind: MithGraphKind.knowledge,
        label: kn.title,
        subtitle: 'Knowledge · ${kn.topicName}',
        pillar: p,
        color: _kindColor(MithGraphKind.knowledge),
        radius: 10,
        tableName: 'knowledge_notes',
      ));
      addEdge(_GEdge(
        id: 'kp_${kn.id}',
        from: 'pillar:$p',
        to: k,
        label: 'knowledge',
      ));
    }

    for (final li in libItems.take(80)) {
      var p = 'Mind';
      try {
        final cats = (jsonDecode(li.categoriesJson) as List?) ?? const [];
        if (cats.isNotEmpty) {
          p = MithPillars.resolveFromName('${cats.first}') ?? 'Mind';
        }
      } catch (_) {}
      final k = 'library:${li.id}';
      addNode(_GNode(
        key: k,
        id: li.id,
        kind: MithGraphKind.library,
        label: li.title,
        subtitle: 'Library · ${li.mediaType}',
        pillar: p,
        color: _kindColor(MithGraphKind.library),
        radius: 9,
        tableName: 'library_items',
      ));
      addEdge(_GEdge(
        id: 'lp_${li.id}',
        from: 'pillar:$p',
        to: k,
        label: 'library',
      ));
      try {
        final pids = (jsonDecode(li.peopleIdsJson) as List?) ?? const [];
        for (final pid in pids) {
          addEdge(_GEdge(
            id: 'lpp_${li.id}_$pid',
            from: k,
            to: 'person:$pid',
            label: 'important_person',
          ));
        }
      } catch (_) {}
    }

    for (final h in habits.where((x) => !x.isArchived)) {
      final p = MithPillars.resolveFromName(h.categoryName) ?? 'Life';
      final k = 'habit:${h.id}';
      addNode(_GNode(
        key: k,
        id: h.id,
        kind: MithGraphKind.habit,
        label: h.name,
        subtitle: 'Habit · ${h.categoryName}',
        pillar: p,
        color: _kindColor(MithGraphKind.habit),
        radius: 9,
        tableName: 'habits',
      ));
      addEdge(_GEdge(
        id: 'hp_${h.id}',
        from: 'pillar:$p',
        to: k,
        label: 'habit',
      ));
    }

    for (final g in goals.where((x) => x.status != 'archived')) {
      final p = MithPillars.resolveFromName(g.pillar) ?? 'Life';
      final k = 'quest:${g.id}';
      addNode(_GNode(
        key: k,
        id: g.id,
        kind: MithGraphKind.quest,
        label: g.name,
        subtitle: '${g.questPillar.toUpperCase()} · $p',
        pillar: p,
        color: _kindColor(MithGraphKind.quest),
        radius: g.parentGoalId != null ? 8 : 12,
        tableName: 'goals',
      ));
      if (g.parentGoalId != null && g.parentGoalId!.trim().isNotEmpty) {
        addEdge(_GEdge(
          id: 'qs_${g.id}',
          from: 'quest:${g.parentGoalId}',
          to: k,
          label: 'sub_goal',
        ));
      } else {
        addEdge(_GEdge(
          id: 'qp_${g.id}',
          from: 'pillar:$p',
          to: k,
          label: 'quest',
        ));
      }
    }

    for (final gr in gRels) {
      addEdge(_GEdge(
        id: 'gr_${gr.id}',
        from: 'quest:${gr.fromGoalId}',
        to: 'quest:${gr.toGoalId}',
        label: gr.relationType,
      ));
    }

    for (final a in accounts.where((x) => !x.isArchived)) {
      final k = 'finance:${a.id}';
      addNode(_GNode(
        key: k,
        id: a.id,
        kind: MithGraphKind.finance,
        label: a.name,
        subtitle: 'Account · ${a.accountType}',
        pillar: 'Life',
        color: _kindColor(MithGraphKind.finance),
        radius: 9,
      ));
      addEdge(_GEdge(
        id: 'fp_${a.id}',
        from: 'pillar:Life',
        to: k,
        label: 'finance',
      ));
    }

    for (final el in eLinks) {
      addEdge(_GEdge(
        id: 'el_${el.id}',
        from: '${el.sourceType}:${el.sourceId}',
        to: '${el.targetType}:${el.targetId}',
        label: el.relationLabel,
        isUserLink: true,
        entityLinkId: el.id,
      ));
    }

    return {'nodes': nodes, 'edges': edges};
  }

  Map<String, Offset> _computeIslandLayout(
    List<_GNode> nodes,
    List<_GEdge> edges,
  ) {
    final pos = <String, Offset>{};
    const center = Offset(500, 400);
    final pillarNames = ['Body', 'Mind', 'Career', 'Heart', 'Life'];
    final pillarOffsets = <String, Offset>{};

    for (var i = 0; i < pillarNames.length; i++) {
      final angle = (i / 5) * math.pi * 2 - math.pi / 2;
      final pt = center + Offset(math.cos(angle) * 140, math.sin(angle) * 140);
      pillarOffsets[pillarNames[i]] = pt;
      pos['pillar:${pillarNames[i]}'] = pt;
    }

    final byPillar = <String, List<_GNode>>{};
    for (final n in nodes) {
      if (n.kind == MithGraphKind.pillar) continue;
      byPillar.putIfAbsent(n.pillar, () => []).add(n);
    }

    for (final entry in byPillar.entries) {
      final anchor = pillarOffsets[entry.key] ?? center;
      final baseAngle = math.atan2(anchor.dy - center.dy, anchor.dx - center.dx);
      final list = entry.value;
      for (var i = 0; i < list.length; i++) {
        final ring = (i ~/ 10) + 1;
        final spread = ((i % 10) - 4.5) * 0.24;
        final dist = 95.0 + ring * 52.0;
        pos[list[i].key] = anchor +
            Offset(
              math.cos(baseAngle + spread) * dist,
              math.sin(baseAngle + spread) * dist,
            );
      }
    }
    return pos;
  }

  Future<void> _openCreateLinkDialog(
    BuildContext context,
    AppDatabase db,
    List<_GNode> allNodes, {
    _GNode? initialSource,
  }) async {
    var sourceKey = initialSource?.key ?? 'pillar:Mind';
    var targetKey = '';
    var relation = 'related';
    var search = '';

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          final candidates = allNodes
              .where((n) =>
                  n.key != sourceKey &&
                  (search.trim().isEmpty ||
                      n.label
                          .toLowerCase()
                          .contains(search.trim().toLowerCase())))
              .take(30)
              .toList();

          return Padding(
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 16,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Create Synced MithGraph Link',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: allNodes.any((n) => n.key == sourceKey)
                        ? sourceKey
                        : null,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'From Node'),
                    items: [
                      for (final n in allNodes.take(80))
                        DropdownMenuItem(
                          value: n.key,
                          child: Text(
                            '${_kindLabel(n.kind)}: ${n.label}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (v) {
                      if (v != null) setSheet(() => sourceKey = v);
                    },
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final r in [
                        'related',
                        'inspires',
                        'learned_from',
                        'mentions',
                        'supports',
                        'part_of',
                      ])
                        ChoiceChip(
                          label: Text(r),
                          selected: relation == r,
                          onSelected: (_) => setSheet(() => relation = r),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    decoration: const InputDecoration(
                      prefixIcon: Icon(LucideIcons.search, size: 16),
                      hintText: 'Search target node...',
                      isDense: true,
                    ),
                    onChanged: (v) => setSheet(() => search = v),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 180,
                    child: ListView(
                      children: [
                        for (final c in candidates)
                          ListTile(
                            dense: true,
                            selected: targetKey == c.key,
                            title: Text(c.label),
                            subtitle: Text(_kindLabel(c.kind)),
                            trailing: targetKey == c.key
                                ? const Icon(LucideIcons.check, size: 16)
                                : null,
                            onTap: () => setSheet(() => targetKey = c.key),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: targetKey.isEmpty
                        ? null
                        : () async {
                            final sParts = sourceKey.split(':');
                            final tParts = targetKey.split(':');
                            final now = DateTime.now().toUtc();
                            await db.into(db.entityLinks).insert(
                                  EntityLinksCompanion.insert(
                                    id: _uuid.v4(),
                                    sourceType: sParts.first,
                                    sourceId: sParts.sublist(1).join(':'),
                                    targetType: tParts.first,
                                    targetId: tParts.sublist(1).join(':'),
                                    relationLabel: Value(relation),
                                    createdAt: now,
                                    updatedAt: Value(now),
                                  ),
                                );
                            ref.read(mithDbSyncServiceProvider).scheduleSync();
                            if (ctx.mounted) Navigator.pop(ctx);
                            if (mounted) setState(() {});
                          },
                    child: const Text('Create & Sync Link'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _openNodeSheet(
    BuildContext context,
    AppDatabase db,
    _GNode node,
    List<_GNode> allNodes,
    List<_GEdge> allEdges,
  ) async {
    final nodeMap = {for (final n in allNodes) n.key: n};
    final connected = <MapEntry<_GEdge, _GNode>>[];
    for (final e in allEdges) {
      if (e.from == node.key && nodeMap.containsKey(e.to)) {
        connected.add(MapEntry(e, nodeMap[e.to]!));
      } else if (e.to == node.key && nodeMap.containsKey(e.from)) {
        connected.add(MapEntry(e, nodeMap[e.from]!));
      }
    }

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  MithGlassPill(
                    label: '${_kindLabel(node.kind)} · ${node.pillar}',
                    color: node.color,
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(LucideIcons.link),
                    tooltip: 'Add Link',
                    onPressed: () {
                      Navigator.pop(ctx);
                      _openCreateLinkDialog(
                        context,
                        db,
                        allNodes,
                        initialSource: node,
                      );
                    },
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                node.label,
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              Text(
                node.subtitle,
                style: TextStyle(
                  fontSize: 12.5,
                  color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                ),
              ),
              const Divider(height: 22),
              const Text(
                'Connected Nodes',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 13.5,
                ),
              ),
              if (node.kind == MithGraphKind.quest) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    FilledButton.tonalIcon(
                      icon: const Icon(LucideIcons.plus, size: 15),
                      label: const Text('Add Sub-goal'),
                      onPressed: () async {
                        final ctrl = TextEditingController();
                        final title = await showDialog<String>(
                          context: ctx,
                          builder: (dCtx) => AlertDialog(
                            title: Text('Add Sub-goal to ${node.label}'),
                            content: TextField(
                              controller: ctrl,
                              autofocus: true,
                              decoration: const InputDecoration(
                                hintText: 'Sub-goal title...',
                              ),
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(dCtx),
                                child: const Text('Cancel'),
                              ),
                              FilledButton(
                                onPressed: () =>
                                    Navigator.pop(dCtx, ctrl.text.trim()),
                                child: const Text('Add'),
                              ),
                            ],
                          ),
                        );
                        ctrl.dispose();
                        if (title != null && title.isNotEmpty) {
                          final parentGoal = await (db.select(db.goals)
                                ..where((g) => g.id.equals(node.id)))
                              .getSingleOrNull();
                          if (parentGoal != null) {
                            await db.into(db.goals).insert(
                                  GoalsCompanion.insert(
                                    id: _uuid.v4(),
                                    name: title,
                                    parentGoalId: Value(parentGoal.id),
                                    pillar: Value(parentGoal.pillar),
                                    category: Value(parentGoal.category),
                                    questPillar: Value(parentGoal.questPillar),
                                    sourceConfigJson:
                                        Value(parentGoal.sourceConfigJson),
                                    createdAt: DateTime.now().toUtc(),
                                  ),
                                );
                            ref
                                .read(mithDbSyncServiceProvider)
                                .scheduleSync();
                            if (ctx.mounted) Navigator.pop(ctx);
                            if (mounted) setState(() {});
                          }
                        }
                      },
                    ),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.delete_outline, size: 15),
                      label: const Text('Delete'),
                      onPressed: () async {
                        await (db.delete(db.goals)
                              ..where((g) => g.id.equals(node.id)))
                            .go();
                        ref.read(mithDbSyncServiceProvider).scheduleSync();
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (mounted) setState(() => _selectedKey = null);
                      },
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 8),
              for (final entry in connected.take(25))
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(entry.value.label),
                  subtitle: Text(
                    '${entry.key.label} · ${_kindLabel(entry.value.kind)}',
                  ),
                  trailing: entry.key.isUserLink &&
                          entry.key.entityLinkId != null
                      ? IconButton(
                          icon: const Icon(Icons.link_off, size: 16),
                          onPressed: () async {
                            await (db.delete(db.entityLinks)
                                  ..where((l) =>
                                      l.id.equals(entry.key.entityLinkId!)))
                                .go();
                            ref.read(mithDbSyncServiceProvider).scheduleSync();
                            if (ctx.mounted) Navigator.pop(ctx);
                            if (mounted) setState(() {});
                          },
                        )
                      : null,
                  onTap: () {
                    Navigator.pop(ctx);
                    setState(() => _selectedKey = entry.value.key);
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final db = ref.watch(appDatabaseProvider);
    final cs = Theme.of(context).colorScheme;

    return FutureBuilder<Map<String, dynamic>>(
      future: _loadGraphData(db),
      builder: (context, snap) {
        final data = snap.data;
        final allNodes =
            (data?['nodes'] as List<_GNode>?) ?? const <_GNode>[];
        final allEdges =
            (data?['edges'] as List<_GEdge>?) ?? const <_GEdge>[];

        final q = _search.trim().toLowerCase();
        var visNodes = allNodes
            .where((n) =>
                _enabledPillars.contains(n.pillar) &&
                _enabledKinds.contains(n.kind) &&
                (q.isEmpty ||
                    n.label.toLowerCase().contains(q) ||
                    n.subtitle.toLowerCase().contains(q)))
            .toList();
        final visKeys = {for (final n in visNodes) n.key};
        var visEdges = allEdges
            .where((e) => visKeys.contains(e.from) && visKeys.contains(e.to))
            .toList();

        if (_localOneHop &&
            _selectedKey != null &&
            visKeys.contains(_selectedKey)) {
          final keep = <String>{_selectedKey!};
          for (final e in visEdges) {
            if (e.from == _selectedKey) keep.add(e.to);
            if (e.to == _selectedKey) keep.add(e.from);
          }
          visNodes = visNodes.where((n) => keep.contains(n.key)).toList();
          visEdges = visEdges
              .where((e) => keep.contains(e.from) && keep.contains(e.to))
              .toList();
        }

        if (!_showOrphans) {
          final linked = <String>{};
          for (final e in visEdges) {
            linked.add(e.from);
            linked.add(e.to);
          }
          visNodes = visNodes
              .where((n) =>
                  n.kind == MithGraphKind.pillar || linked.contains(n.key))
              .toList();
        }

        final positions = _computeIslandLayout(visNodes, visEdges);

        return Scaffold(
          appBar: AppBar(
            title: const Text('Lifedots'),
            actions: [
              IconButton(
                tooltip: 'Trackers Shelf (Jars & Piggy Banks)',
                icon: const Icon(LucideIcons.package_open),
                onPressed: () {
                  showModalBottomSheet(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) => Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                      child: SingleChildScrollView(
                        child: TrackerShelfWidget(db: db),
                      ),
                    ),
                  );
                },
              ),
              IconButton(
                tooltip: '1-Hop Local Focus',
                icon: Icon(
                  LucideIcons.eye,
                  color: _localOneHop ? cs.primary : null,
                ),
                onPressed: () => setState(() => _localOneHop = !_localOneHop),
              ),
              IconButton(
                tooltip: 'Create Link',
                icon: const Icon(LucideIcons.link),
                onPressed: () => _openCreateLinkDialog(context, db, allNodes),
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton(
            heroTag: 'mithgraph_add_link',
            onPressed: () => _openCreateLinkDialog(context, db, allNodes),
            child: const Icon(LucideIcons.plus),
          ),
          body: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
                child: TextField(
                  decoration: const InputDecoration(
                    prefixIcon: Icon(LucideIcons.search, size: 17),
                    hintText: 'Filter people, journals, notes, categories...',
                    isDense: true,
                  ),
                  onChanged: (v) => setState(() => _search = v),
                ),
              ),
              SizedBox(
                height: 36,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: [
                    for (final pm in MithPillars.all) ...[
                      FilterChip(
                        label: Text(pm.name, style: const TextStyle(fontSize: 11)),
                        selected: _enabledPillars.contains(pm.name),
                        onSelected: (v) {
                          setState(() {
                            if (v) {
                              _enabledPillars.add(pm.name);
                            } else if (_enabledPillars.length > 1) {
                              _enabledPillars.remove(pm.name);
                            }
                          });
                        },
                      ),
                      const SizedBox(width: 6),
                    ],
                  ],
                ),
              ),
              SizedBox(
                height: 36,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: [
                    FilterChip(
                      label: const Text('Orphans', style: TextStyle(fontSize: 11)),
                      selected: _showOrphans,
                      onSelected: (v) => setState(() => _showOrphans = v),
                    ),
                    const SizedBox(width: 6),
                    for (final k in MithGraphKind.values) ...[
                      FilterChip(
                        label: Text(_kindLabel(k),
                            style: const TextStyle(fontSize: 11)),
                        selected: _enabledKinds.contains(k),
                        onSelected: (v) {
                          setState(() {
                            if (v) {
                              _enabledKinds.add(k);
                            } else {
                              _enabledKinds.remove(k);
                            }
                          });
                        },
                      ),
                      const SizedBox(width: 6),
                    ],
                  ],
                ),
              ),
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                child: Row(
                  children: [
                    Text(
                      '${visNodes.length} nodes · ${visEdges.length} links',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                    const Spacer(),
                    const Text(
                      'Tap a node to inspect & link',
                      style: TextStyle(fontSize: 11),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: InteractiveViewer(
                  minScale: 0.35,
                  maxScale: 2.8,
                  boundaryMargin: const EdgeInsets.all(500),
                  child: GestureDetector(
                    onTapUp: (details) {
                      final tap = details.localPosition;
                      _GNode? hit;
                      for (final n in visNodes.reversed) {
                        final p = positions[n.key];
                        if (p == null) continue;
                        if ((p - tap).distance <= n.radius + 14) {
                          hit = n;
                          break;
                        }
                      }
                      if (hit != null) {
                        setState(() => _selectedKey = hit!.key);
                        _openNodeSheet(context, db, hit, allNodes, allEdges);
                      }
                    },
                    child: CustomPaint(
                      size: const Size(1000, 800),
                      painter: _MithGraphPainter(
                        nodes: visNodes,
                        edges: visEdges,
                        positions: positions,
                        selectedKey: _selectedKey,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _MithGraphPainter extends CustomPainter {
  _MithGraphPainter({
    required this.nodes,
    required this.edges,
    required this.positions,
    required this.selectedKey,
  });

  final List<_GNode> nodes;
  final List<_GEdge> edges;
  final Map<String, Offset> positions;
  final String? selectedKey;

  @override
  void paint(Canvas canvas, Size size) {
    final edgePaint = Paint()..strokeWidth = 1.1;
    final userEdgePaint = Paint()..strokeWidth = 2.0;

    for (final e in edges) {
      final a = positions[e.from];
      final b = positions[e.to];
      if (a == null || b == null) continue;
      final highlighted =
          selectedKey == null || e.from == selectedKey || e.to == selectedKey;
      if (e.isUserLink) {
        userEdgePaint.color = highlighted
            ? const Color(0xFF2563EB).withValues(alpha: 0.85)
            : const Color(0xFF2563EB).withValues(alpha: 0.15);
        canvas.drawLine(a, b, userEdgePaint);
      } else {
        edgePaint.color = highlighted
            ? const Color(0xFF64748B).withValues(alpha: 0.35)
            : const Color(0xFF94A3B8).withValues(alpha: 0.08);
        canvas.drawLine(a, b, edgePaint);
      }
    }

    final borderPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;

    for (final n in nodes) {
      final p = positions[n.key];
      if (p == null) continue;
      final fill = Paint()..color = n.color;
      canvas.drawCircle(p, n.radius, fill);
      canvas.drawCircle(p, n.radius, borderPaint);

      if (n.kind == MithGraphKind.pillar || n.key == selectedKey) {
        final tp = TextPainter(
          text: TextSpan(
            text: n.label,
            style: const TextStyle(
              color: Color(0xFF172033),
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: 110);
        tp.paint(canvas, Offset(p.dx - tp.width / 2, p.dy + n.radius + 3));
      }
    }
  }

  @override
  bool shouldRepaint(covariant _MithGraphPainter oldDelegate) => true;
}
