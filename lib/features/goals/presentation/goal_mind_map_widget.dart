import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';

import '../../../core/database/app_database.dart';
import '../../../core/widgets/mith_glossy_ui.dart';

class QuestPillarMeta {
  const QuestPillarMeta({
    required this.id,
    required this.label,
    required this.singular,
    required this.tagline,
    required this.accent,
    required this.softBg,
    required this.icon,
    required this.emptyPrompt,
  });

  final String id;
  final String label;
  final String singular;
  final String tagline;
  final Color accent;
  final Color softBg;
  final IconData icon;
  final String emptyPrompt;
}

const List<QuestPillarMeta> questPillarMetas = [
  QuestPillarMeta(
    id: 'goal',
    label: 'Goals',
    singular: 'Goal',
    tagline: 'Outcomes I love to achieve & am willing to work for.',
    accent: Color(0xFF2563EB),
    softBg: Color(0xFFEFF6FF),
    icon: LucideIcons.target,
    emptyPrompt: 'No goals yet. Define an outcome worth building toward.',
  ),
  QuestPillarMeta(
    id: 'commitment',
    label: 'Commitments',
    singular: 'Commitment',
    tagline: 'Responsibilities toward people, society & divine service.',
    accent: Color(0xFF0D9488),
    softBg: Color(0xFFF0FDFA),
    icon: LucideIcons.shield_check,
    emptyPrompt: 'No commitments yet. Track ongoing jars & life duties.',
  ),
  QuestPillarMeta(
    id: 'passion',
    label: 'Passions',
    singular: 'Passion',
    tagline: 'Things I love for pure joy — no pressure, no scoreboard.',
    accent: Color(0xFF6366F1),
    softBg: Color(0xFFEEF2FF),
    icon: LucideIcons.sparkles,
    emptyPrompt: 'No passions yet. Keep room for things you purely enjoy.',
  ),
  QuestPillarMeta(
    id: 'dream',
    label: 'Dreams',
    singular: 'Dream',
    tagline: 'Possibilities I hope could happen — preserved freely.',
    accent: Color(0xFF0284C7),
    softBg: Color(0xFFF0F9FF),
    icon: LucideIcons.cloud_sun,
    emptyPrompt: 'No dreams saved yet. Preserve future possibilities.',
  ),
];

QuestPillarMeta questMetaFor(String rawPillar) {
  final p = rawPillar.trim().toLowerCase();
  return questPillarMetas.firstWhere(
    (m) => m.id == p,
    orElse: () => questPillarMetas.first,
  );
}

Map<String, dynamic> decodeQuestConfig(String raw) {
  try {
    final v = jsonDecode(raw);
    if (v is Map<String, dynamic>) return v;
    if (v is Map) return v.map((k, val) => MapEntry('$k', val));
  } catch (_) {}
  return const {};
}

List<String> getLinkedHabitIdsFromGoal(Goal g) {
  final cfg = decodeQuestConfig(g.sourceConfigJson);
  final raw = cfg['linked_habit_ids'];
  if (raw is List) {
    return raw.map((e) => '$e').where((s) => s.trim().isNotEmpty).toList();
  }
  return const [];
}

