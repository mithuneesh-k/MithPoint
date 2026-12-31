import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'timezone_service.dart';

class PreferencesService {
  PreferencesService(this._prefs);

  final SharedPreferences _prefs;

  static const _keyThemeMode = 'theme_mode'; // light, dark, system
  static const _keyDynamicColor = 'dynamic_color';
  static const _keySeedColor = 'seed_color';
  static const _keyTimezone = 'timezone';
  static const _keyDisabledJournalModules = 'disabled_journal_modules';
  static const _keyHomeSections = 'home_sections';
  static const _keyLastBackupAt = 'last_backup_at';
  static const _keyLastBackupStatus = 'last_backup_status';
  static const _keyAppLockEnabled = 'app_lock_enabled';
  static const _keyBiometricEnabled = 'biometric_enabled';
  static const _keyWaterServings = 'water_serving_sizes';
  static const _keyAmoledDark = 'amoled_dark';
  static const _keyCardRadius = 'card_radius';
  static const _keyCompactDensity = 'compact_density';
  static const _keyCurrencySymbol = 'currency_symbol';
  static const _keyWeekStartDay = 'week_start_day';
  static const _keyWaterReminderHours = 'water_reminder_hours';
  static const _keyNavFloating = 'nav_bar_floating';
  static const _keyNavLabelMode = 'nav_label_mode'; // always, selected, hide
  static const _keyNavTabs = 'nav_tab_order';
  static const _keyJournalFabVisible = 'journal_fab_visible';
  static const _keyLearningSources = 'learning_sources';
  static const _keyLearningSubjects = 'learning_subjects';
  static const _keyLearningBooks = 'learning_books';
  static const _keyTransactionPresets = 'transaction_presets';
  static const _keyCalendarSources = 'calendar_sources';
  static const _keyHiddenCalendarIds = 'hidden_calendar_ids';
  static const _keyTopBarShortcuts = 'top_bar_shortcuts';
  static const _keyDisabledModules = 'disabled_module_ids';
  static const _keyCustomModuleLabels = 'custom_module_labels';
  static const _keyDefaultLandingModule = 'default_landing_module';
  static const _keyDefaultCalendarView = 'default_calendar_view';
  static const _keyGoogleSyncEnabled = 'google_sync_enabled';
  static const _keyCalendarSyncMode = 'calendar_sync_mode'; // two_way, pull_only, push_only, off
  static const _keyContactsSyncMode = 'contacts_sync_mode';
  static const _keyTasksSyncMode = 'tasks_sync_mode';
  static const _keyGoogleTaskLists = 'google_task_lists';
  static const _keySelectedTaskListId = 'selected_task_list_id';
  static const _keySuppressedGoogleContacts = 'suppressed_google_resource_names';
  static const _keyDismissedContactMergePairs = 'dismissed_contact_merge_pairs';

  static const List<String> defaultLearningSources = [
    'College',
    'YouTube',
    'Book',
    'From Person',
    'General',
  ];

  static const List<String> defaultLearningSubjects = [
    'DSA',
    'Operating Systems',
    'DBMS',
    'Computer Networks',
    'Mathematics',
    'Software Engineering',
  ];

  static const List<String> defaultNavTabs = [
    'home',
    'finance',
    'habits',
  ];

  bool get navBarFloating => _prefs.getBool(_keyNavFloating) ?? true;
  Future<void> setNavBarFloating(bool v) => _prefs.setBool(_keyNavFloating, v);

  String get navLabelMode => _prefs.getString(_keyNavLabelMode) ?? 'always';
  Future<void> setNavLabelMode(String mode) =>
      _prefs.setString(_keyNavLabelMode, mode);

  List<String> get navTabOrder {
    final list = _prefs.getStringList(_keyNavTabs);
    if (list == null || list.length < 2) return defaultNavTabs;
    return list;
  }

  Future<void> setNavTabOrder(List<String> tabs) async {
    await _prefs.setStringList(_keyNavTabs, tabs);
  }
  static const _keyHabitViewMode = 'habit_view_mode'; // cards, loop, jotsy

  String get habitViewMode => _prefs.getString(_keyHabitViewMode) ?? 'cards';
  Future<void> setHabitViewMode(String mode) =>
      _prefs.setString(_keyHabitViewMode, mode);

