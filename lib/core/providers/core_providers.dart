import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../database/app_database.dart';
import '../events/activity_repository.dart';
import '../services/backup_service.dart';
import '../services/mithdb_sync_service.dart';
import '../services/preferences_service.dart';
import '../services/security_service.dart';
import '../services/timezone_service.dart';

final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError('SharedPreferences must be overridden in main()');
});

final preferencesServiceProvider = Provider<PreferencesService>((ref) {
  return PreferencesService(ref.watch(sharedPreferencesProvider));
});

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

final activityRepositoryProvider = Provider<ActivityRepository>((ref) {
  return ActivityRepository(ref.watch(appDatabaseProvider));
});

final securityServiceProvider = Provider<SecurityService>((ref) {
  return SecurityService();
});

final backupServiceProvider = Provider<BackupService>((ref) {
  return BackupService(
    db: ref.watch(appDatabaseProvider),
    prefs: ref.watch(preferencesServiceProvider),
  );
});

final mithDbSyncServiceProvider = Provider<MithDbSyncService>((ref) {
  final db = ref.watch(appDatabaseProvider);
  final svc = MithDbSyncService(
    db: db,
    prefs: ref.watch(sharedPreferencesProvider),
  );
  db.onLocalWrite = svc.scheduleSync;
  return svc;
});

final selectedDateKeyProvider = StateProvider<String>((ref) {
  return TimezoneService.instance.todayKey();
});

final themeModeProvider = StateProvider<ThemeMode>((ref) {
  return ref.watch(preferencesServiceProvider).themeMode;
});

final useDynamicColorProvider = StateProvider<bool>((ref) {
  return ref.watch(preferencesServiceProvider).useDynamicColor;
});

final seedColorProvider = StateProvider<int>((ref) {
  return ref.watch(preferencesServiceProvider).seedColorValue;
});

final timezoneProvider = StateProvider<String>((ref) {
  return ref.watch(preferencesServiceProvider).timezone;
});

final disabledJournalModulesProvider = StateProvider<Set<String>>((ref) {
  return ref.watch(preferencesServiceProvider).disabledJournalModules;
});

final homeSectionsProvider = StateProvider<List<String>>((ref) {
  return ref.watch(preferencesServiceProvider).homeSections;
});

final amoledDarkProvider = StateProvider<bool>((ref) {
  return ref.watch(preferencesServiceProvider).amoledDark;
});

final cardRadiusProvider = StateProvider<double>((ref) {
  return ref.watch(preferencesServiceProvider).cardRadius;
});

final compactDensityProvider = StateProvider<bool>((ref) {
  return ref.watch(preferencesServiceProvider).compactDensity;
});

final currencySymbolProvider = StateProvider<String>((ref) {
  return ref.watch(preferencesServiceProvider).currencySymbol;
});

final weekStartDayProvider = StateProvider<int>((ref) {
  return ref.watch(preferencesServiceProvider).weekStartDay;
});

final navBarFloatingProvider = StateProvider<bool>((ref) {
  return ref.watch(preferencesServiceProvider).navBarFloating;
});

final navLabelModeProvider = StateProvider<String>((ref) {
  return ref.watch(preferencesServiceProvider).navLabelMode;
});

final navTabOrderProvider = StateProvider<List<String>>((ref) {
  return ref.watch(preferencesServiceProvider).navTabOrder;
});

final journalFabVisibleProvider = StateProvider<bool>((ref) {
  return ref.watch(preferencesServiceProvider).journalFabVisible;
});

final habitViewModeProvider = StateProvider<String>((ref) {
  return ref.watch(preferencesServiceProvider).habitViewMode;
});

final hiddenCalendarIdsProvider = StateProvider<Set<String>>((ref) {
  return ref.watch(preferencesServiceProvider).hiddenCalendarIds;
});

final calendarSourcesProvider =
    StateProvider<List<Map<String, String>>>((ref) {
  return ref.watch(preferencesServiceProvider).calendarSources;
});

final topBarShortcutsProvider = StateProvider<List<String>>((ref) {
  return ref.watch(preferencesServiceProvider).topBarShortcuts;
});

final disabledModuleIdsProvider = StateProvider<Set<String>>((ref) {
  return ref.watch(preferencesServiceProvider).disabledModuleIds;
});

final customModuleLabelsProvider = StateProvider<Map<String, String>>((ref) {
  return ref.watch(preferencesServiceProvider).customModuleLabels;
});

final defaultLandingModuleProvider = StateProvider<String>((ref) {
  return ref.watch(preferencesServiceProvider).defaultLandingModule;
});
