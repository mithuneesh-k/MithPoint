import 'package:flutter/material.dart';

class ActivityHeatmap extends StatelessWidget {
  const ActivityHeatmap({
    super.key,
    required this.countsByDate,
    this.title = 'Activity Heatmap',
    this.accentColor = const Color(0xFF2563EB),
    this.weeks = 18,
  });

  final Map<String, int> countsByDate;
  final String title;
  final Color accentColor;
  final int weeks;

  String _fmtKey(DateTime d) {
    final y = d.year.toString().padLeft(4, '0');
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '$y-$m-$day';
  }

  String _fmtDisplay(DateTime d) {
    final day = d.day.toString().padLeft(2, '0');
    final m = d.month.toString().padLeft(2, '0');
    return '$day-$m-${d.year}';
  }

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    final end = DateTime(today.year, today.month, today.day);
    final totalDays = weeks * 7;
    final start = end.subtract(Duration(days: totalDays - 1));
    final alignedStart = start.subtract(Duration(days: (start.weekday - 1) % 7));

    final columns = <List<DateTime>>[];
    var cursor = alignedStart;
    while (!cursor.isAfter(end)) {
      final col = <DateTime>[];
      for (var i = 0; i < 7; i++) {
        col.add(cursor);
        cursor = cursor.add(const Duration(days: 1));
      }
      columns.add(col);
    }

    var activeDays = 0;
    var totalCount = 0;
    for (final e in countsByDate.entries) {
      if (e.value > 0) {
        activeDays++;
        totalCount += e.value;
      }
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.6),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                ),
              ),
              Text(
                '$totalCount logs · $activeDays days',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            reverse: true,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: columns.map((col) {
                return Padding(
                  padding: const EdgeInsets.only(right: 3),
                  child: Column(
                    children: col.map((day) {
                      final inRange = !day.isAfter(end);
                      final key = _fmtKey(day);
                      final count = inRange ? (countsByDate[key] ?? 0) : 0;
                      Color cellColor;
                      if (!inRange) {
                        cellColor = Colors.transparent;
                      } else if (count <= 0) {
                        cellColor = Theme.of(context)
                            .colorScheme
                            .surfaceContainerHighest
                            .withValues(alpha: 0.7);
                      } else if (count == 1) {
                        cellColor = accentColor.withValues(alpha: 0.35);
                      } else if (count == 2) {
                        cellColor = accentColor.withValues(alpha: 0.62);
                      } else if (count == 3) {
                        cellColor = accentColor.withValues(alpha: 0.85);
                      } else {
                        cellColor = accentColor;
                      }
                      return Tooltip(
                        message: inRange
                            ? '${_fmtDisplay(day)}: $count'
                            : '',
                        child: Container(
                          width: 11,
                          height: 11,
                          margin: const EdgeInsets.only(bottom: 3),
                          decoration: BoxDecoration(
                            color: cellColor,
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }
}