  List<int> get waterReminderHours {
    final raw = _prefs.getStringList(_keyWaterReminderHours);
    if (raw == null) return const [];
    return raw.map(int.tryParse).whereType<int>().toList()..sort();
  }

  Future<void> setWaterReminderHours(List<int> hours) async {
    final clean = hours.where((h) => h >= 0 && h <= 23).toSet().toList()..sort();
    await _prefs.setStringList(
      _keyWaterReminderHours,
      clean.map((e) => e.toString()).toList(),
    );
  }

  static const List<int> defaultWaterServings = [250, 500, 750];

  List<int> get waterServingSizes {
    final raw = _prefs.getStringList(_keyWaterServings);
    if (raw == null || raw.isEmpty) return defaultWaterServings;
    final parsed = raw.map(int.tryParse).whereType<int>().where((v) => v > 0).toList();
    return parsed.isEmpty ? defaultWaterServings : parsed;
  }

  Future<void> setWaterServingSizes(List<int> sizes) async {
    final clean = sizes.where((v) => v > 0).toSet().toList()..sort();
    await _prefs.setStringList(
      _keyWaterServings,
      (clean.isEmpty ? defaultWaterServings : clean)
          .map((e) => e.toString())
          .toList(),
    );
  }

  ThemeMode get themeMode {
    final val = _prefs.getString(_keyThemeMode) ?? 'system';
    return switch (val) {
      'dark' => ThemeMode.dark,
      'light' => ThemeMode.light,
      _ => ThemeMode.system,
    };
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    final val = switch (mode) {
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
      ThemeMode.light => 'light',
    };
    await _prefs.setString(_keyThemeMode, val);
  }

  bool get useDynamicColor => false;
  Future<void> setUseDynamicColor(bool value) =>
      _prefs.setBool(_keyDynamicColor, value);

  int get seedColorValue => _prefs.getInt(_keySeedColor) ?? 0xFF1565C0;
  Future<void> setSeedColorValue(int value) =>
      _prefs.setInt(_keySeedColor, value);

  String get timezone =>
      _prefs.getString(_keyTimezone) ?? TimezoneService.defaultTimezone;
  Future<void> setTimezone(String tzName) async {
    await _prefs.setString(_keyTimezone, tzName);
    TimezoneService.instance.setTimezone(tzName);
  }

  /// Source modules disabled from automatic journal activity collection.
  /// Valid module keys: 'finance', 'habits', 'tasks', 'focus', 'calendar'
  Set<String> get disabledJournalModules {
    final list = _prefs.getStringList(_keyDisabledJournalModules) ?? const [];
    return list.toSet();
  }

  Future<void> setJournalModuleEnabled(String module, bool enabled) async {
    final current = disabledJournalModules;
    if (enabled) {
      current.remove(module);
    } else {
      current.add(module);
    }
    await _prefs.setStringList(_keyDisabledJournalModules, current.toList());
  }

  static const List<String> defaultHomeSections = [
    'spending',
    'habits',
    'focus',
    'calendar',
    'journal',
    'timeline',
  ];

  List<String> get homeSections {
    return _prefs.getStringList(_keyHomeSections) ?? defaultHomeSections;
  }

  Future<void> setHomeSections(List<String> sections) =>
      _prefs.setStringList(_keyHomeSections, sections);

  String? get lastBackupAt => _prefs.getString(_keyLastBackupAt);
  String? get lastBackupStatus => _prefs.getString(_keyLastBackupStatus);

  Future<void> recordBackupStatus(String status) async {
    await _prefs.setString(
      _keyLastBackupAt,
      DateTime.now().toUtc().toIso8601String(),
    );
    await _prefs.setString(_keyLastBackupStatus, status);
  }

  bool get appLockEnabled => _prefs.getBool(_keyAppLockEnabled) ?? true;
  Future<void> setAppLockEnabled(bool v) =>
      _prefs.setBool(_keyAppLockEnabled, v);

  bool get biometricEnabled => _prefs.getBool(_keyBiometricEnabled) ?? false;
  Future<void> setBiometricEnabled(bool v) =>
      _prefs.setBool(_keyBiometricEnabled, v);

  bool get amoledDark => _prefs.getBool(_keyAmoledDark) ?? false;
  Future<void> setAmoledDark(bool v) => _prefs.setBool(_keyAmoledDark, v);