/// Computes MithHQ-parity live completion percentage (0-100) across child goals,
/// virtual jars, milestones, linked habits, and direct target progress.
int computeGoalProgressPct(
  Goal g,
  List<Goal> allGoals,
  List<GoalMilestone> allMilestones,
  Set<String> completedHabitIdsToday,
) {
  if (g.status == 'completed') return 100;
  final cfg = decodeQuestConfig(g.sourceConfigJson);
  if (g.questPillar == 'commitment' && cfg['commitment_type'] == 'ongoing_jar') {
    final cap = ((cfg['jar_capacity'] as num?) ?? 5).toDouble().clamp(1, 9999);
    final cur = ((cfg['jar_current'] as num?) ?? 0).toDouble().clamp(0, cap);
    return ((cur / cap) * 100).round().clamp(0, 100);
  }

  final kids = allGoals.where((c) => c.parentGoalId == g.id).toList();
  final ms = allMilestones.where((m) => m.goalId == g.id).toList();
  final habits = getLinkedHabitIdsFromGoal(g);

  final signals = <double>[];
  for (final k in kids) {
    signals.add(
      computeGoalProgressPct(k, allGoals, allMilestones, completedHabitIdsToday) /
          100.0,
    );
  }
  for (final m in ms) {
    signals.add(m.isCompleted ? 1.0 : 0.0);
  }
  for (final hid in habits) {
    signals.add(completedHabitIdsToday.contains(hid) ? 1.0 : 0.0);
  }
  if (signals.isEmpty && g.targetValue > g.baselineValue) {
    final pct = ((g.currentValue - g.baselineValue) /
            (g.targetValue - g.baselineValue))
        .clamp(0.0, 1.0);
    return (pct * 100).round();
  }
  if (signals.isEmpty) return 0;
  final avg = signals.reduce((a, b) => a + b) / signals.length;
  return (avg * 100).round().clamp(0, 100);
}

/// Circular Progress Ring matching MithHQ's QuestProgressRing.
class QuestProgressRing extends StatelessWidget {
  const QuestProgressRing({
    super.key,
    required this.pct,
    required this.color,
    this.size = 48,
    this.strokeWidth = 5,
  });

  final int pct;
  final Color color;
  final double size;
  final double strokeWidth;

  @override
  Widget build(BuildContext context) {
    final clamped = pct.clamp(0, 100);
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: Size(size, size),
            painter: _RingPainter(
              progress: clamped / 100.0,
              color: color,
              trackColor: color.withValues(alpha: 0.16),
              strokeWidth: strokeWidth,
            ),
          ),
          Text(
            '$clamped%',
            style: TextStyle(
              fontSize: size < 44 ? 10 : 11.5,
              fontWeight: FontWeight.w900,
              color: Theme.of(context).colorScheme.onSurface,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.progress,
    required this.color,
    required this.trackColor,
    required this.strokeWidth,
  });

  final double progress;
  final Color color;
  final Color trackColor;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawCircle(center, radius, trackPaint);

    if (progress > 0) {
      final arcPaint = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        2 * math.pi * progress,
        false,
        arcPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RingPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color;
}

/// Sculpted Bucket FAB matching MithHQ's FloatingBucketIcon.
class FloatingBucketButton extends StatelessWidget {
  const FloatingBucketButton({
    super.key,
    required this.count,
    required this.onTap,
  });

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF0D9488), Color(0xFF0284C7)],
            ),
            borderRadius: BorderRadius.circular(22),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF0D9488).withValues(alpha: 0.35),
                blurRadius: 14,
                offset: const Offset(0, 6),
              ),
            ],
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.3),
              width: 1.2,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              CustomPaint(
                size: const Size(22, 22),
                painter: _BucketIconPainter(),
              ),
              const SizedBox(width: 7),
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Bucket List',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                      height: 1.05,
                    ),
                  ),
                  Text(
                    '$count saved',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.85),
                      fontWeight: FontWeight.w600,
                      fontSize: 10,
                      height: 1.1,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BucketIconPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final stroke = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Handle arc
    canvas.drawArc(
      Rect.fromLTRB(w * 0.24, h * 0.08, w * 0.76, h * 0.45),
      math.pi,
      math.pi,
      false,
      stroke,
    );
    // Rim
    canvas.drawLine(
      Offset(w * 0.14, h * 0.34),
      Offset(w * 0.86, h * 0.34),
      stroke,
    );
    // Trapezoid pail body
    final body = Path()
      ..moveTo(w * 0.20, h * 0.34)
      ..lineTo(w * 0.29, h * 0.88)
      ..quadraticBezierTo(w * 0.50, h * 0.94, w * 0.71, h * 0.88)
      ..lineTo(w * 0.80, h * 0.34);
    canvas.drawPath(body, stroke);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _MindTreeNode {
  _MindTreeNode({
    required this.goal,
    required this.children,
    required this.width,
    required this.pct,
  });

  final Goal goal;
  final List<_MindTreeNode> children;
  final double width;
  final int pct;
  double x = 0;
  double y = 0;
}

