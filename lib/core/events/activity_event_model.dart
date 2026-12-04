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