  double get cardRadius => _prefs.getDouble(_keyCardRadius) ?? 22.0;
  Future<void> setCardRadius(double v) => _prefs.setDouble(_keyCardRadius, v);

  bool get compactDensity => _prefs.getBool(_keyCompactDensity) ?? false;
  Future<void> setCompactDensity(bool v) =>
      _prefs.setBool(_keyCompactDensity, v);

  String get currencySymbol => _prefs.getString(_keyCurrencySymbol) ?? '₹';
  Future<void> setCurrencySymbol(String s) =>
      _prefs.setString(_keyCurrencySymbol, s);

  int get weekStartDay => _prefs.getInt(_keyWeekStartDay) ?? 1;
  Future<void> setWeekStartDay(int day) => _prefs.setInt(_keyWeekStartDay, day);

  bool get journalFabVisible => _prefs.getBool(_keyJournalFabVisible) ?? true;
  Future<void> setJournalFabVisible(bool v) =>
      _prefs.setBool(_keyJournalFabVisible, v);

  List<String> get learningSources {
    final raw = _prefs.getStringList(_keyLearningSources);
    if (raw == null || raw.isEmpty) return defaultLearningSources;
    return raw;
  }

  Future<void> setLearningSources(List<String> sources) async {
    final clean = sources
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toSet()
        .toList();
    await _prefs.setStringList(
      _keyLearningSources,
      clean.isEmpty ? defaultLearningSources : clean,
    );
  }

  Future<void> addLearningSource(String source) async {
    final trimmed = source.trim();
    if (trimmed.isEmpty) return;
    final current = List<String>.from(learningSources);
    if (!current.any((s) => s.toLowerCase() == trimmed.toLowerCase())) {
      current.add(trimmed);
      await setLearningSources(current);
    }
  }

  List<String> get learningSubjects {
    final raw = _prefs.getStringList(_keyLearningSubjects);
    if (raw == null || raw.isEmpty) return defaultLearningSubjects;
    return raw;
  }

  Future<void> setLearningSubjects(List<String> subjects) async {
    final clean = subjects
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toSet()
        .toList();
    await _prefs.setStringList(
      _keyLearningSubjects,
      clean.isEmpty ? defaultLearningSubjects : clean,
    );
  }

  Future<void> addLearningSubject(String subject) async {
    final trimmed = subject.trim();
    if (trimmed.isEmpty) return;
    final current = List<String>.from(learningSubjects);
    if (!current.any((s) => s.toLowerCase() == trimmed.toLowerCase())) {
      current.add(trimmed);
      await setLearningSubjects(current);
    }
  }

  List<String> get learningBooks {
    return _prefs.getStringList(_keyLearningBooks) ?? const [];
  }

  Future<void> addLearningBook(String book) async {
    final trimmed = book.trim();
    if (trimmed.isEmpty) return;
    final current = List<String>.from(learningBooks);
    if (!current.any((b) => b.toLowerCase() == trimmed.toLowerCase())) {
      current.insert(0, trimmed);
      await setLearningBooks(current);
    }
  }

  Future<void> setLearningBooks(List<String> books) async {
    final clean = books
        .map((b) => b.trim())
        .where((b) => b.isNotEmpty)
        .toSet()
        .toList();
    await _prefs.setStringList(_keyLearningBooks, clean);
  }

  List<Map<String, dynamic>> get transactionPresets {
    final raw = _prefs.getStringList(_keyTransactionPresets);
    if (raw == null) return const [];
    final out = <Map<String, dynamic>>[];
    for (final s in raw) {
      try {
        final decoded = jsonDecode(s);
        if (decoded is Map<String, dynamic>) out.add(decoded);
      } catch (_) {}
    }
    return out;
  }

  Future<void> saveTransactionPreset(Map<String, dynamic> preset) async {
    final list = List<Map<String, dynamic>>.from(transactionPresets);
    final id = preset['id'] as String? ?? '';
    list.removeWhere((p) => p['id'] == id);
    list.insert(0, preset);
    await _prefs.setStringList(
      _keyTransactionPresets,
      list.map(jsonEncode).toList(),
    );
  }

