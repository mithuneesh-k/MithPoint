import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mithpoint/core/database/app_database.dart';
import 'package:mithpoint/core/events/activity_repository.dart';
import 'package:mithpoint/core/providers/core_providers.dart';
import 'package:mithpoint/core/providers/module_providers.dart';
import 'package:mithpoint/core/registry/module_registry.dart';
import 'package:mithpoint/core/services/app_update_service.dart';
import 'package:mithpoint/core/services/mithdb_sync_service.dart';
import 'package:mithpoint/core/services/preferences_service.dart';
import 'package:mithpoint/core/services/security_service.dart';
import 'package:mithpoint/core/services/timezone_service.dart';
import 'package:mithpoint/core/utils/category_icons.dart';
import 'package:mithpoint/features/data_management/data/data_management_service.dart';
import 'package:mithpoint/features/export/data/export_service.dart';
import 'package:mithpoint/features/finance/data/finance_repository.dart';
import 'package:mithpoint/features/fitness_stub/fitness_module.dart';
import 'package:mithpoint/features/focus/data/focus_repository.dart';
import 'package:mithpoint/features/focus/data/focus_timer_controller.dart';
import 'package:mithpoint/features/goals/presentation/goal_mind_map_widget.dart';
import 'package:mithpoint/features/habits/data/habits_repository.dart';
import 'package:mithpoint/features/journal/data/journal_repository.dart';
import 'package:mithpoint/features/knowledge/data/knowledge_repository.dart';
import 'package:mithpoint/features/learnings/data/learning_repository.dart';
import 'package:mithpoint/features/learnings/presentation/save_learning_screen.dart';
import 'package:mithpoint/features/library/data/library_repository.dart';
import 'package:mithpoint/features/library/data/library_shelves_spec.dart';
import 'package:mithpoint/features/lifestyle/data/lifestyle_repository.dart';
import 'package:mithpoint/features/people/data/people_repository.dart';
import 'package:mithpoint/features/people/data/vcf_parser.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDatabase db;
  late ActivityRepository activityRepo;
  late FinanceRepository financeRepo;
  late HabitsRepository habitsRepo;
  late JournalRepository journalRepo;
  late FocusRepository focusRepo;
  late LifestyleRepository lifestyleRepo;
  late LearningRepository learningRepo;
  late PeopleRepository peopleRepo;

  setUp(() {
    TimezoneService.instance.initialize('Asia/Kolkata');
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase(NativeDatabase.memory());
    activityRepo = ActivityRepository(db);
    financeRepo = FinanceRepository(db: db, activityRepo: activityRepo);
    habitsRepo = HabitsRepository(db: db, activityRepo: activityRepo);
    journalRepo = JournalRepository(db: db, activityRepo: activityRepo);
    focusRepo = FocusRepository(db: db, activityRepo: activityRepo);
    lifestyleRepo = LifestyleRepository(db);
    learningRepo = LearningRepository(db);
    peopleRepo = PeopleRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  test('Habit stream updates immediately on toggle and uncheck', () async {
    const dk = '2026-12-14';
    final habitId = await habitsRepo.createHabit(name: 'Meditation');

    final emitted = <bool>[];
    final sub = habitsRepo.watchHabitsWithStats(dk).listen((stats) {
      final h = stats.where((s) => s.habit.id == habitId).firstOrNull;
      if (h != null) emitted.add(h.completedToday);
    });

    await Future.delayed(const Duration(milliseconds: 50));
    await habitsRepo.toggleHabitCompletion(habitId: habitId, dateKey: dk);
    await Future.delayed(const Duration(milliseconds: 50));
    await habitsRepo.toggleHabitCompletion(habitId: habitId, dateKey: dk);
    await Future.delayed(const Duration(milliseconds: 50));

    await sub.cancel();
    expect(emitted, containsAllInOrder([false, true, false]));
  });

  test('Finance account editing persists and delete preserves transaction history', () async {
    final accId = await financeRepo.createAccount(
      name: 'HDFC',
      accountType: 'bank',
      initialBalanceMinor: 500000,
    );

    await financeRepo.updateAccount(
      id: accId,
      name: 'HDFC Salary',
      accountType: 'savings',
      currencyCode: 'INR',
      currencySymbol: '₹',
      initialBalanceMinor: 750000,
      colorHex: '#0E6FE0',
      iconName: 'savings',
    );

    final accounts = await financeRepo.watchAccounts().first;
    final updated = accounts.firstWhere((a) => a.id == accId);
    expect(updated.name, 'HDFC Salary');
    expect(updated.accountType, 'savings');
    expect(updated.initialBalanceMinor, 750000);

    await financeRepo.addTransaction(
      accountId: accId,
      amountMinor: 10000,
      type: 'expense',
      title: 'Coffee',
      occurredAt: DateTime(2026, 12, 14, 10, 0),
    );

    final deleted = await financeRepo.deleteAccountSafely(accId);
    expect(deleted, isFalse); // Archived instead of deleted!
    final txs = await financeRepo.watchTransactions(accountId: accId).first;
    expect(txs.length, 1);
  });

  test('Pomodoro timer uses time-based calculation and supports pause/resume/custom', () async {
    final prefs = await SharedPreferences.getInstance();
    final ctrl = FocusTimerController(repo: focusRepo, prefs: prefs);

    ctrl.configure(mode: FocusModeType.pomodoro, durationMinutes: 20);
    expect(ctrl.state.plannedSeconds, 1200);
    expect(ctrl.state.remainingSeconds, 1200);

    await ctrl.start();
    expect(ctrl.state.isRunning, isTrue);
    expect(ctrl.state.targetEndAtUtc, isNotNull);

    await ctrl.pause();
    expect(ctrl.state.isPaused, isTrue);
    expect(ctrl.state.isRunning, isFalse);

    await ctrl.reset();
    expect(ctrl.state.remainingSeconds, 1200);
    expect(ctrl.state.isActive, isFalse);
    ctrl.dispose();
  });

  test('Learning links extract URLs, detect duplicates, and save by date', () async {
    const rawShare = 'Check this DSA lecture https://youtu.be/dQw4w9WgXcQ';
    final extracted = LearningRepository.extractUrlFromText(rawShare);
    expect(extracted, 'https://youtu.be/dQw4w9WgXcQ');

    await learningRepo.saveResource(
      url: extracted!,
      title: 'DSA Tutorial',
      category: 'DSA',
      dateKey: '2026-12-14',
    );

    final dup = await learningRepo.findByUrl(extracted);
    expect(dup, isNotNull);
    expect(dup!.sourceDomain, 'youtu.be');

    final forDay = await learningRepo.watchForDate('2026-12-14').first;
    expect(forDay.length, 1);
  });

  test('CRM: VCF import, duplicate handling, directional relationships, Journal & Finance integration', () async {
    const vcf = '''
BEGIN:VCARD
VERSION:3.0
FN:Rahul Sharma
TEL:+919876543210
EMAIL:rahul@example.com
ORG:SIET
TITLE:Student
CATEGORIES:College,Friends
NOTE:Project partner
END:VCARD
BEGIN:VCARD
VERSION:3.0
FN:Arun Kumar
TEL:+919123456780
CATEGORIES:Family
END:VCARD
''';

    final parsed = VcfParser.parse(vcf);
    expect(parsed.length, 2);
    expect(parsed.first.tags, containsAll(['College', 'Friends']));

    final preview = await peopleRepo.buildVcfPreview(parsed);
    final importedCount = await peopleRepo.applyVcfImport(preview);
    expect(importedCount, 2);

    final contacts = await peopleRepo.getAllActiveContacts();
    final rahul = contacts.firstWhere((c) => c.fullName == 'Rahul Sharma');
    final arun = contacts.firstWhere((c) => c.fullName == 'Arun Kumar');

    // Re-importing same VCF detects duplicates and defaults to skip
    final dupPreview = await peopleRepo.buildVcfPreview(parsed);
    expect(dupPreview.every((p) => p.existingDuplicate != null), isTrue);
    expect(await peopleRepo.applyVcfImport(dupPreview), 0);

    // Directional relationship: Rahul -> Arun = Brother (not reversed automatically)
    await peopleRepo.addRelationship(
      fromContactId: rahul.id,
      toContactId: arun.id,
      relationshipLabel: 'Brother',
    );

    // Journal contact recognition
    final suggestions = await peopleRepo.findNameSuggestions(
      text: 'Today I met Rahul at college. We discussed our project.',
      excludeContactIds: const {},
    );
    expect(suggestions.any((c) => c.id == rahul.id), isTrue);
    await peopleRepo.linkContactToJournalDate('2026-12-14', rahul.id);

    // Finance contact + loan tracking
    await financeRepo.addTransaction(
      accountId: 'acc_main',
      amountMinor: 100000, // ₹1000 lent
      type: 'expense',
      title: 'Lent to Rahul',
      contactId: rahul.id,
      loanDirection: 'lent',
      occurredAt: DateTime(2026, 12, 14, 15, 0),
    );
    await financeRepo.addTransaction(
      accountId: 'acc_main',
      amountMinor: 40000, // ₹400 repaid
      type: 'income',
      title: 'Repayment from Rahul',
      contactId: rahul.id,
      loanDirection: 'repayment_received',
      occurredAt: DateTime(2026, 12, 14, 18, 0),
    );

    final profile = await peopleRepo.getContactProfile(rahul.id);
    expect(profile, isNotNull);
    expect(profile!.financialSummary.netLoanLentMinor, 60000); // ₹600 outstanding
    expect(profile.interactions.any((i) => i.module == 'Journal'), isTrue);
    expect(profile.interactions.any((i) => i.module == 'Finance'), isTrue);

    // Safe contact deletion preserves financial transactions
    await peopleRepo.deleteContactSafely(rahul.id);
    final allTxs = await financeRepo.watchTransactions().first;
    expect(allTxs.length, 2);
  });

  test('Water syncs with Water Target habit & Export Centre produces valid output', () async {
    const dk = '2026-12-14';
    await habitsRepo.addWater(dk, 1500);
    await habitsRepo.addWater(dk, 1500);
    final water = await habitsRepo.getWaterStatus(dk);
    expect(water.isTargetReached, isTrue);

    await journalRepo.saveDailyEntry(
      dateKey: dk,
      todayParagraph: 'Productive day.',
      mood: 9,
      energy: 8,
    );

    final exportSvc = ExportCentreService(
      db: db,
      journalRepo: journalRepo,
      habitsRepo: habitsRepo,
      lifestyleRepo: lifestyleRepo,
    );
    final dt = TimezoneService.instance.parseDateKey(dk);
    final md = await exportSvc.generateExport(
      startDate: dt,
      endDate: dt,
      sections: {ExportSection.today, ExportSection.water, ExportSection.mood},
      format: ExportFormat.markdown,
    );
    expect(md, contains('Productive day.'));
    expect(md, contains('3000 / 3000 ml'));
    expect(md, contains('9/10'));
  });

  test('CategoryIcons, PreferencesService water servings, and Pomodoro autoTransition work', () async {
    expect(CategoryIcons.forName('restaurant'), LucideIcons.utensils);
    expect(CategoryIcons.forName('fitness_center'), LucideIcons.dumbbell);
    expect(CategoryIcons.forName('dumbbell'), LucideIcons.dumbbell);
    expect(CategoryIcons.selectableIconNames.length, greaterThanOrEqualTo(300));
    expect(CategoryIcons.parseHex('#1565C0', Colors.black).toARGB32(), 0xFF1565C0);

    final sp = await SharedPreferences.getInstance();
    final prefsSvc = PreferencesService(sp);
    expect(prefsSvc.waterServingSizes, [250, 500, 750]);
    await prefsSvc.setWaterServingSizes([200, 350, 700]);
    expect(prefsSvc.waterServingSizes, [200, 350, 700]);

    final ctrl = FocusTimerController(repo: focusRepo, prefs: sp);
    expect(ctrl.autoTransition, isTrue);
    await ctrl.setAutoTransition(false);
    expect(ctrl.autoTransition, isFalse);
    ctrl.dispose();
  });

  test('Learning notes update reflects in shared record for the same date', () async {
    const dk = '2026-12-15';
    final id = await learningRepo.saveResource(
      url: 'https://www.youtube.com/watch?v=abc123',
      title: 'Binary Search',
      notes: 'Initial note',
      dateKey: dk,
    );
    await learningRepo.saveResource(
      id: id,
      url: 'https://www.youtube.com/watch?v=abc123',
      title: 'Binary Search',
      notes: 'Updated takeaway: check mid overflow',
      dateKey: dk,
    );
    final items = await learningRepo.watchForDate(dk).first;
    expect(items.length, 1);
    expect(items.first.notes, 'Updated takeaway: check mid overflow');
  });

  test('DataManagementService exports A-to-Z JSON and imports ICS & JSON', () async {
    final sp = await SharedPreferences.getInstance();
    final prefsSvc = PreferencesService(sp);
    final dm = DataManagementService(
      db: db,
      prefs: prefsSvc,
      activityRepo: activityRepo,
      peopleRepo: peopleRepo,
    );

    const ics = '''BEGIN:VCALENDAR
BEGIN:VEVENT
UID:test-event-1
SUMMARY:Project Demo
DTSTART:20261216T100000Z
DTEND:20261216T110000Z
END:VEVENT
END:VCALENDAR''';

    final parsedIcs = dm.parseInput(content: ics, format: ImportFormat.ics);
    expect(parsedIcs.counts[DataModuleKey.calendar], 1);
    final outcome = await dm.executeImport(
      bundle: parsedIcs,
      selectedModules: {DataModuleKey.calendar},
      overwriteExisting: true,
    );
    expect(outcome.importedCount, 1);

    final jsonOut = await dm.exportJson(modules: Set.of(DataModuleKey.values));
    final parsedJson = dm.parseInput(content: jsonOut, format: ImportFormat.autoJson);
    expect(parsedJson.counts[DataModuleKey.calendar], greaterThanOrEqualTo(1));
  });

  test('PreferencesService supports system theme, AMOLED dark, radius, density, currency & week start', () async {
    SharedPreferences.setMockInitialValues({});
    final sp = await SharedPreferences.getInstance();
    final prefsSvc = PreferencesService(sp);

    expect(prefsSvc.themeMode, ThemeMode.system);
    await prefsSvc.setThemeMode(ThemeMode.dark);
    expect(prefsSvc.themeMode, ThemeMode.dark);

    await prefsSvc.setAmoledDark(true);
    expect(prefsSvc.amoledDark, isTrue);

    await prefsSvc.setCardRadius(28.0);
    expect(prefsSvc.cardRadius, 28.0);

    await prefsSvc.setCompactDensity(true);
    expect(prefsSvc.compactDensity, isTrue);

    await prefsSvc.setCurrencySymbol('\$');
    expect(prefsSvc.currencySymbol, '\$');

    await prefsSvc.setWeekStartDay(7);
    expect(prefsSvc.weekStartDay, 7);

    await prefsSvc.setWaterReminderHours([9, 13, 18]);
    expect(prefsSvc.waterReminderHours, [9, 13, 18]);
  });

  test('DataManagementService generates templates and imports DayOne & Jotsy', () async {
    final sp = await SharedPreferences.getInstance();
    final prefsSvc = PreferencesService(sp);
    final dm = DataManagementService(
      db: db,
      prefs: prefsSvc,
      activityRepo: activityRepo,
      peopleRepo: peopleRepo,
    );

    expect(CategoryIcons.selectableIconNames.length, greaterThanOrEqualTo(45));

    for (final fmt in ImportFormat.values) {
      final tpl = dm.generateTemplate(fmt);
      expect(tpl.trim().isNotEmpty, isTrue);
    }

    final dayOneTpl = dm.generateTemplate(ImportFormat.dayOne);
    final parsedDayOne = dm.parseInput(content: dayOneTpl, format: ImportFormat.dayOne);
    expect(parsedDayOne.counts[DataModuleKey.journal], 1);
    final res1 = await dm.executeImport(
      bundle: parsedDayOne,
      selectedModules: {DataModuleKey.journal},
      overwriteExisting: true,
    );
    expect(res1.importedCount, 1);

    final jotsyTpl = dm.generateTemplate(ImportFormat.jotsy);
    final parsedJotsy = dm.parseInput(content: jotsyTpl, format: ImportFormat.jotsy);
    expect(parsedJotsy.counts[DataModuleKey.journal], 1);
  });

  test('Journal supports Today Playlist tracks and location/weather persistence', () async {
    const dk = '2026-12-20';
    await journalRepo.saveDailyEntry(
      dateKey: dk,
      todayParagraph: 'Great evening coding.',
      locationName: 'Bengaluru',
      weatherSummary: '22°C • Clear',
    );
    final entry = await journalRepo.getDailyEntry(dk);
    expect(entry?.locationName, 'Bengaluru');
    expect(entry?.weatherSummary, '22°C • Clear');

    await journalRepo.addPlaylistTrack(
      dateKey: dk,
      title: 'Blinding Lights',
      artist: 'The Weeknd',
      url: 'https://open.spotify.com/track/0VjIjW4GlUZAMYd2vXMi3b',
    );
    final tracks = await journalRepo.getPlaylist(dk);
    expect(tracks.length, 1);
    expect(tracks.first.title, 'Blinding Lights');

    await journalRepo.deletePlaylistTrack(tracks.first.id, dk);
    expect((await journalRepo.getPlaylist(dk)), isEmpty);

    await journalRepo.addPlaylistPreset(
      name: 'Late Night Coding',
      artist: 'Spotify',
      url: 'https://open.spotify.com/playlist/37i9dQZF1DX5trt9iNuBsX',
    );
    final presets = await journalRepo.getPlaylistPresets();
    expect(presets.length, 1);
    expect(presets.first.name, 'Late Night Coding');
    await journalRepo.deletePlaylistPreset(presets.first.id);
    expect((await journalRepo.getPlaylistPresets()), isEmpty);
  });

  test('PreferencesService supports floating nav bar, label modes & tab order', () async {
    SharedPreferences.setMockInitialValues({});
    final sp = await SharedPreferences.getInstance();
    final prefsSvc = PreferencesService(sp);

    expect(prefsSvc.navBarFloating, isTrue);
    await prefsSvc.setNavBarFloating(false);
    expect(prefsSvc.navBarFloating, isFalse);

    expect(prefsSvc.navLabelMode, 'always');
    await prefsSvc.setNavLabelMode('hide');
    expect(prefsSvc.navLabelMode, 'hide');

    await prefsSvc.setNavTabOrder(['home', 'journal', 'more']);
    expect(prefsSvc.navTabOrder, ['home', 'journal', 'more']);
  });

  test('PreferencesService manages custom learning sources & platform detection works', () async {
    SharedPreferences.setMockInitialValues({});
    final sp = await SharedPreferences.getInstance();
    final prefsSvc = PreferencesService(sp);

    expect(
      prefsSvc.learningSources,
      containsAll(['College', 'YouTube', 'Book', 'General', 'From Person']),
    );
    await prefsSvc.addLearningSource('Podcast');
    expect(prefsSvc.learningSources, contains('Podcast'));

    expect(prefsSvc.learningSubjects, contains('DSA'));
    await prefsSvc.addLearningSubject('Compiler Design');
    expect(prefsSvc.learningSubjects, contains('Compiler Design'));

    await prefsSvc.addLearningBook('Atomic Habits');
    expect(prefsSvc.learningBooks, contains('Atomic Habits'));

    expect(prefsSvc.journalFabVisible, isTrue);
    await prefsSvc.setJournalFabVisible(false);
    expect(prefsSvc.journalFabVisible, isFalse);

    expect(detectLearningPlatform('https://youtu.be/dQw4w9WgXcQ'), 'YouTube');
    expect(detectLearningPlatform('https://github.com/mithuneesh-k/MithPoint'), 'GitHub');
    expect(detectLearningPlatform('https://open.spotify.com/episode/123'), 'Spotify');
    expect(detectLearningPlatform('book://local/atomic-habits'), 'Book');
    expect(detectLearningPlatform('college://local/dsa'), 'College');
    expect(detectLearningPlatform('person://local/rahul'), 'From Person');
    expect(detectLearningPlatform('https://example.com/article'), 'Web Article');
  });

  test('AppUpdateService compares semver versions accurately', () {
    expect(AppUpdateService.isNewerVersion('v1.2.0', '1.1.0+2'), isTrue);
    expect(AppUpdateService.isNewerVersion('1.1.1', '1.1.0'), isTrue);
    expect(AppUpdateService.isNewerVersion('v1.1.0', '1.1.0+2'), isFalse);
    expect(AppUpdateService.isNewerVersion('v1.0.9', '1.1.0'), isFalse);
  });

  test('FinanceRepository.adjustAccountBalance reconciles balance accurately', () async {
    final accId = await financeRepo.createAccount(
      name: 'Cash Wallet',
      accountType: 'cash',
      initialBalanceMinor: 50000, // ₹500.00
    );

    // Adjust down to ₹345.50
    final adjustedDown = await financeRepo.adjustAccountBalance(
      accountId: accId,
      targetBalanceMinor: 34550,
      note: 'Cash count',
    );
    expect(adjustedDown, isTrue);
    var balances = await financeRepo.watchAccountBalances().first;
    expect(balances[accId], 34550);

    // Adjust up to ₹400.00
    final adjustedUp = await financeRepo.adjustAccountBalance(
      accountId: accId,
      targetBalanceMinor: 40000,
    );
    expect(adjustedUp, isTrue);
    balances = await financeRepo.watchAccountBalances().first;
    expect(balances[accId], 40000);

    // No-op when already equal
    final noOp = await financeRepo.adjustAccountBalance(
      accountId: accId,
      targetBalanceMinor: 40000,
    );
    expect(noOp, isFalse);
  });

  test('FinanceRepository computes custom day/time recurrence & PreferencesService stores transaction presets', () async {
    // 2026-12-21 is a Monday (weekday = 1). Custom rule: Wed(3) & Fri(5) at 09:30.
    final mon = DateTime(2026, 12, 21, 8, 0);
    final nextWed = FinanceRepository.computeNextOccurrence(mon, 'custom:3,5@09:30');
    expect(nextWed, DateTime(2026, 12, 23, 9, 30));
    final nextFri = FinanceRepository.computeNextOccurrence(nextWed, 'custom:3,5@09:30');
    expect(nextFri, DateTime(2026, 12, 25, 9, 30));

    final dailyAt = FinanceRepository.computeNextOccurrence(mon, 'daily@20:15');
    expect(dailyAt, DateTime(2026, 12, 22, 20, 15));

    SharedPreferences.setMockInitialValues({});
    final sp = await SharedPreferences.getInstance();
    final prefsSvc = PreferencesService(sp);
    await prefsSvc.saveTransactionPreset({
      'id': 'p1',
      'title': 'Morning Coffee',
      'amountMinor': 4500,
      'type': 'expense',
    });
    expect(prefsSvc.transactionPresets.length, 1);
    expect(prefsSvc.transactionPresets.first['title'], 'Morning Coffee');
    await prefsSvc.deleteTransactionPreset('p1');
    expect(prefsSvc.transactionPresets, isEmpty);
  });

  test('Phase 4 & 3: Knowledge/Library separation, many-to-many sources & CRM interactions', () async {
    final kRepo = KnowledgeRepository(db);
    final lRepo = LibraryRepository(db);
    final learningRepo = LearningRepository(db);
    final peopleRepo = PeopleRepository(db);

    final bookId = await lRepo.saveItem(
      mediaType: 'book',
      title: 'Designing Data-Intensive Applications',
      creator: 'Martin Kleppmann',
      status: 'consuming',
    );
    final colId = await lRepo.createCollection(name: 'Systems Engineering');
    await lRepo.addItemToCollection(colId, bookId);

    final learningId = await learningRepo.saveResource(
      url: '',
      title: 'B-Tree vs LSM-Tree',
      notes: 'LSM-Trees optimize write throughput.',
      category: 'DBMS',
      dateKey: '2026-12-24',
    );
    final learnings = await learningRepo.watchAll().first;
    final noteId = await kRepo.promoteLearningToNote(
      learnings.firstWhere((l) => l.id == learningId),
    );
    await kRepo.addSourceLink(
      knowledgeNoteId: noteId,
      libraryItemId: bookId,
      sourceType: 'book',
      pageRange: 'pp. 70-85',
    );

    final notes = await kRepo.watchNotes().first;
    expect(notes.any((n) => n.id == noteId && n.topicName == 'DBMS'), isTrue);
    final sources = await kRepo.watchSourcesForLibraryItem(bookId).first;
    expect(sources.length, 1);
    expect(sources.first.pageRange, 'pp. 70-85');

    // Non-destructive Markdown import
    final imp1 = await kRepo.importMarkdownNote(
      title: 'B-Tree vs LSM-Tree',
      markdown: '# Imported content',
      topicName: 'DBMS',
    );
    final allNotes = await kRepo.watchNotes().first;
    expect(allNotes.where((n) => n.id == imp1).first.title,
        contains('(Imported'));

    // CRM Interactions & Follow-ups
    final cId = await peopleRepo.saveContact(
      fullName: 'Ashwin',
      addresses: ['123 MG Road, Bengaluru'],
    );
    await peopleRepo.addInteraction(
      contactId: cId,
      interactionType: 'meeting',
      occurredAt: DateTime.now().toUtc(),
      dateKey: '2026-12-24',
      description: 'Discussed database indexing',
    );
    await peopleRepo.addFollowup(
      contactId: cId,
      dueDate: DateTime.now().toUtc().add(const Duration(days: 3)),
      note: 'Share SQLite notes',
    );
    final interactions = await peopleRepo.watchInteractionsForContact(cId).first;
    final followups = await peopleRepo.watchFollowupsForContact(cId).first;
    expect(interactions.length, 1);
    expect(followups.length, 1);
  });

  test('Phase 7: Extension module registers routes, Home widget & Quick Capture via MithModuleRegistry', () {
    final registry = MithModuleRegistry();
    registerFitnessExtensionModule(registry);

    final mod = registry.getModule('fitness');
    expect(mod, isNotNull);
    expect(mod!.isExtension, isFalse);
    expect(registry.bottomNavEligible().any((m) => m.id == 'fitness'), isTrue);
    expect(registry.bottomNavEligible(disabled: {'fitness'}), isEmpty);
    expect(registry.homeWidgets().any((w) => w.id == 'fitness_summary'), isTrue);
    expect(registry.quickCaptures().any((q) => q.id == 'fitness_log_workout'), isTrue);
  });

  test('Health, Fitness Plans, Food Health & Two-Pillar Drift v14 persistence', () async {
    final now = DateTime.now().toUtc();
    final hId = await habitsRepo.createHabit(name: 'Evening Walk');

    await db.into(db.healthIssues).insert(
          HealthIssuesCompanion.insert(
            id: 'hi_test_1',
            domain: const Value('physical'),
            title: 'Neck Stiffness',
            rootCause: const Value('Long desk hours'),
            actionPlan: const Value('Evening mobility flow'),
            triggerFoods: const Value('Excess caffeine'),
            helpfulFoods: const Value('Water, warm soup'),
            linkedHabitIdsJson: Value(jsonEncode([hId])),
            createdAt: now,
          ),
        );

    await db.into(db.fitnessPlans).insert(
          FitnessPlansCompanion.insert(
            id: 'fp_test_1',
            title: 'Desk Posture Flow',
            planType: const Value('idea'),
            focusArea: const Value('Mobility'),
            nutritionNotes: const Value('Hydrate 500ml post-session'),
            createdAt: now,
          ),
        );

    await lifestyleRepo.logFoodItem(
      dateKey: '2026-12-26',
      mealCategory: 'lunch',
      foodName: 'Sambar Rice & Poriyal',
      healthImpact: 'nourishing',
      calories: 520,
      proteinG: 16,
      healthNote: 'Steady energy',
    );

    await db.into(db.lifeMemories).insert(
          LifeMemoriesCompanion.insert(
            id: 'hap_1',
            memoryType: const Value('happiness'),
            title: 'Sitcom Episode',
            datePrecision: const Value('thing'),
            createdAt: now,
          ),
        );

    final issues = await db.select(db.healthIssues).get();
    final plans = await db.select(db.fitnessPlans).get();
    final foods = await lifestyleRepo.getFoodLogsForDate('2026-12-26');
    final mems = await db.select(db.lifeMemories).get();

    expect(issues.single.rootCause, 'Long desk hours');
    expect(plans.single.planType, 'idea');
    expect(foods.single.healthImpact, 'nourishing');
    expect(foods.single.proteinG, 16);
    expect(mems.single.title, 'Sitcom Episode');
  });

  test('MithDbSyncService pulls NeonDB MithQuest & MithNicle rows cleanly and emits .999Z tombstones', () async {
    final prefs = await SharedPreferences.getInstance();
    final syncSvc = MithDbSyncService(db: db, prefs: prefs);

    final applied = await syncSvc.applyRemoteChangesForTest({
      'goals': [
        {
          'id': 'child_goal_1',
          'user_id': 'u1',
          'name': 'Child Step',
          'parent_goal_id': 'root_goal_1',
          'quest_pillar': 'goal',
          'pillar': 'Career',
          'category': 'Career',
          'start_date': '2026-01-01',
          'target_date': '',
          'baseline_value': 0.0,
          'target_value': 100.0,
          'current_value': 33.5,
          'status': 'active',
          'source_config_json': {'is_action': false},
          'revision': 1,
          'created_at': '2026-12-26T10:00:00Z',
          'updated_at': '2026-12-26T10:00:00Z',
        },
        {
          'id': 'root_goal_1',
          'user_id': 'u1',
          'name': 'MIYULD',
          'parent_goal_id': null,
          'quest_pillar': 'goal',
          'pillar': 'Career',
          'category': 'Career',
          'start_date': '2026-01-01',
          'target_date': '',
          'baseline_value': 0,
          'target_value': 100,
          'current_value': 0,
          'status': 'active',
          'source_config_json': null,
          'revision': 2,
          'created_at': '2026-12-26T09:00:00Z',
          'updated_at': '2026-12-26T10:00:00Z',
        },
      ],
      'goal_milestones': [
        {
          'id': 'ms_1',
          'user_id': 'u1',
          'goal_id': 'root_goal_1',
          'title': 'Learn Business',
          'target_value': 1,
          'is_completed': false,
          'sort_order': 0,
          'revision': 1,
          'created_at': '2026-12-26T10:00:00Z',
          'updated_at': '2026-12-26T10:00:00Z',
        },
      ],
      'mithquest_items': [
        {
          'id': 'mq_bl_01',
          'pillar': 'Life',
          'title': 'Attend Comic-Con.',
          'description': '',
          'status': 'pending',
          'created_at': '2026-12-26T10:00:00Z',
          'updated_at': '2026-12-26T10:00:00Z',
        },
      ],
      'life_versions': [
        {
          'id': 'ver_6',
          'user_id': 'u1',
          'version_number': 6,
          'name': 'The Builder',
          'life_stage': 'University',
          'status': 'current',
          'defining_quote': 'Build systems.',
          'narrative_json': {'era': '2026'},
          'revision': 2,
          'created_at': '2026-12-26T10:00:00Z',
          'updated_at': '2026-12-26T13:53:43.142995Z',
        },
      ],
      'taste_history': [
        {
          'id': 'taste_1',
          'user_id': 'u1',
          'subject': 'The Secret Life of Walter Mitty',
          'category': 'movie',
          'preference_status': 'favorite',
          'revision': 1,
          'created_at': '2026-12-26T10:00:00Z',
          'updated_at': '2026-12-26T10:00:00Z',
        },
      ],
      'travel_history': [
        {
          'id': 'trav_1',
          'user_id': 'u1',
          'destination': 'Tokyo',
          'country_region': 'Japan',
          'start_date': '2026-05-01',
          'end_date': '2026-05-10',
          'revision': 1,
          'created_at': '2026-12-26T10:00:00Z',
          'updated_at': '2026-12-26T10:00:00Z',
        },
      ],
      'life_memories': [
        {
          'id': 'mem_ach_1',
          'user_id': 'u1',
          'memory_type': 'achievement',
          'title': 'Shipped MithOS',
          'event_date': '2026-12-26',
          'revision': 1,
          'created_at': '2026-12-26T10:00:00Z',
          'updated_at': '2026-12-26T10:00:00Z',
        },
      ],
      'reviews': [
        {
          'id': 'rev_m_2026-06',
          'user_id': 'u1',
          'period_type': 'monthly',
          'period_key': '2026-06',
          'start_date': '2026-06-01',
          'end_date': '2026-06-30',
          'revision': 1,
          'created_at': '2026-12-26T10:00:00Z',
          'updated_at': '2026-12-26T10:00:00Z',
        },
      ],
    });

    expect(applied, 9);

    final goals = await db.select(db.goals).get();
    final root = goals.firstWhere((g) => g.id == 'root_goal_1');
    final child = goals.firstWhere((g) => g.id == 'child_goal_1');
    expect(root.startDate, '2026-01-01');
    expect(root.targetDate, '');
    expect(child.currentValue, 34);

    final milestones = await db.select(db.goalMilestones).get();
    final bucket = await db.select(db.mithquestItems).get();
    final versions = await db.select(db.lifeVersions).get();
    final tastes = await db.select(db.tasteHistory).get();
    final travels = await db.select(db.travelHistory).get();
    final memories = await db.select(db.lifeMemories).get();
    final reviews = await db.select(db.reviews).get();

    expect(milestones.single.title, 'Learn Business');
    expect(bucket.single.title, 'Attend Comic-Con.');
    expect(versions.single.name, 'The Builder');
    expect(tastes.single.subject, 'The Secret Life of Walter Mitty');
    expect(travels.single.startDate, '2026-05-01');
    expect(memories.single.memoryType, 'achievement');
    expect(reviews.single.startDate, '2026-06-01');

    // Deleting a goal records a tombstone and emits .999Z for Postgres second-level matching
    await (db.delete(db.goals)..where((r) => r.id.equals('child_goal_1'))).go();
    final outbound = await syncSvc.collectLocalChangesForTest();
    final tomb = outbound['goals']!
        .where((r) => r['id'] == 'child_goal_1' && r['deleted_at'] != null)
        .single;
    expect(tomb['deleted_at'].toString().endsWith('.999Z'), isTrue);
  });

  test('Schema v15 syncs rich Library, Knowledge, Pillar, Habit & Automation columns',
      () async {
    final prefs = await SharedPreferences.getInstance();
    final syncSvc = MithDbSyncService(db: db, prefs: prefs);

    final applied = await syncSvc.applyRemoteChangesForTest({
      'library_items': [
        {
          'id': 'lib_movie_wm',
          'media_type': 'movie',
          'title': 'The Secret Life of Walter Mitty',
          'creator': 'Ben Stiller',
          'status': 'completed',
          'rating': 10,
          'cover_url': 'https://image.tmdb.org/t/p/w500/example.jpg',
          'pdf_url': '',
          'synopsis': 'Dreamer takes a real adventure.',
          'release_year': '2013',
          'genres': 'Adventure, Comedy, Drama',
          'created_at': '2026-12-26T10:00:00Z',
          'updated_at': '2026-12-26T10:00:00Z',
        },
      ],
      'knowledge_categories': [
        {
          'id': 'kcat_tech',
          'name': 'Technology',
          'parent_name': '',
          'icon_name': 'memory',
          'color_hex': '#1976D2',
          'sort_order': 1,
          'description': 'Engineering, systems & software',
          'cover_image': 'https://example.com/tech.jpg',
          'created_at': '2026-12-26T10:00:00Z',
          'updated_at': '2026-12-26T10:00:00Z',
        },
      ],
      'life_categories': [
        {
          'id': 'lcat_pillar_body',
          'name': 'Body',
          'icon_name': 'dumbbell',
          'color_hex': '#EAB308',
          'sort_order': 1,
          'pillar': 'Body',
          'created_at': '2026-12-26T10:00:00Z',
          'updated_at': '2026-12-26T10:00:00Z',
        },
      ],
      'habits': [
        {
          'id': 'hab_rule_1',
          'name': 'Drink 3L Water',
          'category_name': 'Body',
          'rule_type': 'water_ml',
          'auto_complete': true,
          'recovery_passes': 2,
          'grace_days': 1,
          'streak_paused': false,
          'created_at': '2026-12-26T10:00:00Z',
          'updated_at': '2026-12-26T10:00:00Z',
        },
      ],
      'automation_rules': [
        {
          'id': 'rule_test_1',
          'user_id': 'owner',
          'name': 'Water Auto Rule',
          'trigger_event': 'water.logged',
          'condition_json': {'min_ml': 3000},
          'target_module': 'habits',
          'action_type': 'update_quantitative_habit',
          'action_config_json': {'rule_type': 'water_ml'},
          'is_enabled': true,
          'revision': 1,
          'created_at': '2026-12-26T10:00:00Z',
          'updated_at': '2026-12-26T10:00:00Z',
        },
      ],
    });

    expect(applied, 5);
    final movie = (await db.select(db.libraryItems).get())
        .firstWhere((e) => e.id == 'lib_movie_wm');
    expect(movie.coverUrl, 'https://image.tmdb.org/t/p/w500/example.jpg');
    expect(movie.releaseYear, '2013');
    expect(movie.genres, 'Adventure, Comedy, Drama');

    final kcat = (await db.select(db.knowledgeCategories).get())
        .firstWhere((e) => e.id == 'kcat_tech');
    expect(kcat.description, 'Engineering, systems & software');
    expect(kcat.coverImage, 'https://example.com/tech.jpg');

    final lcat = (await db.select(db.lifeCategories).get())
        .firstWhere((e) => e.id == 'lcat_pillar_body');
    expect(lcat.pillar, 'Body');

    final habit = (await db.select(db.habits).get())
        .firstWhere((e) => e.id == 'hab_rule_1');
    expect(habit.ruleType, 'water_ml');
    expect(habit.autoComplete, isTrue);
    expect(habit.recoveryPasses, 2);

    final rule = (await db.select(db.automationRules).get()).single;
    expect(rule.triggerEvent, 'water.logged');
    expect(rule.isEnabled, isTrue);
  });

  test('LibraryShelvesSpec preserves 7-shelf order, Letterboxd ranking, and emoji repair',
      () {
    expect(
      LibraryShelvesSpec.shelves.map((s) => s.id).toList(),
      [
        MithShelfId.book,
        MithShelfId.video,
        MithShelfId.article,
        MithShelfId.podcast,
        MithShelfId.movie,
        MithShelfId.show,
        MithShelfId.music,
      ],
    );
    expect(
      LibraryShelvesSpec.cleanCollectionLabel('Playlist: \u00f0\u009f\u008e\u00b5 Feelio', 'Playlist:'),
      '🎵 Feelio',
    );
  });

  test('PreferencesService defaults biometrics off and migrates legacy fitness slot disablement',
      () async {
    SharedPreferences.setMockInitialValues({});
    final spFresh = await SharedPreferences.getInstance();
    final prefsFresh = PreferencesService(spFresh);
    expect(prefsFresh.biometricEnabled, isFalse);
    expect(prefsFresh.disabledModuleIds, isEmpty);

    SharedPreferences.setMockInitialValues({
      'disabled_module_ids': ['fitness'],
    });
    final spLegacy = await SharedPreferences.getInstance();
    final prefsLegacy = PreferencesService(spLegacy);
    expect(prefsLegacy.disabledModuleIds.contains('fitness'), isFalse);
  });

  test('SecurityService enforces biometric linking and has no hardcoded fallback password',
      () async {
    final memStore = <String, String>{};
    const channel = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      final args = Map<String, dynamic>.from(call.arguments as Map? ?? const {});
      final key = args['key']?.toString();
      switch (call.method) {
        case 'write':
          if (key != null && args['value'] != null) {
            memStore[key] = args['value'].toString();
          }
          return null;
        case 'read':
          return key != null ? memStore[key] : null;
        case 'delete':
          if (key != null) memStore.remove(key);
          return null;
        default:
          return null;
      }
    });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    final sec = SecurityService();
    expect(await sec.isBiometricLinked(), isFalse);
    expect(await sec.hasCachedPassword(), isFalse);
    expect(await sec.verifyOfflinePassword('MithunTesting'), isFalse);

    await sec.cachePassword('MyRealMithDbPass!');
    await sec.setBiometricLinked(true);
    expect(await sec.hasCachedPassword(), isTrue);
    expect(await sec.isBiometricLinked(), isTrue);
    expect(await sec.verifyOfflinePassword('MyRealMithDbPass!'), isTrue);
    expect(await sec.verifyOfflinePassword('MithunTesting'), isFalse);
  });

  test('ModuleRegistry exposes independent MithNicle & MithQuest modules without combined goals',
      () async {
    SharedPreferences.setMockInitialValues({});
    final sp = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(sp),
        appDatabaseProvider.overrideWithValue(db),
      ],
    );
    addTearDown(container.dispose);

    final reg = container.read(moduleRegistryProvider);
    expect(reg.getModule('mithnicle'), isNotNull);
    expect(reg.getModule('mithquest'), isNotNull);
    expect(reg.getModule('fitness'), isNull);
    for (final areaId in ['area_body', 'area_mind', 'area_career', 'area_heart', 'area_life']) {
      expect(reg.getModule(areaId), isNotNull);
    }
    expect(reg.getModule('goals'), isNull);
  });

  test('Weight Plan and Weight Check-ins share FitnessPlans and HealthRecords cleanly',
      () async {
    final now = DateTime.now().toUtc();
    await db.into(db.fitnessPlans).insert(
          FitnessPlansCompanion.insert(
            id: 'wp_1',
            title: 'Summer Lean Plan',
            planType: const Value('weight_plan'),
            focusArea: const Value('Weight Plan'),
            exercisesJson: Value(jsonEncode([
              {'name': 'Target Weight', 'sets_reps': '70.0 kg'}
            ])),
            createdAt: now,
          ),
        );
    await db.into(db.healthRecords).insert(
          HealthRecordsCompanion.insert(
            id: 'wr_1',
            recordType: const Value('weight'),
            title: 'Weight',
            valueText: const Value('73.5'),
            unit: const Value('kg'),
            recordedDate: '27-12-2026',
            createdAt: now,
          ),
        );

    final plans = await (db.select(db.fitnessPlans)
          ..where((p) => p.planType.equals('weight_plan')))
        .get();
    final weights = await (db.select(db.healthRecords)
          ..where((r) => r.recordType.equals('weight')))
        .get();
    expect(plans.single.title, 'Summer Lean Plan');
    expect(weights.single.valueText, '73.5');
    expect(weights.single.recordedDate, '27-12-2026');
  });

  test('PeopleRepository strips # from contact labels and merges duplicate CRM records safely',
      () async {
    final now = DateTime.now().toUtc();
    await db.into(db.contacts).insert(
          ContactsCompanion.insert(
            id: 'person_ammu',
            fullName: 'Ammu',
            phonesJson: Value(jsonEncode(['9876543210'])),
            relationshipCategory: const Value('Family'),
            notes: const Value('Childhood nickname and memories'),
            source: const Value('mithdb'),
            createdAt: now,
            updatedAt: now,
          ),
        );
    await db.into(db.contacts).insert(
          ContactsCompanion.insert(
            id: 'c_ammu',
            fullName: 'Ammu Sister',
            phonesJson: Value(jsonEncode(['+91 98765 43210'])),
            source: const Value('mithdb'),
            createdAt: now,
            updatedAt: now,
          ),
        );

    final aiLabId = await peopleRepo.getOrCreateTag('#AI lab');
    final busId = await peopleRepo.getOrCreateTag('  # bus ');
    final busDupId = await peopleRepo.getOrCreateTag('Bus');
    expect(busDupId, busId);
    final allTags = await peopleRepo.watchAllTags().first;
    expect(allTags.where((t) => t.id == aiLabId).single.name, 'AI lab');
    expect(allTags.where((t) => t.id == busId).single.name, 'bus');
    expect(allTags.any((t) => t.name.startsWith('#')), isFalse);

    final pairs = await peopleRepo.findLocalDuplicatePairs();
    expect(pairs.length, 1);
    expect(pairs.first['source_id'], 'person_ammu');
    expect(pairs.first['target_id'], 'c_ammu');
    expect(pairs.first['confident'], isTrue);

    await peopleRepo.mergeContactsLocally('person_ammu', 'c_ammu');
    final remaining = await peopleRepo.getAllActiveContacts();
    expect(remaining.length, 1);
    final merged = remaining.single;
    expect(merged.id, 'c_ammu');
    expect(merged.relationshipCategory, 'Family');
    expect(merged.notes, contains('Childhood nickname and memories'));
  });

  test('Version 3: Goals, Commitments, Passions, Dreams sync cleanly and compute progress',
      () async {
    final prefs = await SharedPreferences.getInstance();
    final syncSvc = MithDbSyncService(db: db, prefs: prefs);

    final applied = await syncSvc.applyRemoteChangesForTest({
      'goals': [
        {
          'id': 'g_root',
          'user_id': 'owner',
          'name': 'Launch MithOS v3',
          'description': 'Ship flagship personal OS',
          'pillar': 'Career',
          'quest_pillar': 'goal',
          'status': 'active',
          'source_config_json': {'linked_habit_ids': []},
          'created_at': '2026-12-27T04:00:00Z',
          'updated_at': '2026-12-27T05:00:00Z',
        },
        {
          'id': 'g_child_done',
          'user_id': 'owner',
          'name': 'Design Mind Map',
          'parent_goal_id': 'g_root',
          'pillar': 'Career',
          'quest_pillar': 'goal',
          'status': 'completed',
          'source_config_json': {'is_action': true},
          'created_at': '2026-12-27T04:00:00Z',
          'updated_at': '2026-12-27T05:00:00Z',
        },
        {
          'id': 'g_child_open',
          'user_id': 'owner',
          'name': 'Publish APK',
          'parent_goal_id': 'g_root',
          'pillar': 'Career',
          'quest_pillar': 'goal',
          'status': 'active',
          'source_config_json': {'is_action': true},
          'created_at': '2026-12-27T04:00:00Z',
          'updated_at': '2026-12-27T05:00:00Z',
        },
        {
          'id': 'c_jar',
          'user_id': 'owner',
          'name': 'Donating blood',
          'pillar': 'Heart',
          'quest_pillar': 'commitment',
          'status': 'active',
          'source_config_json': {
            'commitment_type': 'ongoing_jar',
            'jar_style': 'liquid',
            'jar_capacity': 5,
            'jar_current': 2,
          },
          'created_at': '2026-12-27T04:00:00Z',
          'updated_at': '2026-12-27T05:00:00Z',
        },
        {
          'id': 'p_1',
          'user_id': 'owner',
          'name': 'Flute Practice',
          'pillar': 'Life',
          'quest_pillar': 'passion',
          'status': 'active',
          'created_at': '2026-12-27T04:00:00Z',
          'updated_at': '2026-12-27T05:00:00Z',
        },
        {
          'id': 'd_1',
          'user_id': 'owner',
          'name': 'Personal Digital Ecosystem',
          'pillar': 'Life',
          'quest_pillar': 'dream',
          'status': 'active',
          'created_at': '2026-12-27T04:00:00Z',
          'updated_at': '2026-12-27T05:00:00Z',
        },
      ],
    });

    expect(applied, 6);
    final allGoals = await db.select(db.goals).get();
    final root = allGoals.firstWhere((g) => g.id == 'g_root');
    final jar = allGoals.firstWhere((g) => g.id == 'c_jar');
    expect(allGoals.map((g) => g.questPillar).toSet(),
        containsAll(['goal', 'commitment', 'passion', 'dream']));
    expect(computeGoalProgressPct(root, allGoals, const [], const {}), 50);
    expect(computeGoalProgressPct(jar, allGoals, const [], const {}), 40);
  });

  testWidgets('Version 3: GoalMindMapCanvas, QuestProgressRing & FloatingBucketButton render',
      (tester) async {
    final now = DateTime.now().toUtc();
    final root = Goal(
      id: 'gm_1',
      userId: 'owner',
      name: 'Build MithOS',
      description: '',
      category: 'Career',
      pillar: 'Career',
      parentGoalId: null,
      questPillar: 'goal',
      startDate: '2026-01-01',
      targetDate: '',
      baselineValue: 0,
      targetValue: 100,
      currentValue: 0,
      unit: '%',
      progressMethod: 'manual',
      sourceConfigJson: '{}',
      formulaExplanation: '',
      status: 'active',
      revision: 1,
      createdAt: now,
      updatedAt: now,
    );
    final child = Goal(
      id: 'gm_2',
      userId: 'owner',
      name: 'Interactive Tree',
      description: '',
      category: 'Career',
      pillar: 'Career',
      parentGoalId: 'gm_1',
      questPillar: 'goal',
      startDate: '2026-01-01',
      targetDate: '',
      baselineValue: 0,
      targetValue: 100,
      currentValue: 0,
      unit: '%',
      progressMethod: 'manual',
      sourceConfigJson: '{"is_action": true}',
      formulaExplanation: '',
      status: 'completed',
      revision: 1,
      createdAt: now,
      updatedAt: now,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              const QuestProgressRing(pct: 75, color: Color(0xFF2563EB)),
              FloatingBucketButton(count: 12, onTap: () {}),
              Expanded(
                child: GoalMindMapCanvas(
                  rootGoals: [root],
                  allGoals: [root, child],
                  allMilestones: const [],
                  allRelationships: const [],
                  completedHabitIdsToday: const {},
                  onSelectGoal: (_) {},
                  onToggleDone: (_) {},
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('75%'), findsOneWidget);
    expect(find.text('Bucket List'), findsOneWidget);
    expect(find.text('12 saved'), findsOneWidget);
    expect(find.text('Build MithOS'), findsOneWidget);
    expect(find.text('Interactive Tree'), findsOneWidget);
    expect(find.text('Action'), findsOneWidget);
  });

  test('Version 3: Unified Contacts workflow manages clean Labels, deletes safely & merges neutrally',
      () async {
    SharedPreferences.setMockInitialValues({});
    final sp = await SharedPreferences.getInstance();
    final prefs = PreferencesService(sp);
    final repo = PeopleRepository(db, prefs: prefs);
    final now = DateTime.now().toUtc();

    final usedTag = await repo.getOrCreateTag('#Family');
    final unusedTag = await repo.getOrCreateTag('#TempBus');
    final keptId = await repo.saveContact(fullName: 'Kept Person', tagIds: [usedTag]);

    await db.into(db.contacts).insert(
          ContactsCompanion.insert(
            id: 'c_del',
            fullName: 'Removed Contact',
            source: const Value('mithdb'),
            createdAt: now,
            updatedAt: now,
          ),
        );
    await repo.deleteContactSafely('c_del');
    final activeAfterDel = await repo.getAllActiveContacts();
    expect(activeAfterDel.any((c) => c.id == 'c_del'), isFalse);
    expect(activeAfterDel.any((c) => c.id == keptId), isTrue);

    final cleanedUnused = await repo.deleteUnusedTags();
    expect(cleanedUnused, greaterThanOrEqualTo(1));
    final remTags = await repo.watchAllTags().first;
    expect(remTags.any((t) => t.id == usedTag), isTrue);
    expect(remTags.any((t) => t.id == unusedTag), isFalse);

    // Duplicate exact name (without phones), plus two Karthiks with disjoint phones, plus Nandha suggestion
    await db.into(db.contacts).insert(
          ContactsCompanion.insert(
            id: 'c_dup1',
            fullName: 'Kavisri',
            notes: const Value('Note A'),
            source: const Value('mithdb'),
            createdAt: now,
            updatedAt: now,
          ),
        );
    await db.into(db.contacts).insert(
          ContactsCompanion.insert(
            id: 'c_dup2',
            fullName: 'Kavisri!',
            notes: const Value('Note B'),
            source: const Value('mithdb'),
            createdAt: now,
            updatedAt: now,
          ),
        );
    await db.into(db.contacts).insert(
          ContactsCompanion.insert(
            id: 'c_k1',
            fullName: 'Karthik',
            phonesJson: Value(jsonEncode(['9111111111'])),
            source: const Value('mithdb'),
            createdAt: now,
            updatedAt: now,
          ),
        );
    await db.into(db.contacts).insert(
          ContactsCompanion.insert(
            id: 'c_k2',
            fullName: 'Karthik',
            phonesJson: Value(jsonEncode(['9222222222'])),
            source: const Value('mithdb'),
            createdAt: now,
            updatedAt: now,
          ),
        );
    await db.into(db.contacts).insert(
          ContactsCompanion.insert(
            id: 'c_n1',
            fullName: 'Nandha',
            source: const Value('mithdb'),
            createdAt: now,
            updatedAt: now,
          ),
        );
    await db.into(db.contacts).insert(
          ContactsCompanion.insert(
            id: 'c_n2',
            fullName: 'Nandha Kumar',
            phonesJson: Value(jsonEncode(['9333333333'])),
            source: const Value('mithdb'),
            createdAt: now,
            updatedAt: now,
          ),
        );

    final initialPairs = await repo.findLocalDuplicatePairs();
    expect(initialPairs.any((p) => p['source_id'] == 'c_k1' || p['source_id'] == 'c_k2'), isFalse);
    expect(initialPairs.any((p) => p['confident'] == true && p['reason'] == 'Same full name'), isTrue);
    final sug = initialPairs.firstWhere((p) => p['confident'] == false);
    expect('${sug['reason']}'.toLowerCase().contains('obsidian'), isFalse);
    expect('${sug['reason']}'.toLowerCase().contains('google'), isFalse);

    final mergedCount = await repo.autoMergeExactLocalDuplicates();
    expect(mergedCount, 1);

    await prefs.dismissContactMergePair('${sug['source_id']}', '${sug['target_id']}');
    final afterDismiss = await repo.findLocalDuplicatePairs();
    expect(afterDismiss, isEmpty);
  });

  test('MithNicle sync pulls Current version, Happiness divisions, Tastes & triggers re-pull when memories empty', () async {
    final prefs = await SharedPreferences.getInstance();
    final syncSvc = MithDbSyncService(db: db, prefs: prefs);

    // Seed goals, versions, and tastes while leaving life_memories empty:
    // _isTwoPillarCacheEmpty must still return true so older local caches pull happiness entries.
    await syncSvc.applyRemoteChangesForTest({
      'goals': [
        {
          'id': 'g_mithnicle_test',
          'user_id': 'owner',
          'name': 'Stay Healthy',
          'quest_pillar': 'goal',
          'pillar': 'Body',
          'created_at': '2026-12-26T08:00:00Z',
          'updated_at': '2026-12-26T08:00:00Z',
        },
      ],
      'life_versions': [
        {
          'id': 'ver_past_1',
          'user_id': 'owner',
          'version_number': 1,
          'name': 'V1 - Foundation',
          'life_stage': 'School',
          'status': 'Finished',
          'color_hex': '#64748B',
          'defining_quote': 'Start where you are',
          'created_at': '2026-12-26T08:00:00Z',
          'updated_at': '2026-12-26T08:00:00Z',
        },
        {
          'id': 'ver_curr_5',
          'user_id': 'owner',
          'version_number': 5,
          'name': 'V5 - Builder Era',
          'life_stage': 'College',
          'status': 'Current',
          'color_hex': '#2563EB',
          'defining_quote': 'Build once, live forever',
          'created_at': '2026-12-26T08:05:00Z',
          'updated_at': '2026-12-26T08:05:00Z',
        },
      ],
      'taste_history': [
        {
          'id': 'taste_wm_2013',
          'user_id': 'owner',
          'subject': 'The Secret Life of Walter Mitty (2013)',
          'category': 'Movie',
          'preference_status': 'favourite',
          'notes': 'Cinematography & courage',
          'created_at': '2026-12-26T08:10:00Z',
          'updated_at': '2026-12-26T08:10:00Z',
        },
        {
          'id': 'taste_atomic',
          'user_id': 'owner',
          'subject': 'Atomic Habits',
          'category': 'Book',
          'preference_status': 'enjoyed',
          'notes': '1% better daily',
          'created_at': '2026-12-26T08:12:00Z',
          'updated_at': '2026-12-26T08:12:00Z',
        },
      ],
    });

    expect(await syncSvc.isTwoPillarCacheEmptyForTest(), isTrue);

    await syncSvc.applyRemoteChangesForTest({
      'life_memories': [
        {
          'id': 'mem_happy_thing_1',
          'user_id': 'owner',
          'memory_type': 'happiness',
          'title': 'Morning Filter Coffee',
          'content': 'Quiet sunrise cup',
          'date_precision': 'thing',
          'life_version_id': 'ver_curr_5',
          'created_at': '2026-12-26T08:15:00Z',
          'updated_at': '2026-12-26T08:15:00Z',
        },
        {
          'id': 'mem_happy_place_1',
          'user_id': 'owner',
          'memory_type': 'happiness',
          'title': 'Quiet Corner Library',
          'content': 'Deep focus spot',
          'date_precision': 'place',
          'life_version_id': 'ver_curr_5',
          'created_at': '2026-12-26T08:16:00Z',
          'updated_at': '2026-12-26T08:16:00Z',
        },
        {
          'id': 'mem_happy_place_legacy',
          'user_id': 'owner',
          'memory_type': 'happiness_place',
          'title': 'Besant Nagar Beach',
          'content': 'Evening breeze walk',
          'date_precision': 'confirmed',
          'life_version_id': 'ver_curr_5',
          'created_at': '2026-12-26T08:17:00Z',
          'updated_at': '2026-12-26T08:17:00Z',
        },
      ],
      'library_items': [
        {
          'id': 'lib_walter_mitty',
          'media_type': 'movie',
          'title': 'The Secret Life of Walter Mitty',
          'creator': 'Ben Stiller',
          'status': 'completed',
          'rating': 10,
          'release_year': '2013',
          'created_at': '2026-12-26T08:20:00Z',
          'updated_at': '2026-12-26T08:20:00Z',
        },
      ],
    });

    expect(await syncSvc.isTwoPillarCacheEmptyForTest(), isFalse);

    final versions = await db.select(db.lifeVersions).get();
    final currentVersions = versions
        .where((v) => v.status.trim().toLowerCase() == 'current')
        .toList();
    final pastVersions = versions
        .where((v) => v.status.trim().toLowerCase() != 'current')
        .toList();
    expect(currentVersions.map((v) => v.name), ['V5 - Builder Era']);
    expect(pastVersions.map((v) => v.name), ['V1 - Foundation']);

    final memories = await db.select(db.lifeMemories).get();
    final happyThings = memories
        .where((m) => m.memoryType == 'happiness' && m.datePrecision != 'place')
        .toList();
    final happyPlaces = memories
        .where((m) =>
            (m.memoryType == 'happiness' && m.datePrecision == 'place') ||
            m.memoryType == 'happiness_place')
        .toList();
    expect(happyThings.map((m) => m.title), ['Morning Filter Coffee']);
    expect(happyPlaces.map((m) => m.title),
        containsAll(['Quiet Corner Library', 'Besant Nagar Beach']));
  });

  test('Taste and Library linking normalizes parenthetical years and persists via LibraryRepository', () async {
    String normKey(String s) =>
        s.replaceAll(RegExp(r'\s*\([^)]*\)\s*$'), '').trim().toLowerCase();

    final prefs = await SharedPreferences.getInstance();
    final syncSvc = MithDbSyncService(db: db, prefs: prefs);
    final libRepo = LibraryRepository(db);

    await syncSvc.applyRemoteChangesForTest({
      'taste_history': [
        {
          'id': 'taste_wm_year',
          'user_id': 'owner',
          'subject': 'The Secret Life of Walter Mitty (2013)',
          'category': 'Movie',
          'preference_status': 'favourite',
          'created_at': '2026-12-26T09:00:00Z',
          'updated_at': '2026-12-26T09:00:00Z',
        },
        {
          'id': 'taste_book_atomic',
          'user_id': 'owner',
          'subject': 'Atomic Habits',
          'category': 'Book',
          'preference_status': 'enjoyed',
          'created_at': '2026-12-26T09:01:00Z',
          'updated_at': '2026-12-26T09:01:00Z',
        },
      ],
      'library_items': [
        {
          'id': 'lib_wm_clean',
          'media_type': 'movie',
          'title': 'The Secret Life of Walter Mitty',
          'creator': 'Ben Stiller',
          'status': 'completed',
          'rating': 10,
          'release_year': '2013',
          'created_at': '2026-12-26T09:05:00Z',
          'updated_at': '2026-12-26T09:05:00Z',
        },
      ],
    });

    // Save Atomic Habits from Taste into Library via LibraryRepository.saveItem
    final savedLibId = await libRepo.saveItem(
      mediaType: 'book',
      title: 'Atomic Habits',
      creator: 'James Clear',
      status: 'completed',
      rating: 9,
      notes: 'Linked from MithNicle Taste',
    );

    final tastes = await db.select(db.tasteHistory).get();
    final items = await db.select(db.libraryItems).get();
    final libraryByKey = {for (final i in items) normKey(i.title): i};

    expect(libraryByKey[normKey(tastes.firstWhere((t) => t.id == 'taste_wm_year').subject)]?.id,
        'lib_wm_clean');
    expect(libraryByKey[normKey('Atomic Habits')]?.rating, 9);

    final outgoing = await syncSvc.collectLocalChangesForTest();
    final pushedLibIds = (outgoing['library_items'] ?? []).map((r) => r['id']).toSet();
    final pushedTasteIds = (outgoing['taste_history'] ?? []).map((r) => r['id']).toSet();
    expect(pushedLibIds, contains(savedLibId));
    expect(pushedTasteIds, containsAll(['taste_wm_year', 'taste_book_atomic']));
  });
}
