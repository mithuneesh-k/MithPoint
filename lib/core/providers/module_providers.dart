import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/calendar/data/calendar_repository.dart';
import '../../features/calendar/presentation/calendar_screen.dart';
import '../../features/finance/data/finance_repository.dart';
import '../../features/finance/presentation/finance_screen.dart';
import '../../features/fitness_stub/fitness_module.dart';
import '../../features/focus/data/focus_repository.dart';
import '../../features/focus/data/focus_timer_controller.dart';
import '../../features/focus/presentation/focus_screen.dart';
import '../../features/goals/presentation/goals_reviews_screen.dart';
import '../../features/habits/data/category_repository.dart';
import '../../features/habits/data/habits_repository.dart';
import '../../features/habits/presentation/habits_screen.dart';
import '../../features/home/presentation/home_screen.dart';
import '../../features/journal/data/journal_repository.dart';
import '../../features/journal/presentation/journal_screen.dart';
import '../../features/knowledge/data/knowledge_repository.dart';
import '../../features/knowledge/presentation/knowledge_screen.dart';
import '../../features/learnings/data/learning_repository.dart';
import '../../features/library/data/library_repository.dart';
import '../../features/library/presentation/library_screen.dart';
import '../../features/lifestyle/data/lifestyle_repository.dart';
import '../../features/people/data/people_repository.dart';
import '../../features/people/presentation/people_screen.dart';
import '../../features/reports/presentation/reports_screen.dart';
import '../../features/tasks/data/google_tasks_repository.dart';
import '../../features/tasks/presentation/tasks_screen.dart';
import '../registry/module_registry.dart';
import 'core_providers.dart';

final financeRepositoryProvider = Provider<FinanceRepository>((ref) {
  final syncSvc = ref.watch(mithDbSyncServiceProvider);
  return FinanceRepository(
    db: ref.watch(appDatabaseProvider),
    activityRepo: ref.watch(activityRepositoryProvider),
    onImmediateSync: syncSvc.triggerImmediateSync,
  );
});

final habitsRepositoryProvider = Provider<HabitsRepository>((ref) {
  final syncSvc = ref.watch(mithDbSyncServiceProvider);
  return HabitsRepository(
    db: ref.watch(appDatabaseProvider),
    activityRepo: ref.watch(activityRepositoryProvider),
    onImmediateSync: syncSvc.triggerImmediateSync,
  );
});

final categoryRepositoryProvider = Provider<CategoryRepository>((ref) {
  final syncSvc = ref.watch(mithDbSyncServiceProvider);
  return CategoryRepository(
    ref.watch(appDatabaseProvider),
    onImmediateSync: syncSvc.triggerImmediateSync,
  );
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

final googleTasksRepositoryProvider = Provider<GoogleTasksRepository>((ref) {
  return GoogleTasksRepository(
    db: ref.watch(appDatabaseProvider),
    activityRepo: ref.watch(activityRepositoryProvider),
  );
});

final knowledgeRepositoryProvider = Provider<KnowledgeRepository>((ref) {
  return KnowledgeRepository(ref.watch(appDatabaseProvider));
});

final libraryRepositoryProvider = Provider<LibraryRepository>((ref) {
  return LibraryRepository(ref.watch(appDatabaseProvider));
});

final moduleRegistryProvider = Provider<MithModuleRegistry>((ref) {
  final reg = MithModuleRegistry();
  reg.registerModule(MithModuleDefinition(
    id: 'home',
    name: 'Home',
    description: 'Personal overview dashboard',
    icon: Icons.home_outlined,
    selectedIcon: Icons.home_rounded,
    routeKey: 'home',
    builder: (_) => HomeScreen(onNavigateTab: (_) {}),
  ));
  reg.registerModule(MithModuleDefinition(
    id: 'finance',
    name: 'Finance',
    description: 'Accounts, transactions, budgets & loans',
    icon: Icons.account_balance_wallet_outlined,
    selectedIcon: Icons.account_balance_wallet_rounded,
    routeKey: 'finance',
    supportsQuickCapture: true,
    builder: (_) => const FinanceScreen(),
  ));
  reg.registerModule(MithModuleDefinition(
    id: 'habits',
    name: 'Habits',
    description: 'Daily/weekly habits, streaks & water',
    icon: Icons.check_circle_outline_rounded,
    selectedIcon: Icons.check_circle_rounded,
    routeKey: 'habits',
    supportsQuickCapture: true,
    builder: (_) => const HabitsScreen(),
  ));
  reg.registerModule(MithModuleDefinition(
    id: 'journal',
    name: 'Journal',
    description: 'Daily reflection, mood, sleep & attachments',
    icon: Icons.menu_book_outlined,
    selectedIcon: Icons.menu_book_rounded,
    routeKey: 'journal',
    supportsQuickCapture: true,
    builder: (_) => const JournalScreen(),
  ));
  reg.registerModule(MithModuleDefinition(
    id: 'people',
    name: 'People',
    description: 'Personal CRM, relationships & timelines',
    icon: Icons.people_outline_rounded,
    selectedIcon: Icons.people_rounded,
    routeKey: 'people',
    supportsQuickCapture: true,
    builder: (_) => const PeopleScreen(),
  ));
  reg.registerModule(MithModuleDefinition(
    id: 'calendar',
    name: 'Calendar',
    description: 'Spending tracking & habit streak calendars',
    icon: Icons.calendar_month_outlined,
    selectedIcon: Icons.calendar_month_rounded,
    routeKey: 'calendar',
    builder: (_) => const CalendarScreen(),
  ));
  reg.registerModule(MithModuleDefinition(
    id: 'insights',
    name: 'Insights',
    description: 'Cross-module trends & reports',
    icon: Icons.insights_outlined,
    selectedIcon: Icons.insights_rounded,
    routeKey: 'insights',
    builder: (_) => const ReportsScreen(),
  ));
  reg.registerModule(MithModuleDefinition(
    id: 'knowledge',
    name: 'Knowledge',
    description: 'Daily learning tracker & permanent notes',
    icon: Icons.auto_stories_outlined,
    selectedIcon: Icons.auto_stories_rounded,
    routeKey: 'knowledge',
    supportsQuickCapture: true,
    builder: (_) => const KnowledgeScreen(),
  ));
  reg.registerModule(MithModuleDefinition(
    id: 'library',
    name: 'Library',
    description: 'Books, videos, courses, docs & collections',
    icon: Icons.library_books_outlined,
    selectedIcon: Icons.library_books_rounded,
    routeKey: 'library',
    supportsQuickCapture: true,
    builder: (_) => const LibraryScreen(),
  ));
  reg.registerModule(MithModuleDefinition(
    id: 'focus',
    name: 'Focus Timer',
    description: 'Pomodoro, countdown, stopwatch & daily logs',
    icon: Icons.timer_outlined,
    selectedIcon: Icons.timer_rounded,
    routeKey: 'focus',
    builder: (_) => const FocusScreen(),
  ));
  reg.registerModule(MithModuleDefinition(
    id: 'goals',
    name: 'MithQuest & MithNicle',
    description: 'MithQuest (Future Goals) & MithNicle (Life Line & Reviews)',
    icon: Icons.explore_outlined,
    selectedIcon: Icons.explore_rounded,
    routeKey: 'goals',
    builder: (_) => const GoalsReviewsScreen(),
  ));
  // Phase 7 extension validation module (no core AppShell/HomeScreen rewrite needed)
  registerFitnessExtensionModule(reg);
  return reg;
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