/// Interactive Hierarchy Mind Map Canvas mirroring MithHQ's GoalMindMap.tsx.
class GoalMindMapCanvas extends StatefulWidget {
  const GoalMindMapCanvas({
    super.key,
    required this.rootGoals,
    required this.allGoals,
    required this.allMilestones,
    required this.allRelationships,
    required this.completedHabitIdsToday,
    required this.onSelectGoal,
    required this.onToggleDone,
    this.selectedGoalId,
    this.title = 'Hierarchy Mind Map',
    this.height = 420,
  });

  final List<Goal> rootGoals;
  final List<Goal> allGoals;
  final List<GoalMilestone> allMilestones;
  final List<GoalRelationship> allRelationships;
  final Set<String> completedHabitIdsToday;
  final void Function(Goal goal) onSelectGoal;
  final void Function(Goal goal) onToggleDone;
  final String? selectedGoalId;
  final String title;
  final double height;

  @override
  State<GoalMindMapCanvas> createState() => _GoalMindMapCanvasState();
}

class _GoalMindMapCanvasState extends State<GoalMindMapCanvas> {
  static const double _nodeW = 196;
  static const double _nodeH = 82;
  static const double _hGap = 24;
  static const double _vGap = 68;
  static const double _pad = 36;

  final TransformationController _txCtrl = TransformationController();
  double _zoom = 1.0;

  @override
  void dispose() {
    _txCtrl.dispose();
    super.dispose();
  }

  _MindTreeNode _buildTree(Goal g, Set<String> visited) {
    final kids = widget.allGoals
        .where((c) => c.parentGoalId == g.id && !visited.contains(c.id))
        .map((c) => _buildTree(c, {...visited, c.id}))
        .toList();
    final pct = computeGoalProgressPct(
      g,
      widget.allGoals,
      widget.allMilestones,
      widget.completedHabitIdsToday,
    );
    final childWidth = kids.isEmpty
        ? _nodeW
        : kids.fold<double>(0, (s, k) => s + k.width) +
            _hGap * (kids.length - 1);
    return _MindTreeNode(
      goal: g,
      children: kids,
      width: math.max(_nodeW, childWidth),
      pct: pct,
    );
  }

  void _assignCoords(
    _MindTreeNode node,
    double leftX,
    int depth,
    Map<String, _MindTreeNode> byId,
  ) {
    node.x = leftX + node.width / 2 - _nodeW / 2;
    node.y = _pad + depth * (_nodeH + _vGap);
    byId[node.goal.id] = node;
    var cursor = leftX;
    for (final kid in node.children) {
      _assignCoords(kid, cursor, depth + 1, byId);
      cursor += kid.width + _hGap;
    }
  }

  void _setScale(double target) {
    final clamped = target.clamp(0.45, 1.8);
    _zoom = clamped;
    _txCtrl.value = Matrix4.diagonal3Values(clamped, clamped, 1.0);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    if (widget.rootGoals.isEmpty) {
      return Container(
        height: 220,
        decoration: BoxDecoration(
          color: const Color(0xFF0B1426),
          borderRadius: BorderRadius.circular(20),
        ),
        alignment: Alignment.center,
        child: const Text(
          'Add a Goal or Sub-goal to view its Hierarchy Tree',
          style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w600),
        ),
      );
    }