  Future<void> deleteTransactionPreset(String id) async {
    final list = List<Map<String, dynamic>>.from(transactionPresets)
      ..removeWhere((p) => p['id'] == id);
    await _prefs.setStringList(
      _keyTransactionPresets,
      list.map(jsonEncode).toList(),
    );
  }

  List<Map<String, String>> get calendarSources {
    final raw = _prefs.getStringList(_keyCalendarSources);
    if (raw == null) return const [];
    final out = <Map<String, String>>[];
    for (final s in raw) {
      try {
        final m = jsonDecode(s);
        if (m is Map) {
          out.add({
            'id': m['id']?.toString() ?? '',
            'summary': m['summary']?.toString() ?? 'Calendar',
            'colorHex': m['colorHex']?.toString() ?? '#1565C0',
          });
        }
      } catch (_) {}
    }
    return out;
  }

  Future<void> setCalendarSources(List<Map<String, String>> sources) async {
    await _prefs.setStringList(
      _keyCalendarSources,
      sources.map(jsonEncode).toList(),
    );
  }

  Set<String> get hiddenCalendarIds =>
      (_prefs.getStringList(_keyHiddenCalendarIds) ?? const []).toSet();

  Future<void> setHiddenCalendarIds(Set<String> ids) async {
    await _prefs.setStringList(_keyHiddenCalendarIds, ids.toList());
  }

  static const List<String> defaultTopBarShortcuts = [
    'search',
    'quick_capture',
    'people',
    'calendar',
    'ai',
  ];

  List<String> get topBarShortcuts {
    return _prefs.getStringList(_keyTopBarShortcuts) ?? defaultTopBarShortcuts;
  }

  Future<void> setTopBarShortcuts(List<String> ids) async {
    await _prefs.setStringList(_keyTopBarShortcuts, ids);
  }

  Set<String> get disabledModuleIds {
    final stored = _prefs.getStringList(_keyDisabledModules);
    if (stored == null) return const <String>{};
    // Migrate legacy installs where only the Phase-7 fitness slot was disabled by default.
    if (stored.length == 1 && stored.first == 'fitness') {
      return const <String>{};
    }
    return stored.toSet();
  }

  Future<void> setDisabledModuleIds(Set<String> ids) async {
    await _prefs.setStringList(_keyDisabledModules, ids.toList());
  }

