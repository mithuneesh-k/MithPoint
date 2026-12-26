import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';

import '../events/activity_event_model.dart';

class ActivityTile extends StatelessWidget {
  const ActivityTile({
    super.key,
    required this.event,
    this.onTap,
  });

  final HydratedActivityEvent event;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final (icon, color) = _visualFor(event.type, cs);

    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, color: color, size: 20),
      ),
      title: Text(
        event.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5),
      ),
      subtitle: Text(
        event.subtitle,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12.5),
      ),
      trailing: event.trailingText != null
          ? Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                event.trailingText!,
                style: TextStyle(
                  color: color,
                  fontWeight: FontWeight.w700,
                  fontSize: 12.5,
                ),
              ),
            )
          : null,
    );
  }

  (IconData, Color) _visualFor(ActivityEventType type, ColorScheme cs) {
    return switch (type) {
      ActivityEventType.financeExpense => (LucideIcons.arrow_up, cs.error),
      ActivityEventType.financeIncome => (LucideIcons.arrow_down, const Color(0xFF2E7D32)),
      ActivityEventType.financeTransfer => (LucideIcons.arrow_left_right, cs.tertiary),
      ActivityEventType.habitCompleted => (LucideIcons.circle_check, cs.primary),
      ActivityEventType.taskCompleted => (LucideIcons.circle_check_big, const Color(0xFF1565C0)),
      ActivityEventType.focusCompleted => (LucideIcons.timer, const Color(0xFF6A1B9A)),
      ActivityEventType.calendarEvent => (LucideIcons.calendar, const Color(0xFFE65100)),
      ActivityEventType.journalCreated => (LucideIcons.book_open, cs.secondary),
    };
  }
}
