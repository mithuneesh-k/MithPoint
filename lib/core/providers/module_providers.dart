import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/timezone_service.dart';

import '../../features/areas/presentation/life_areas_screen.dart';
import '../../features/calendar/data/calendar_repository.dart';
import '../../features/calendar/presentation/calendar_screen.dart';
import '../../features/finance/data/finance_repository.dart';
import '../../features/finance/presentation/finance_screen.dart';
import '../../features/focus/data/focus_repository.dart';
import '../../features/focus/data/focus_timer_controller.dart';
import '../../features/focus/presentation/focus_screen.dart';
import '../../features/goals/presentation/goals_reviews_screen.dart';
import '../../features/graph/presentation/mith_graph_screen.dart';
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
    prefs: ref.watch(sharedPreferencesProvider),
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
  final syncSvc = ref.watch(mithDbSyncServiceProvider);
  return FocusRepository(
    db: ref.watch(appDatabaseProvider),
    activityRepo: ref.watch(activityRepositoryProvider),
    onImmediateSync: syncSvc.triggerImmediateSync,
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
  return PeopleRepository(
    ref.watch(appDatabaseProvider),
    prefs: ref.watch(preferencesServiceProvider),
    syncSvc: ref.watch(mithDbSyncServiceProvider),
  );
});

final googleTasksRepositoryProvider = Provider<GoogleTasksRepository>((ref) {
  return GoogleTasksRepository(
    db: ref.watch(appDatabaseProvider),
    activityRepo: ref.watch(activityRepositoryProvider),
  );
});

