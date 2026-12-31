import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mithpoint/core/database/app_database.dart';
import 'package:mithpoint/core/events/activity_repository.dart';
import 'package:mithpoint/core/providers/core_providers.dart';
import 'package:mithpoint/core/providers/module_providers.dart';
import 'package:mithpoint/core/services/mithdb_sync_service.dart';
import 'package:mithpoint/core/widgets/mith_glossy_ui.dart';
import 'package:mithpoint/core/widgets/pillar_radar_card.dart';
import 'package:mithpoint/features/habits/data/habits_repository.dart';
import 'package:mithpoint/features/habits/presentation/habit_form_sheet.dart';
import 'package:mithpoint/features/people/data/people_repository.dart';

void main() {
  late AppDatabase db;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  test('Sync savepoints preserve goals and current version even with orphan FK & secondary unique conflicts', () async {
    final prefs = await SharedPreferences.getInstance();
    final syncSvc = MithDbSyncService(db: db, prefs: prefs);
    final now = DateTime.now().toUtc();

    // Seed local habit & completion with a local UUID, plus local contact tag 'Family'
    await db.into(db.habits).insert(
          HabitsCompanion.insert(
            id: 'hab_water',
            name: 'Drink Water',
            categoryName: const Value('Health'),
            createdAt: now,
            updatedAt: now,
          ),
        );
    await db.into(db.habitCompletions).insert(
          HabitCompletionsCompanion.insert(
            id: 'local_hcomp_uuid',
            habitId: 'hab_water',
            dateKey: '2026-12-27',
            completedAt: now,
            updatedAt: Value(now),
          ),
        );
    await db.into(db.contactTags).insert(
          ContactTagsCompanion.insert(
            id: 'local_tag_vip',
            name: 'MithOS VIP',
            createdAt: now,
          ),
        );

    final applied = await syncSvc.applyRemoteChangesForTest({
      'life_versions': [
        {
          'id': 'lv_05_kill_me_years',
          'user_id': 'owner',
          'version_number': 5,
          'name': 'Kill Me Years',
          'status': 'Finished',
          'created_at': '2026-12-26T00:00:00Z',
          'updated_at': '2026-12-26T00:00:00Z',
        },
        {
          'id': 'lver_builder',
          'user_id': 'owner',
          'version_number': 6,
          'name': 'The Builder',
          'status': 'current',
          'created_at': '2026-12-27T00:00:00Z',
          'updated_at': '2026-12-27T00:00:00Z',
        },
      ],
      'goals': [
        {
          'id': 'goal_child_2',
          'user_id': 'owner',
          'name': 'Grandchild Action',
          'parent_goal_id': 'goal_child_1',
          'quest_pillar': 'goal',
          'pillar': 'Career',
          'status': 'active',
          'created_at': '2026-12-27T00:00:00Z',
          'updated_at': '2026-12-27T00:00:00Z',
        },
        {
          'id': 'goal_root_miyuld',
          'user_id': 'owner',
          'name': 'MIYULD',
          'parent_goal_id': null,
          'quest_pillar': 'goal',
          'pillar': 'Career',
          'status': 'active',
          'created_at': '2026-12-27T00:00:00Z',
          'updated_at': '2026-12-27T00:00:00Z',
        },
        {
          'id': 'goal_child_1',
          'user_id': 'owner',
          'name': 'Learn Business',
          'parent_goal_id': 'goal_root_miyuld',
          'quest_pillar': 'goal',
          'pillar': 'Career',
          'status': 'active',
          'created_at': '2026-12-27T00:00:00Z',
          'updated_at': '2026-12-27T00:00:00Z',
        },
        {
          'id': 'goal_orphan_child',
          'user_id': 'owner',
          'name': 'Register MIYULD',
          'parent_goal_id': 'goal_siethub_deleted',
          'quest_pillar': 'goal',
          'pillar': 'Career',
          'status': 'active',
          'created_at': '2026-12-27T00:00:00Z',
          'updated_at': '2026-12-27T00:00:00Z',
        },
      ],
      // Orphaned milestone pointing to a deleted goal must NOT roll back goals or life_versions!
      'goal_milestones': [
        {
          'id': 'act_orphan',
          'user_id': 'owner',
          'goal_id': 'goal_siethub_deleted',
          'title': 'Deleted Parent Milestone',
          'created_at': '2026-12-26T00:00:00Z',
          'updated_at': '2026-12-26T00:00:00Z',
        },
      ],
      // Secondary unique key collision on (habit_id, date_key) and contact_tags.name
      'habit_completions': [
        {
          'id': 'remote_hcomp_id',
          'habit_id': 'hab_water',
          'date_key': '2026-12-27',
          'completed_at': '2026-12-27T08:00:00Z',
          'count': 1,
          'progress_value': 1,
          'updated_at': '2026-12-27T08:00:00Z',
        },
      ],
      'contact_tags': [
        {
          'id': 'remote_tag_vip',
          'name': 'MithOS VIP',
          'created_at': '2026-12-27T00:00:00Z',
          'updated_at': '2026-12-27T00:00:00Z',
        },
      ],
    });

    expect(applied, greaterThanOrEqualTo(8));
    final versions = await db.select(db.lifeVersions).get();
    expect(versions.any((v) => v.name == 'The Builder' && v.status == 'current'), isTrue);

    final goals = await db.select(db.goals).get();
    expect(goals.length, 4);
    expect(goals.any((g) => g.name == 'Register MIYULD'), isTrue);

    final hComps = await db.select(db.habitCompletions).get();
    expect(hComps.length, 1);
    expect(hComps.single.id, 'remote_hcomp_id');

    final tags = (await db.select(db.contactTags).get())
        .where((t) => t.name == 'MithOS VIP')
        .toList();
    expect(tags.length, 1);
    expect(tags.single.id, 'remote_tag_vip');
  });

  test('Pillar resolver ignores Daily Note substring ai and scales single events without hitting 100%', () async {
    expect(MithPillars.resolveFromName('Daily Note'), isNull);
    expect(MithPillars.resolveFromName('AI'), 'Career');
    expect(MithPillars.resolveFromName('DSA'), 'Career');

    final now = DateTime.now().toUtc();
    final todayKey =
        '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    await db.into(db.journalEntries).insert(
          JournalEntriesCompanion.insert(
            id: 'je_daily_only',
            dateKey: todayKey,
            title: const Value('Daily Note'),
            tagsJson: const Value('["Daily Note"]'),
            createdAt: now,
            updatedAt: now,
          ),
        );

    final statsZero = await PillarAnalyticsEngine.compute(db, period: 'week');
    final careerZero = statsZero.firstWhere((s) => s.meta.name == 'Career');
    expect(careerZero.journalCount, 0);
    expect(careerZero.normalizedScore, 0);

    // Log 1 actual Career journal tag: should score 20% against 50pt weekly baseline, not 100%
    await db.into(db.journalEntries).insert(
          JournalEntriesCompanion.insert(
            id: 'je_career_one',
            dateKey: todayKey,
            title: const Value('Coding'),
            tagsJson: const Value('["Coding"]'),
            createdAt: now,
            updatedAt: now,
          ),
        );

    final statsOne = await PillarAnalyticsEngine.compute(db, period: 'week');
    final careerOne = statsOne.firstWhere((s) => s.meta.name == 'Career');
    expect(careerOne.journalCount, 1);
    expect(careerOne.normalizedScore, 20);
  });

  test('2027 clean slate wipes Finance/Journal/Contacts locally while preserving MithNicle/MithQuest and healing missing current version & happiness', () async {
    final prefs = await SharedPreferences.getInstance();
    final syncSvc = MithDbSyncService(db: db, prefs: prefs);
    final now = DateTime.now().toUtc();

    // Simulate older local cache: past version only + non-happiness memory only + 2026 finance/journal/contact rows
    await syncSvc.applyRemoteChangesForTest({
      'financial_accounts': [
        {
          'id': 'acc_obsidian_default',
          'name': 'Primary Bank',
          'initial_balance_minor': 50000,
          'is_default': true,
          'created_at': '2026-12-25T18:00:00Z',
          'updated_at': '2026-12-25T18:00:00Z',
        },
        {
          'id': 'acc_temp_extra',
          'name': 'Temp Cash',
          'initial_balance_minor': 1000,
          'created_at': '2026-12-25T18:00:00Z',
          'updated_at': '2026-12-25T18:00:00Z',
        },
      ],
      'transactions': [
        {
          'id': 'tx_2026',
          'account_id': 'acc_obsidian_default',
          'amount_minor': 2500,
          'type': 'expense',
          'title': '2026 Tea',
          'occurred_at': '2026-12-25T18:00:00Z',
          'date_key': '2026-12-25',
          'created_at': '2026-12-25T18:00:00Z',
          'updated_at': '2026-12-25T18:00:00Z',
        },
      ],
      'journal_entries': [
        {
          'id': 'j_2026',
          'date_key': '2026-12-25',
          'title': '2026 Note',
          'created_at': '2026-12-25T18:00:00Z',
          'updated_at': '2026-12-25T18:00:00Z',
        },
      ],
      'contacts': [
        {
          'id': 'c_2026',
          'full_name': 'Old Contact',
          'created_at': '2026-12-25T18:00:00Z',
          'updated_at': '2026-12-25T18:00:00Z',
        },
      ],
      'goals': [
        {
          'id': 'g_keep',
          'name': 'Build MithOS',
          'quest_pillar': 'goal',
          'pillar': 'Career',
          'created_at': '2026-12-26T12:00:00Z',
          'updated_at': '2026-12-26T12:00:00Z',
        },
      ],
      'life_versions': [
        {
          'id': 'lv_05',
          'version_number': 5,
          'name': 'Kill Me Years',
          'status': 'Finished',
          'created_at': '2026-12-25T18:00:00Z',
          'updated_at': '2026-12-27T16:46:00Z',
        },
      ],
      'taste_history': [
        {
          'id': 't_keep',
          'subject': 'Ikigai',
          'category': 'Book',
          'preference_status': 'favourite',
          'created_at': '2026-12-25T18:00:00Z',
          'updated_at': '2026-12-25T18:00:00Z',
        },
      ],
      'life_memories': [
        {
          'id': 'mem_old',
          'memory_type': 'memory',
          'title': 'Past School Memory',
          'created_at': '2026-12-25T18:00:00Z',
          'updated_at': '2026-12-25T18:00:00Z',
        },
      ],
    });

    // Missing 'current' version and 'happiness' items must trigger two-pillar self-heal pull!
    expect(await syncSvc.isTwoPillarCacheEmptyForTest(), isTrue);

    // Execute clean slate
    await syncSvc.applyLocalCleanSlate(MithDbSyncService.defaultCleanSlateEpoch);
    expect(await db.select(db.transactions).get(), isEmpty);
    expect(await db.select(db.journalEntries).get(), isEmpty);
    expect(await db.select(db.contacts).get(), isEmpty);
    final accs = await db.select(db.financialAccounts).get();
    expect(accs.length, 1);
    expect(accs.single.initialBalanceMinor, 0);

    // MithNicle & MithQuest must still be completely intact!
    expect((await db.select(db.goals).get()).single.name, 'Build MithOS');
    expect((await db.select(db.tasteHistory).get()).single.subject, 'Ikigai');

    // Sync exact NeonDB shape for V6 Current Version & Happiness items
    await syncSvc.applyRemoteChangesForTest({
      'life_versions': [
        {
          'id': 'lver_79d669e5-4d8d-43da-9c5c-85ca1538e6c2',
          'user_id': 'owner',
          'version_number': 6,
          'name': 'The Builder',
          'start_age': 17,
          'end_age': null,
          'life_stage': 'College',
          'status': 'current',
          'color_hex': '#2563EB',
          'defining_quote': 'Building from ground up, from scratch',
          'essence_quote': '',
          'narrative_json': {},
          'source_path': '',
          'revision': 1,
          'created_at': now.toIso8601String(),
          'updated_at': now.toIso8601String(),
        },
      ],
      'life_memories': [
        {
          'id': 'hpy_2a1a350c-ba12-4f75-85e1-d896364845e6',
          'user_id': 'owner',
          'memory_type': 'happiness',
          'title': 'A Sitcom episode',
          'content': '',
          'event_date': '2026-12-26',
          'date_precision': 'thing',
          'life_version_id': 'lver_79d669e5-4d8d-43da-9c5c-85ca1538e6c2',
          'source_journal_id': null,
          'linked_goal_id': null,
          'is_sensitive': false,
          'hide_from_timeline': false,
          'allow_ai': true,
          'source_path': '',
          'revision': 1,
          'created_at': '2026-12-26T12:04:22.870000Z',
          'updated_at': '2026-12-26T12:04:22.870000Z',
        },
      ],
    });

    final allVers = await db.select(db.lifeVersions).get();
    expect(
      allVers.where((v) => v.status.trim().toLowerCase() == 'current').single.name,
      'The Builder',
    );
    final allHappy = (await db.select(db.lifeMemories).get())
        .where((m) => m.memoryType == 'happiness')
        .toList();
    expect(allHappy.map((m) => m.title), ['A Sitcom episode']);
    expect(prefs.getString('mithdb_clean_slate_epoch'), MithDbSyncService.defaultCleanSlateEpoch);
  });

  test('People extended fields & labeled entries persist and sync cleanly', () async {
    final repo = PeopleRepository(db);
    final cid = await repo.saveContact(
      fullName: 'Lithika DB',
      firstName: 'Lithika',
      lastName: 'DB',
      school: 'VVK',
      college: 'SIET',
      department: 'CSE - C',
      rollNumber: '25CS127',
      hometown: 'Tiruppur',
      customFields: const {'Academic Marks': '10th: 465', 'Role': 'Student'},
      phones: const ['+918870245363'],
    );
    final saved = await (db.select(db.contacts)..where((c) => c.id.equals(cid))).getSingle();
    expect(saved.department, 'CSE - C');
    expect(saved.rollNumber, '25CS127');
    expect(saved.hometown, 'Tiruppur');
    expect(
      PeopleRepository.decodeCustomFields(saved.customFieldsJson),
      {'Academic Marks': '10th: 465', 'Role': 'Student'},
    );

    const labeledJson = '[{"label":"Mobile","value":"+91 80722 93223"},{"label":"Home","value":"978-835-2636"}]';
    expect(
      PeopleRepository.decodeStringList(labeledJson),
      ['+91 80722 93223', '978-835-2636'],
    );
    expect(
      PeopleRepository.decodeLabeledEntries(labeledJson, 'Mobile').map((e) => '${e.label}:${e.value}').toList(),
      ['Mobile:+91 80722 93223', 'Home:978-835-2636'],
    );
  });

  test('Habits delete single, batch & queue sync tombstones while protecting water habit', () async {
    final prefs = await SharedPreferences.getInstance();
    final syncSvc = MithDbSyncService(db: db, prefs: prefs);
    final actRepo = ActivityRepository(db);
    final habitsRepo = HabitsRepository(db: db, activityRepo: actRepo);

    final h1 = await habitsRepo.createHabit(name: 'Morning Run', categoryName: 'Body');
    final h2 = await habitsRepo.createHabit(name: 'Deep Work', categoryName: 'Career');

    // Default DB seeding already creates habit_water_target
    final deletedCount = await habitsRepo.deleteHabitsBatch([h1, HabitsRepository.waterHabitId]);
    expect(deletedCount, 1);
    final remaining = await db.select(db.habits).get();
    expect(remaining.any((h) => h.id == h1), isFalse);
    expect(remaining.any((h) => h.id == h2), isTrue);
    expect(remaining.any((h) => h.id == HabitsRepository.waterHabitId), isTrue);

    await habitsRepo.deleteHabit(h2);
    final afterSingle = await db.select(db.habits).get();
    expect(afterSingle.any((h) => h.id == h2), isFalse);
    expect(afterSingle.any((h) => h.id == HabitsRepository.waterHabitId), isTrue);

    final outgoing = await syncSvc.collectLocalChangesForTest();
    final tombIds = (outgoing['habits'] ?? [])
        .where((r) => r['deleted_at'] != null)
        .map((r) => r['id'])
        .toSet();
    expect(tombIds, containsAll([h1, h2]));
    expect(tombIds.contains(HabitsRepository.waterHabitId), isFalse);
  });

  testWidgets('HabitFormSheet shows Delete Habit button and confirms deletion', (tester) async {
    final prefs = await SharedPreferences.getInstance();
    late Habit h2Row;
    late HabitsRepository habitsRepo;
    await tester.runAsync(() async {
      final actRepo = ActivityRepository(db);
      habitsRepo = HabitsRepository(db: db, activityRepo: actRepo);
      final h2 = await habitsRepo.createHabit(name: 'Deep Work', categoryName: 'Career');
      h2Row = await (db.select(db.habits)..where((h) => h.id.equals(h2))).getSingle();
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          appDatabaseProvider.overrideWithValue(db),
          habitsRepositoryProvider.overrideWithValue(habitsRepo),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () => showModalBottomSheet<void>(
                  context: ctx,
                  isScrollControlled: true,
                  builder: (_) => HabitFormSheet(existing: h2Row),
                ),
                child: const Text('Open Form'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Open Form'));
    await tester.pumpAndSettle();

    final delBtn = find.text('Delete Habit');
    expect(delBtn, findsOneWidget);
    await tester.ensureVisible(delBtn);
    await tester.tap(delBtn);
    await tester.pumpAndSettle();

    expect(find.text('Delete Habit?'), findsOneWidget);
    await tester.tap(find.text('Delete'));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 150));
    });
    await tester.pumpAndSettle();

    late List<Habit> afterFormDelete;
    await tester.runAsync(() async {
      afterFormDelete = await (db.select(db.habits)..where((h) => h.id.equals(h2Row.id))).get();
    });
    expect(afterFormDelete, isEmpty);

    // Unmount widget tree and flush Drift's zero-duration StreamQueryStore markAsClosed timer
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));
  });
}
