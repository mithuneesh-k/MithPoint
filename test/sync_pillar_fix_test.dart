import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mithpoint/core/database/app_database.dart';
import 'package:mithpoint/core/services/mithdb_sync_service.dart';
import 'package:mithpoint/core/widgets/mith_glossy_ui.dart';
import 'package:mithpoint/core/widgets/pillar_radar_card.dart';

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
}
