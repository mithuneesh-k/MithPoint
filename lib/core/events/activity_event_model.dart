enum ActivityEventType {
  financeExpense('FINANCE_EXPENSE', 'finance'),
  financeIncome('FINANCE_INCOME', 'finance'),
  financeTransfer('FINANCE_TRANSFER', 'finance'),
  habitCompleted('HABIT_COMPLETED', 'habits'),
  taskCompleted('TASK_COMPLETED', 'tasks'),
  focusCompleted('FOCUS_COMPLETED', 'focus'),
  calendarEvent('CALENDAR_EVENT', 'calendar'),
  journalCreated('JOURNAL_CREATED', 'journal');

  const ActivityEventType(this.code, this.sourceModule);
  final String code;
  final String sourceModule;

  static ActivityEventType fromCode(String code) {
    return ActivityEventType.values.firstWhere(
      (e) => e.code == code,
      orElse: () => ActivityEventType.journalCreated,
    );
  }
}

class HydratedActivityEvent {
  const HydratedActivityEvent({
    required this.id,
    required this.type,
    required this.occurredAt,
    required this.dateKey,
    required this.sourceModule,
    required this.referenceId,
    required this.title,
    required this.subtitle,
    this.trailingText,
    this.accentHex,
    this.isAutoCollected = true,
  });

  final String id;
  final ActivityEventType type;
  final DateTime occurredAt;
  final String dateKey;
  final String sourceModule;
  final String referenceId;
  final String title;
  final String subtitle;
  final String? trailingText;
  final String? accentHex;
  final bool isAutoCollected;
}