final knowledgeRepositoryProvider = Provider<KnowledgeRepository>((ref) {
  final syncSvc = ref.watch(mithDbSyncServiceProvider);
  return KnowledgeRepository(
    ref.watch(appDatabaseProvider),
    onImmediateSync: syncSvc.triggerImmediateSync,
  );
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
    icon: LucideIcons.house,
    selectedIcon: LucideIcons.house,
    routeKey: 'home',
    builder: (_) => HomeScreen(onNavigateTab: (_) {}),
  ));
  reg.registerModule(MithModuleDefinition(
    id: 'finance',
    name: 'Finance',
    description: 'Accounts, transactions, budgets & lending',
    icon: LucideIcons.indian_rupee,
    selectedIcon: LucideIcons.indian_rupee,
    routeKey: 'finance',
    supportsQuickCapture: true,
    builder: (_) => const FinanceScreen(),
  ));
  reg.registerModule(MithModuleDefinition(
    id: 'habits',
    name: 'Habits',
    description: 'Daily/weekly habits, streaks & water',
    icon: LucideIcons.flame,
    selectedIcon: LucideIcons.flame,
    routeKey: 'habits',
    supportsQuickCapture: true,
    builder: (_) => const HabitsScreen(),
  ));
  reg.registerModule(MithModuleDefinition(
    id: 'journal',
    name: 'Journal',
    description: 'Daily reflection, mood, sleep & attachments',
    icon: LucideIcons.file_text,
    selectedIcon: LucideIcons.file_text,
    routeKey: 'journal',
    supportsQuickCapture: true,
    builder: (_) => const JournalScreen(),
  ));
  reg.registerModule(MithModuleDefinition(
    id: 'people',
    name: 'People',
    description: 'Personal CRM, relationships & timelines',
    icon: LucideIcons.users,
    selectedIcon: LucideIcons.users,
    routeKey: 'people',
    supportsQuickCapture: true,
    builder: (_) => const PeopleScreen(),
  ));
  reg.registerModule(MithModuleDefinition(
    id: 'calendar',
    name: 'Calendar',
    description: 'Spending tracking & habit streak calendars',
    icon: LucideIcons.calendar,
    selectedIcon: LucideIcons.calendar,
    routeKey: 'calendar',
    builder: (_) => const CalendarScreen(),
  ));
  reg.registerModule(MithModuleDefinition(
    id: 'insights',
    name: 'Insights',
    description: 'Cross-module trends & reports',
    icon: LucideIcons.chart_spline,
    selectedIcon: LucideIcons.chart_spline,
    routeKey: 'insights',
    builder: (_) => const ReportsScreen(),
  ));
  reg.registerModule(MithModuleDefinition(
    id: 'knowledge',
    name: 'Knowledge',
    description: 'Daily learning tracker & permanent notes',
    icon: LucideIcons.book_open,
    selectedIcon: LucideIcons.book_open,
    routeKey: 'knowledge',
    supportsQuickCapture: true,
    builder: (_) => const KnowledgeScreen(),
  ));
  reg.registerModule(MithModuleDefinition(
    id: 'library',
    name: 'Library',
    description: 'Books, videos, courses, docs & collections',
    icon: LucideIcons.library,
    selectedIcon: LucideIcons.library,
    routeKey: 'library',
    supportsQuickCapture: true,
    builder: (_) => const LibraryScreen(),
  ));
  reg.registerModule(MithModuleDefinition(
    id: 'focus',
    name: 'Focus & Zen',
    description: 'Pomodoro, countdown, stopwatch, Zen meditation & mindful breathing',
    icon: LucideIcons.clock,
    selectedIcon: LucideIcons.clock,
    routeKey: 'focus',
    builder: (_) => const FocusScreen(),
  ));
  reg.registerModule(MithModuleDefinition(
    id: 'mithnicle',
    name: 'MithNicle',
    description: 'The Recorded Past: Life Versions, Happiness Rewards, Health & Reviews',
    icon: LucideIcons.clock,
    selectedIcon: LucideIcons.clock,
    routeKey: 'mithnicle',
    builder: (_) => const MithNicleScreen(),
  ));
  reg.registerModule(MithModuleDefinition(
    id: 'mithquest',
    name: 'MithQuest',
    description: 'The Future: Goals, Commitments, Jars, Weight Plans, Passions & Dreams',
    icon: LucideIcons.compass,
    selectedIcon: LucideIcons.compass,
    routeKey: 'mithquest',
    builder: (_) => const MithQuestScreen(),
  ));
  reg.registerModule(MithModuleDefinition(
    id: 'mithgraph',
    name: 'Lifedots',
    description: 'Interconnected knowledge islands & goal hierarchy',
    icon: LucideIcons.git_branch,
    selectedIcon: LucideIcons.git_branch,
    routeKey: 'mithgraph',
    builder: (_) => const MithGraphScreen(),
  ));
  // 5-Pillar Life Area Modules (replacing standalone Health & Fitness)
  reg.registerModule(MithModuleDefinition(
    id: 'area_body',
    name: 'Body',
    description: 'Health, Sleep, Water Intake, Workouts & Nutrition',
    icon: LucideIcons.activity,
    selectedIcon: LucideIcons.activity,
    routeKey: 'area_body',
    builder: (_) => const LifeAreaDetailScreen(initialPillar: 'Body'),
  ));
  reg.registerModule(MithModuleDefinition(
    id: 'area_mind',
    name: 'Mind',
    description: 'Knowledge, Library Needles, Focus & Reflections',
    icon: LucideIcons.brain,
    selectedIcon: LucideIcons.brain,
    routeKey: 'area_mind',
    builder: (_) => const LifeAreaDetailScreen(initialPillar: 'Mind'),
  ));
  reg.registerModule(MithModuleDefinition(
    id: 'area_career',
    name: 'Career',
    description: 'Projects, Career MithQuest, Deep Work & Skills',
    icon: LucideIcons.briefcase,
    selectedIcon: LucideIcons.briefcase,
    routeKey: 'area_career',
    builder: (_) => const LifeAreaDetailScreen(initialPillar: 'Career'),
  ));
  reg.registerModule(MithModuleDefinition(
    id: 'area_heart',
    name: 'Heart',
    description: 'People, Relationships, Follow-ups & Service',
    icon: LucideIcons.heart,
    selectedIcon: LucideIcons.heart,
    routeKey: 'area_heart',
    builder: (_) => const LifeAreaDetailScreen(initialPillar: 'Heart'),
  ));
  reg.registerModule(MithModuleDefinition(
    id: 'area_life',
    name: 'Life',
    description: 'Journal, Finance, Travel & Everyday Life',
    icon: LucideIcons.compass,
    selectedIcon: LucideIcons.compass,
    routeKey: 'area_life',
    builder: (_) => const LifeAreaDetailScreen(initialPillar: 'Life'),
  ));
  return reg;
});

final focusTimerProvider =
    StateNotifierProvider<FocusTimerController, FocusTimerState>((ref) {
  final habitsRepo = ref.watch(habitsRepositoryProvider);
  return FocusTimerController(
    repo: ref.watch(focusRepositoryProvider),
    prefs: ref.watch(sharedPreferencesProvider),
    onCompleteHabit: (habitId) async {
      final todayKey = TimezoneService.instance.todayKey();
      final stats = await habitsRepo.watchHabitsWithStats(todayKey).first;
      final match = stats.where((s) => s.habit.id == habitId).firstOrNull;
      if (match != null && !match.completedToday) {
        await habitsRepo.toggleHabitCompletion(
          habitId: habitId,
          dateKey: todayKey,
        );
      }
    },
  );
});

final calendarSyncStatusProvider = StateProvider<CalendarSyncStatus>((ref) {
  return const CalendarSyncStatus(isSignedIn: false);
});