    final trees =
        widget.rootGoals.map((r) => _buildTree(r, {r.id})).toList();
    final nodeMap = <String, _MindTreeNode>{};
    var cursorX = _pad;
    for (final t in trees) {
      _assignCoords(t, cursorX, 0, nodeMap);
      cursorX += t.width + _hGap * 1.5;
    }

    final nodes = nodeMap.values.toList();
    final canvasW = math.max(
      360.0,
      nodes.fold<double>(0, (m, n) => math.max(m, n.x + _nodeW + _pad)),
    );
    final canvasH = math.max(
      260.0,
      nodes.fold<double>(0, (m, n) => math.max(m, n.y + _nodeH + _pad)),
    );

    final edges = <(_MindTreeNode, _MindTreeNode)>[];
    for (final n in nodes) {
      for (final c in n.children) {
        edges.add((n, c));
      }
    }

    final crossLinks = widget.allRelationships
        .where((r) =>
            nodeMap.containsKey(r.fromGoalId) && nodeMap.containsKey(r.toGoalId))
        .toList();

    return Container(
      height: widget.height,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF0B1426), Color(0xFF0F1D3A)],
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            color: Colors.white.withValues(alpha: 0.05),
            child: Row(
              children: [
                const Icon(LucideIcons.git_branch,
                    size: 16, color: Color(0xFF60A5FA)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                    ),
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(LucideIcons.zoom_out,
                      size: 16, color: Colors.white70),
                  onPressed: () => _setScale(_zoom - 0.15),
                ),
                Text(
                  '${(_zoom * 100).round()}%',
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(LucideIcons.zoom_in,
                      size: 16, color: Colors.white70),
                  onPressed: () => _setScale(_zoom + 0.15),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Reset Zoom',
                  icon: const Icon(LucideIcons.rotate_ccw,
                      size: 15, color: Colors.white70),
                  onPressed: () => _setScale(1.0),
                ),
              ],
            ),
          ),
          Expanded(
            child: InteractiveViewer(
              transformationController: _txCtrl,
              constrained: false,
              boundaryMargin: const EdgeInsets.all(140),
              minScale: 0.45,
              maxScale: 1.8,
              child: SizedBox(
                width: canvasW,
                height: canvasH,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _MindMapLinesPainter(
                          edges: edges,
                          crossLinks: crossLinks,
                          nodeMap: nodeMap,
                          nodeW: _nodeW,
                          nodeH: _nodeH,
                        ),
                      ),
                    ),
                    for (final node in nodes)
                      _buildNodeCard(context, node),
                  ],
                ),
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            color: Colors.white.withValues(alpha: 0.04),
            child: Row(
              children: [
                Text(
                  '${nodes.length} nodes · ${crossLinks.length} links',
                  style: const TextStyle(color: Colors.white60, fontSize: 11),
                ),
                const Spacer(),
                const Text(
                  'Tap node to open · Tick to finish',
                  style: TextStyle(color: Color(0xFF5EEAD4), fontSize: 10.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNodeCard(BuildContext context, _MindTreeNode node) {
    final g = node.goal;
    final meta = questMetaFor(g.questPillar);
    final cfg = decodeQuestConfig(g.sourceConfigJson);
    final isAction = cfg['is_action'] == true;
    final isRoot = g.parentGoalId == null || g.parentGoalId!.trim().isEmpty;
    final isDone = g.status == 'completed';
    final isSelected = widget.selectedGoalId == g.id;
    final habitCount = getLinkedHabitIdsFromGoal(g).length;

    return Positioned(
      left: node.x,
      top: node.y,
      width: _nodeW,
      height: _nodeH,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => widget.onSelectGoal(g),
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: isSelected
                  ? meta.softBg
                  : const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isSelected
                    ? meta.accent
                    : isDone
                        ? const Color(0xFF16A36A)
                        : meta.accent.withValues(alpha: 0.55),
                width: isSelected ? 2.2 : 1.4,
              ),
              boxShadow: [
                BoxShadow(
                  color: (isSelected ? meta.accent : Colors.black)
                      .withValues(alpha: 0.25),
                  blurRadius: 12,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    InkWell(
                      onTap: () => widget.onToggleDone(g),
                      child: Padding(
                        padding: const EdgeInsets.only(right: 6, top: 1),
                        child: Icon(
                          isDone
                              ? LucideIcons.circle_check
                              : LucideIcons.circle,
                          size: 17,
                          color:
                              isDone ? const Color(0xFF16A36A) : meta.accent,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        g.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          height: 1.15,
                          color: const Color(0xFF0F172A),
                          decoration: isDone ? TextDecoration.lineThrough : null,
                        ),
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    MithGlassPill(
                      label: isRoot
                          ? meta.singular
                          : (isAction ? 'Action' : 'Sub-goal'),
                      color: meta.accent,
                    ),
                    const Spacer(),
                    if (habitCount > 0) ...[
                      Icon(LucideIcons.flame,
                          size: 12, color: Colors.orange.shade700),
                      Text(
                        '$habitCount',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: Colors.orange.shade700,
                        ),
                      ),
                      const SizedBox(width: 5),
                    ],
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: meta.accent.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '${node.pct}%',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                          color: meta.accent,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MindMapLinesPainter extends CustomPainter {
  _MindMapLinesPainter({
    required this.edges,
    required this.crossLinks,
    required this.nodeMap,
    required this.nodeW,
    required this.nodeH,
  });

  final List<(_MindTreeNode, _MindTreeNode)> edges;
  final List<GoalRelationship> crossLinks;
  final Map<String, _MindTreeNode> nodeMap;
  final double nodeW;
  final double nodeH;

  @override
  void paint(Canvas canvas, Size size) {
    // Dot grid background
    final dotPaint = Paint()..color = Colors.white.withValues(alpha: 0.08);
    for (double x = 16; x < size.width; x += 24) {
      for (double y = 16; y < size.height; y += 24) {
        canvas.drawCircle(Offset(x, y), 1.0, dotPaint);
      }
    }

    // Tree edges
    final linePaint = Paint()
      ..color = const Color(0xFF60A5FA).withValues(alpha: 0.65)
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke;

    for (final (parent, child) in edges) {
      final p0 = Offset(parent.x + nodeW / 2, parent.y + nodeH);
      final p1 = Offset(child.x + nodeW / 2, child.y);
      final midY = (p0.dy + p1.dy) / 2;
      final path = Path()
        ..moveTo(p0.dx, p0.dy)
        ..cubicTo(p0.dx, midY, p1.dx, midY, p1.dx, p1.dy);
      canvas.drawPath(path, linePaint);
    }

    // Dashed teal cross-quest links
    final crossPaint = Paint()
      ..color = const Color(0xFF2DD4BF).withValues(alpha: 0.72)
      ..strokeWidth = 1.6
      ..style = PaintingStyle.stroke;

    for (final rel in crossLinks) {
      final from = nodeMap[rel.fromGoalId];
      final to = nodeMap[rel.toGoalId];
      if (from == null || to == null) continue;
      final a = Offset(from.x + nodeW, from.y + nodeH / 2);
      final b = Offset(to.x, to.y + nodeH / 2);
      _drawDashedLine(canvas, a, b, crossPaint);
    }
  }

  void _drawDashedLine(Canvas canvas, Offset a, Offset b, Paint paint) {
    final total = (b - a).distance;
    if (total <= 1) return;
    final dir = (b - a) / total;
    const dash = 6.0;
    const gap = 4.0;
    double dist = 0;
    while (dist < total) {
      final start = a + dir * dist;
      final end = a + dir * math.min(dist + dash, total);
      canvas.drawLine(start, end, paint);
      dist += dash + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _MindMapLinesPainter old) =>
      old.edges.length != edges.length ||
      old.crossLinks.length != crossLinks.length;
}