  Map<String, String> get customModuleLabels {
    final raw = _prefs.getString(_keyCustomModuleLabels);
    if (raw == null || raw.isEmpty) return const {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return decoded.map((k, v) => MapEntry(k.toString(), v.toString()));
      }
    } catch (_) {}
    return const {};
  }

  Future<void> setCustomModuleLabels(Map<String, String> labels) async {
    await _prefs.setString(_keyCustomModuleLabels, jsonEncode(labels));
  }

  String get defaultLandingModule =>
      _prefs.getString(_keyDefaultLandingModule) ?? 'home';

  Future<void> setDefaultLandingModule(String moduleId) async {
    await _prefs.setString(_keyDefaultLandingModule, moduleId);
  }

  String get defaultCalendarView =>
      _prefs.getString(_keyDefaultCalendarView) ?? 'month';

  Future<void> setDefaultCalendarView(String view) async {
    await _prefs.setString(_keyDefaultCalendarView, view);
  }

  bool get googleSyncEnabled => _prefs.getBool(_keyGoogleSyncEnabled) ?? true;

  Future<void> setGoogleSyncEnabled(bool v) async {
    await _prefs.setBool(_keyGoogleSyncEnabled, v);
  }

  String get calendarSyncMode =>
      _prefs.getString(_keyCalendarSyncMode) ?? 'two_way';

  Future<void> setCalendarSyncMode(String mode) async {
    await _prefs.setString(_keyCalendarSyncMode, mode);
  }

  String get contactsSyncMode =>
      _prefs.getString(_keyContactsSyncMode) ?? 'pull_only';

  Future<void> setContactsSyncMode(String mode) async {
    await _prefs.setString(_keyContactsSyncMode, mode);
  }

  String get tasksSyncMode => _prefs.getString(_keyTasksSyncMode) ?? 'two_way';

  Future<void> setTasksSyncMode(String mode) async {
    await _prefs.setString(_keyTasksSyncMode, mode);
  }

  List<Map<String, String>> get googleTaskLists {
    final raw = _prefs.getStringList(_keyGoogleTaskLists);
    if (raw == null || raw.isEmpty) {
      return const [
        {'id': '@default', 'title': 'My Tasks'}
      ];
    }
    final out = <Map<String, String>>[];
    for (final s in raw) {
      try {
        final m = jsonDecode(s);
        if (m is Map) {
          out.add({
            'id': m['id']?.toString() ?? '@default',
            'title': m['title']?.toString() ?? 'Tasks',
          });
        }
      } catch (_) {}
    }
    return out;
  }

  Future<void> setGoogleTaskLists(List<Map<String, String>> lists) async {
    await _prefs.setStringList(
      _keyGoogleTaskLists,
      lists.map(jsonEncode).toList(),
    );
  }

  String get selectedTaskListId =>
      _prefs.getString(_keySelectedTaskListId) ?? '@default';

  Future<void> setSelectedTaskListId(String id) async {
    await _prefs.setString(_keySelectedTaskListId, id);
  }

  Set<String> get suppressedGoogleResourceNames =>
      (_prefs.getStringList(_keySuppressedGoogleContacts) ?? const []).toSet();

  Future<void> addSuppressedGoogleResourceNames(Iterable<String> names) async {
    final clean = names.map((s) => s.trim()).where((s) => s.isNotEmpty);
    if (clean.isEmpty) return;
    final next = {...suppressedGoogleResourceNames, ...clean}.toList();
    await _prefs.setStringList(_keySuppressedGoogleContacts, next);
  }

  Set<String> get dismissedContactMergePairs =>
      (_prefs.getStringList(_keyDismissedContactMergePairs) ?? const []).toSet();

  Future<void> dismissContactMergePair(String aId, String bId) async {
    final pair = [aId, bId]..sort();
    final token = '${pair[0]}::${pair[1]}';
    final next = {...dismissedContactMergePairs, token}.toList();
    await _prefs.setStringList(_keyDismissedContactMergePairs, next);
  }

  bool isContactMergePairDismissed(String aId, String bId) {
    final pair = [aId, bId]..sort();
    return dismissedContactMergePairs.contains('${pair[0]}::${pair[1]}');
  }

  static const _keyHomeLat = 'mithos_home_lat';
  static const _keyHomeLng = 'mithos_home_lng';
  static const _keyHomeLabel = 'mithos_home_label';

  double? get homeLat => _prefs.getDouble(_keyHomeLat);
  double? get homeLng => _prefs.getDouble(_keyHomeLng);
  String get homeLabel => _prefs.getString(_keyHomeLabel) ?? 'House';

  Future<void> setHomeCoordinates(double lat, double lng, {String label = 'House'}) async {
    await _prefs.setDouble(_keyHomeLat, lat);
    await _prefs.setDouble(_keyHomeLng, lng);
    await _prefs.setString(_keyHomeLabel, label);
  }

  Map<String, dynamic> exportForBackup() {
    return {
      _keyThemeMode: _prefs.getString(_keyThemeMode) ?? 'light',
      _keyDynamicColor: useDynamicColor,
      _keySeedColor: seedColorValue,
      _keyTimezone: timezone,
      _keyDisabledJournalModules: disabledJournalModules.toList(),
      _keyHomeSections: homeSections,
    };
  }

  Future<void> importFromBackup(String jsonStr) async {
    final map = jsonDecode(jsonStr) as Map<String, dynamic>;
    if (map[_keyThemeMode] is String) {
      await _prefs.setString(_keyThemeMode, map[_keyThemeMode] as String);
    }
    if (map[_keyDynamicColor] is bool) {
      await _prefs.setBool(_keyDynamicColor, map[_keyDynamicColor] as bool);
    }
    if (map[_keySeedColor] is int) {
      await _prefs.setInt(_keySeedColor, map[_keySeedColor] as int);
    }
    if (map[_keyTimezone] is String) {
      await setTimezone(map[_keyTimezone] as String);
    }
    if (map[_keyDisabledJournalModules] is List) {
      await _prefs.setStringList(
        _keyDisabledJournalModules,
        (map[_keyDisabledJournalModules] as List).cast<String>(),
      );
    }
    if (map[_keyHomeSections] is List) {
      await _prefs.setStringList(
        _keyHomeSections,
        (map[_keyHomeSections] as List).cast<String>(),
      );
    }
  }
}
