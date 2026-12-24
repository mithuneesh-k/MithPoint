import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/calendar/data/calendar_repository.dart';
import '../../features/finance/data/finance_repository.dart';
import '../../features/focus/data/focus_repository.dart';
import '../../features/focus/data/focus_timer_controller.dart';
import '../../features/habits/data/category_repository.dart';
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

final categoryRepositoryProvider = Provider<CategoryRepository>((ref) {
  return CategoryRepository(ref.watch(appDatabaseProvider));
});

final journalRepositoryProvider = Provider<JournalRepository>((ref) {
  return JournalRepository(
    db: ref.watch(appDatabaseProvider),
    activityRepo: ref.watch(activityRepositoryProvider),
  );
});

final focusRepositoryProvider = Provider<FocusRepository>((ref) {
  return FocusRepository(
    db: ref.watch(appDatabaseProvider),
    activityRepo: ref.watch(activityRepositoryProvider),
  );
});

final calendarRepositoryProvider = Provider<CalendarRepository>((ref) {
  return CalendarRepository(
    db: ref.watch(appDatabaseProvider),
    activityRepo: ref.watch(activityRepositoryProvider),
    prefs: ref.watch(preferencesServiceProvider),
  );
});

final lifestyleRepositoryProvider = Provider<LifestyleRepository>((ref) {
  return LifestyleRepository(ref.watch(appDatabaseProvider));
});

final learningRepositoryProvider = Provider<LearningRepository>((ref) {
  return LearningRepository(ref.watch(appDatabaseProvider));
});

final peopleRepositoryProvider = Provider<PeopleRepository>((ref) {
  return PeopleRepository(ref.watch(appDatabaseProvider));
});

final focusTimerProvider =
    StateNotifierProvider<FocusTimerController, FocusTimerState>((ref) {
  return FocusTimerController(
    repo: ref.watch(focusRepositoryProvider),
    prefs: ref.watch(sharedPreferencesProvider),
  );
});

final calendarSyncStatusProvider = StateProvider<CalendarSyncStatus>((ref) {
  return const CalendarSyncStatus(isSignedIn: false);
});
