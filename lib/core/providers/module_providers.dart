import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/calendar/data/calendar_repository.dart';
import '../../features/finance/data/finance_repository.dart';
import '../../features/focus/data/focus_repository.dart';
import '../../features/focus/data/focus_timer_controller.dart';
import '../../features/habits/data/habits_repository.dart';
import '../../features/journal/data/journal_repository.dart';
import '../../features/learnings/data/learning_repository.dart';
import '../../features/lifestyle/data/lifestyle_repository.dart';
import '../../features/people/data/people_repository.dart';
import 'core_providers.dart';

final financeRepositoryProvider = Provider<FinanceRepository>((ref) {
  return FinanceRepository(
    db: ref.watch(appDatabaseProvider),
    activityRepo: ref.watch(activityRepositoryProvider),
  );
});

final habitsRepositoryProvider = Provider<HabitsRepository>((ref) {
  return HabitsRepository(
    db: ref.watch(appDatabaseProvider),
    activityRepo: ref.watch(activityRepositoryProvider),
  );
});

final journalRepositoryProvider = Provider<JournalRepository>((ref) {
  return JournalRepository(
    db: ref.watch(appDatabaseProvider),
    activityRepo: ref.watch(activityRepositoryProvider),
  );
});

final focusRepositoryProvider = Provider<FocusRepository>((ref) {
