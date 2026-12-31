import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../database/app_database.dart';

enum MithDbSyncState { idle, waking, syncing, synced, offline, error }

class MithDbSyncResult {
  const MithDbSyncResult({
    required this.state,
    this.message,
    this.pushedCount = 0,
    this.pulledCount = 0,
    this.syncedAt,
  });

  final MithDbSyncState state;
  final String? message;
  final int pushedCount;
  final int pulledCount;
  final DateTime? syncedAt;
}

/// Offline-first delta sync service between local Drift SQLite and MithDB (Render + NeonDB).
///
/// Designed for Render Free + NeonDB Free:
/// - Never blocks local reads/writes (Drift remains primary).
/// - Uses a 60s timeout + `/health` wake-up ping to absorb Render's 15-min cold start.
/// - No background polling; syncs only on app open, debounced saves, or manual trigger.
class MithDbSyncService {
  MithDbSyncService({
    required this.db,
    required this.prefs,
    FlutterSecureStorage? secureStorage,
    http.Client? httpClient,
  })  : _secureStorage = secureStorage ?? const FlutterSecureStorage(),
        _http = httpClient ?? http.Client();

  final AppDatabase db;
  final SharedPreferences prefs;
  final FlutterSecureStorage _secureStorage;
  final http.Client _http;

  static const String defaultBaseUrl = 'https://mithos-backend.onrender.com';

  static const _kBaseUrlKey = 'mithdb_api_base_url';
  static const _kJwtKey = 'mithdb_jwt_token';
  static const _kEmailKey = 'mithdb_user_email';
  static const _kLastPulledAtKey = 'mithdb_last_pulled_at';
  static const _kLastPushedAtKey = 'mithdb_last_pushed_at';
  static const _kPasswordVerifiedKey = 'mithdb_password_verified';
  static const _kTokenWeekKey = 'mithdb_token_week_key';
  static const _kSyncSchemaGenKey = 'mithdb_sync_schema_gen';
  static const _kCleanSlateEpochKey = 'mithdb_clean_slate_epoch';
  static const String defaultCleanSlateEpoch = '2027_cfj_v1';
  static const int _currentSyncSchemaGen = 21;
  static const _syncTimeout = Duration(seconds: 60);

  bool _isSyncing = false;
  bool _pendingImmediateSync = false;
  bool _checkedTwoPillarHealth = false;
  DateTime? _lastAttemptAt;
  Timer? _debounceTimer;
  Timer? _coldStartRetryTimer;
  Timer? _freshnessTimer;
  String? _lastEventCursor;
  final StreamController<MithDbSyncResult> _statusCtrl =
      StreamController<MithDbSyncResult>.broadcast();
  MithDbSyncResult _currentStatus =
      const MithDbSyncResult(state: MithDbSyncState.idle);

  Stream<MithDbSyncResult> get statusStream => _statusCtrl.stream;
  MithDbSyncResult get currentStatus => _currentStatus;

  void _emit(MithDbSyncResult res) {
    _currentStatus = res;
    if (!_statusCtrl.isClosed) _statusCtrl.add(res);
  }

  /// Schedule a debounced background sync after any local database write.
  void scheduleSync() {
    _debounceTimer?.cancel();
    var delay = const Duration(seconds: 2);
    if (_lastAttemptAt != null) {
      final elapsed = DateTime.now().difference(_lastAttemptAt!);
      const cooldown = Duration(seconds: 15);
      if (elapsed < cooldown) {
        final remaining = cooldown - elapsed + const Duration(milliseconds: 200);
        if (remaining > delay) delay = remaining;
      }
    }
    _debounceTimer = Timer(delay, () async {
      if (_isSyncing) {
        scheduleSync();
        return;
      }
      if (!await hasSession()) return;
      await syncNow();
    });
  }

  /// Immediately sync local changes to NeonDB, bypassing the 15s cooldown.
  /// If a sync is already in flight, queues a follow-up sync right after it completes.
  Future<void> triggerImmediateSync() async {
    _debounceTimer?.cancel();
    if (_isSyncing) {
      _pendingImmediateSync = true;
      return;
    }
    if (!await hasSession()) return;
    await syncNow(force: true);
  }

  /// Syncable SQLite tables matching `mithos-backend/app/routers/sync.py`.
  static const List<String> syncTables = [
    'contacts',
    'contact_tags',
    'contact_relationships',
    'journal_contact_links',
    'journal_entries',
    'journal_attachments',
    'journal_templates',
    'financial_accounts',
    'finance_categories',
    'savings_goals',
    'transactions',
    'budgets',
    'habits',
    'habit_completions',
    'habit_scorecard',
    'places',
    'tasks',
    'life_categories',
    'focus_sessions',
    'calendar_events',
    'learning_resources',
    'food_presets',
    'daily_food_logs',
    'clothing_items',
    'daily_clothing_logs',
    'activity_events',
    'knowledge_categories',
    'library_items',
    'mithquest_items',
    'journal_playlist',
    'playlist_presets',
    'journal_revisions',
    'person_interactions',
    'person_followups',
    'knowledge_notes',
    'learning_sources',
    'library_collections',
    'app_tags',
    'health_issues',
    'fitness_plans',
    'health_records',
    'goals',
    'goal_milestones',
    'goal_relationships',
    'life_versions',
    'taste_history',
    'travel_history',
    'life_memories',
    'reviews',
    'automation_rules',
  ];

  static const Set<String> _boolColumns = {
    'is_archived',
    'is_daily_reflection',
    'is_built_in',
    'is_default',
    'is_income',
    'is_hidden',
    'is_completed',
    'is_subscription',
    'is_system_water',
    'is_group_parent',
    'is_active_recurring',
    'has_definite_end',
    'is_all_day',
    'has_reminder',
    'is_sensitive',
    'hide_from_timeline',
    'allow_ai',
    'auto_complete',
    'streak_paused',
    'is_enabled',
  };

  static const Set<String> _jsonColumns = {
    'phones_json',
    'emails_json',
    'highlights_json',
    'learnings_json',
    'tags_json',
    'default_tags_json',
    'attendees_json',
    'metadata_json',
    'social_links_json',
    'addresses_json',
    'nicknames_json',
    'important_dates_json',
    'custom_fields_json',
    'linked_habit_ids_json',
    'exercises_json',
    'source_config_json',
    'narrative_json',
    'stats_snapshot_json',
    'reflections_json',
    'loose_ends_json',
    'objectives_json',
    'subtasks_json',
    'jar_logs_json',
    'connected_goal_ids_json',
    'actions_json',
    'milestones_json',
    'metrics_json',
    'needles_json',
    'people_ids_json',
    'categories_json',
    'companion_ids_json',
    'linked_contact_ids_json',
    'linked_version_ids_json',
    'linked_quest_ids_json',
    'category_ids_json',
    'selected_days_json',
    'condition_json',
    'action_config_json',
  };

  static const Set<String> _jsonObjectColumns = {
    'metadata_json',
    'social_links_json',
    'custom_fields_json',
    'source_config_json',
    'narrative_json',
    'stats_snapshot_json',
    'reflections_json',
    'condition_json',
    'action_config_json',
  };

  static const Set<String> _dateTimeColumns = {
    'created_at',
    'updated_at',
    'deleted_at',
    'occurred_at',
    'next_occurrence_at',
    'target_date',
    'start_date',
    'end_date',
    'completed_at',
    'due_date',
    'started_at',
    'ended_at',
    'start_time',
    'end_time',
    'synced_at',
    'last_contacted',
  };

  String get baseUrl {
    final saved = prefs.getString(_kBaseUrlKey);
    if (saved == null || saved.trim().isEmpty) return defaultBaseUrl;
    return saved;
  }

  String? get connectedEmail => prefs.getString(_kEmailKey);

  String get currentWeekKey => _currentWeekKey();

  bool get isWeeklyPasswordVerifiedSync =>
      (prefs.getBool(_kPasswordVerifiedKey) ?? false) &&
      prefs.getString(_kTokenWeekKey) == _currentWeekKey();

  String _currentWeekKey() {
    final now = DateTime.now();
    final monday = now.subtract(Duration(days: now.weekday - 1));
    final y = monday.year.toString().padLeft(4, '0');
    final m = monday.month.toString().padLeft(2, '0');
    final d = monday.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  Future<bool> hasSession() async {
    final jwt = await _secureStorage.read(key: _kJwtKey);
    if (jwt == null || jwt.isEmpty) return false;
    final pwVerified = prefs.getBool(_kPasswordVerifiedKey) ?? false;
    final savedWeek = prefs.getString(_kTokenWeekKey);
    if (!pwVerified || savedWeek != _currentWeekKey()) {
      // Weekly security reset or missing password verification: clear token.
      await _secureStorage.delete(key: _kJwtKey);
      await prefs.setBool(_kPasswordVerifiedKey, false);
      return false;
    }
    return true;
  }

  Future<void> invalidateWeeklySession() async {
    await _secureStorage.delete(key: _kJwtKey);
    await prefs.setBool(_kPasswordVerifiedKey, false);
    await prefs.remove(_kTokenWeekKey);
  }

  Future<void> signOut() async {
    await _secureStorage.delete(key: _kJwtKey);
    await prefs.setBool(_kPasswordVerifiedKey, false);
    await prefs.remove(_kTokenWeekKey);
    await prefs.remove(_kEmailKey);
  }

  Future<void> setBaseUrl(String url) async {
    final normalized = url.trim().replaceAll(RegExp(r'/+$'), '');
    await prefs.setString(_kBaseUrlKey, normalized);
  }

  DateTime? get lastSyncedAt {
    final raw = prefs.getString(_kLastPulledAtKey);
    return raw == null ? null : DateTime.tryParse(raw);
  }

  Future<String?> readJwt() => _secureStorage.read(key: _kJwtKey);

  /// Poll `/api/v1/events/since` in foreground for live MithHQ ↔ MithPoint freshness.
  void startForegroundFreshnessPolling() {
    _freshnessTimer?.cancel();
    _freshnessTimer = Timer.periodic(const Duration(seconds: 25), (_) async {
      if (_isSyncing || !await hasSession()) return;
      final url = baseUrl;
      final jwt = await _secureStorage.read(key: _kJwtKey);
      if (url.isEmpty || jwt == null || jwt.isEmpty) return;
      try {
        final uri = _lastEventCursor != null
            ? Uri.parse('$url/api/v1/events/since?since=${Uri.encodeComponent(_lastEventCursor!)}')
            : Uri.parse('$url/api/v1/events/since?limit=1');
        final resp = await _http
            .get(uri, headers: {'Authorization': 'Bearer $jwt'})
            .timeout(const Duration(seconds: 15));
        if (resp.statusCode != 200) return;
        final body = jsonDecode(resp.body) as Map<String, dynamic>;
        final events = (body['events'] as List<dynamic>?) ?? const [];
        final srvTime = body['server_time'] as String?;
        final hadCursor = _lastEventCursor != null;
        if (srvTime != null) _lastEventCursor = srvTime;
        if (hadCursor && events.isNotEmpty) {
          await syncNow(force: true);
        }
      } catch (_) {}
    });
  }

  void stopForegroundFreshnessPolling() {
    _freshnessTimer?.cancel();
    _freshnessTimer = null;
  }

  /// Fire-and-forget wake-up ping so Render Free starts booting in the background.
  Future<void> wakeServer() async {
    final url = baseUrl;
    if (url.isEmpty) return;
    try {
      await _http.get(Uri.parse('$url/health')).timeout(_syncTimeout);
    } catch (_) {
      // Offline or still booting — safe to ignore.
    }
  }

  /// Authenticate using the MithOS password (`POST /v1/auth/password`).
  Future<({bool ok, bool serverRejected, String? error})>
      authenticateWithPasswordDetailed(String password) async {
    final url = baseUrl;
    if (url.isEmpty || password.isEmpty) {
      return (ok: false, serverRejected: false, error: 'Enter MithDB password.');
    }

    try {
      final resp = await _http
          .post(
            Uri.parse('$url/v1/auth/password'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'password': password, 'client': 'mithpoint'}),
          )
          .timeout(_syncTimeout);

      if (resp.statusCode == 401 || resp.statusCode == 403 || resp.statusCode == 429) {
        String msg = 'Incorrect MithDB database password.';
        try {
          final b = jsonDecode(resp.body) as Map<String, dynamic>;
          if (b['detail'] != null) msg = b['detail'].toString();
        } catch (_) {}
        return (ok: false, serverRejected: true, error: msg);
      }

      if (resp.statusCode != 200) {
        return (
          ok: false,
          serverRejected: false,
          error: 'Server returned ${resp.statusCode}.'
        );
      }

      final body = jsonDecode(resp.body) as Map<String, dynamic>;
      final token = body['access_token'] as String?;
      final email = body['email'] as String?;
      if (token == null || token.isEmpty) {
        return (ok: false, serverRejected: false, error: 'Empty session token.');
      }

      await _secureStorage.write(key: _kJwtKey, value: token);
      await prefs.setBool(_kPasswordVerifiedKey, true);
      await prefs.setString(_kTokenWeekKey, _currentWeekKey());
      if (email != null && email.isNotEmpty) {
        await prefs.setString(_kEmailKey, email);
      }
      return (ok: true, serverRejected: false, error: null);
    } catch (e) {
      return (
        ok: false,
        serverRejected: false,
        error: 'MithDB server unreachable ($e).',
      );
    }
  }

  /// Authenticate using the MithOS password (`POST /v1/auth/password`).
  Future<bool> authenticateWithPassword(String password) async {
    final res = await authenticateWithPasswordDetailed(password);
    return res.ok;
  }

  /// Set or update the MithOS password in MithDB (`PUT /v1/auth/password`).
  Future<bool> setUniversalPassword(String password) async {
    final url = baseUrl;
    final jwt = await _secureStorage.read(key: _kJwtKey);
    if (url.isEmpty || jwt == null || jwt.isEmpty) return false;

    final resp = await _http
        .put(
          Uri.parse('$url/v1/auth/password'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $jwt',
          },
          body: jsonEncode({'password': password}),
        )
        .timeout(_syncTimeout);
    return resp.statusCode == 200;
  }

  /// Clear Finance records, Journal logs, and Contact instances locally without
  /// touching MithNicle, MithQuest, Habits, Knowledge, Library, or Category presets.
  static const List<String> defaultCleanSlateTables = [
    'transactions',
    'budgets',
    'savings_goals',
    'journal_entries',
    'journal_attachments',
    'journal_revisions',
    'journal_playlist',
    'daily_food_logs',
    'daily_clothing_logs',
    'contacts',
    'person_interactions',
    'person_followups',
  ];

  Future<void> applyLocalCleanSlate(
    String targetEpoch, {
    List<String>? tables,
  }) async {
    final targetTables = (tables == null || tables.isEmpty)
        ? defaultCleanSlateTables
        : tables.where(syncTables.contains).toList();
    if (targetTables.isEmpty) return;

    final touched = <TableUpdate>{};
    db.suppressWriteNotifications = true;
    try {
      await db.transaction(() async {
        for (final t in targetTables) {
          final exists = await db
              .customSelect(
                "SELECT name FROM sqlite_master WHERE type='table' AND name=?",
                variables: [Variable.withString(t)],
              )
              .get();
          if (exists.isEmpty) continue;
          await db.customStatement('DELETE FROM $t');
          await db.customStatement(
            'DELETE FROM sync_tombstones WHERE table_name = ?',
            [t],
          );
          touched.add(TableUpdate(t, kind: UpdateKind.delete));
        }

        // Reset finance account balances cleanly while preserving base account structure
        await db.customStatement(
          "UPDATE financial_accounts SET initial_balance_minor = 0, is_archived = 0 "
          "WHERE id IN ('acc_obsidian_default', 'acc_cash_wallet')",
        );
        await db.customStatement(
          "DELETE FROM financial_accounts WHERE id NOT IN ('acc_obsidian_default', 'acc_cash_wallet')",
        );
        await db.customStatement(
          "DELETE FROM sync_tombstones WHERE table_name = 'financial_accounts'",
        );
        touched.add(
          const TableUpdate('financial_accounts', kind: UpdateKind.delete),
        );

        await db.customStatement(
          "DELETE FROM activity_events WHERE source_module IN ('finance', 'journal', 'contacts')",
        );
        touched.add(
          const TableUpdate('activity_events', kind: UpdateKind.delete),
        );
      });
    } finally {
      db.suppressWriteNotifications = false;
      if (touched.isNotEmpty) {
        db.notifyUpdates(touched);
      }
    }

    await prefs.setString(_kCleanSlateEpochKey, targetEpoch);
    await prefs.remove(_kLastPulledAtKey);
    await prefs.remove(_kLastPushedAtKey);
  }

  /// Run a safe offline-first delta sync. Never throws on network/offline errors.
  Future<bool> _isTwoPillarCacheEmpty() async {
    try {
      final versionsRow =
          await db.customSelect('SELECT COUNT(*) AS c FROM life_versions').getSingle();
      final currVerRow = await db
          .customSelect(
            "SELECT COUNT(*) AS c FROM life_versions WHERE LOWER(TRIM(status)) = 'current'",
          )
          .getSingle();
      final tastesRow =
          await db.customSelect('SELECT COUNT(*) AS c FROM taste_history').getSingle();
      final goalsRow =
          await db.customSelect('SELECT COUNT(*) AS c FROM goals').getSingle();
      final memoriesRow =
          await db.customSelect('SELECT COUNT(*) AS c FROM life_memories').getSingle();
      final happyRow = await db
          .customSelect(
            "SELECT COUNT(*) AS c FROM life_memories WHERE memory_type IN ('happiness', 'happiness_thing', 'happiness_place')",
          )
          .getSingle();
      final baseEmpty = goalsRow.read<int>('c') == 0 ||
          versionsRow.read<int>('c') == 0 ||
          tastesRow.read<int>('c') == 0 ||
          memoriesRow.read<int>('c') == 0;
      if (baseEmpty) return true;
      if (!_checkedTwoPillarHealth &&
          (currVerRow.read<int>('c') == 0 || happyRow.read<int>('c') == 0)) {
        _checkedTwoPillarHealth = true;
        return true;
      }
      _checkedTwoPillarHealth = true;
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<MithDbSyncResult> syncNow({
    bool force = false,
    bool fullPull = false,
  }) async {
    final url = baseUrl;
    if (url.isEmpty) {
      return const MithDbSyncResult(
        state: MithDbSyncState.idle,
        message: 'MithDB server URL not configured.',
      );
    }

    if (_isSyncing) {
      return const MithDbSyncResult(
        state: MithDbSyncState.syncing,
        message: 'Sync already in progress.',
      );
    }

    // Cooldown protects NeonDB Free 100 CU-hours/mo cap from rapid-fire retries.
    if (!force &&
        _lastAttemptAt != null &&
        DateTime.now().difference(_lastAttemptAt!) < const Duration(seconds: 15)) {
      return MithDbSyncResult(
        state: MithDbSyncState.idle,
        message: 'Sync skipped (cooldown).',
        syncedAt: lastSyncedAt,
      );
    }

    if (!await hasSession()) {
      return const MithDbSyncResult(
        state: MithDbSyncState.idle,
        message: 'Enter MithOS password to unlock MithDB sync.',
      );
    }

    final jwt = await _secureStorage.read(key: _kJwtKey);
    if (jwt == null || jwt.isEmpty) {
      return const MithDbSyncResult(
        state: MithDbSyncState.idle,
        message: 'Enter MithOS password to unlock MithDB sync.',
      );
    }

    _isSyncing = true;
    _lastAttemptAt = DateTime.now();
    _emit(const MithDbSyncResult(
      state: MithDbSyncState.syncing,
      message: 'Syncing...',
    ));

    try {
      final schemaGen = prefs.getInt(_kSyncSchemaGenKey) ?? 0;
      final savedEpoch = prefs.getString(_kCleanSlateEpochKey);
      if (schemaGen < _currentSyncSchemaGen &&
          savedEpoch != defaultCleanSlateEpoch) {
        await applyLocalCleanSlate(defaultCleanSlateEpoch);
      }

      final twoPillarEmpty = await _isTwoPillarCacheEmpty();
      final forceResetPull =
          fullPull || schemaGen < _currentSyncSchemaGen || twoPillarEmpty;
      final lastPulledAt =
          forceResetPull ? null : prefs.getString(_kLastPulledAtKey);
      final lastPushedAt = prefs.getString(_kLastPushedAtKey);

      final changes = await _collectLocalChanges(sinceIso: lastPushedAt);

      final resp = await _http
          .post(
            Uri.parse('$url/v1/sync'),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $jwt',
            },
            body: jsonEncode({
              'last_pulled_at': lastPulledAt,
              'changes': changes,
            }),
          )
          .timeout(_syncTimeout);

      if (resp.statusCode == 401) {
        await _secureStorage.delete(key: _kJwtKey);
        return const MithDbSyncResult(
          state: MithDbSyncState.error,
          message: 'MithDB session expired. Please sign in again.',
        );
      }

      if (resp.statusCode != 200) {
        return MithDbSyncResult(
          state: MithDbSyncState.error,
          message: 'Sync failed (${resp.statusCode}): ${resp.body}',
        );
      }

      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      final srvEpoch = data['clean_slate_epoch']?.toString();
      final srvTables = (data['clean_slate_tables'] as List<dynamic>?)
          ?.map((e) => e.toString())
          .toList();
      final epochChanged = srvEpoch != null &&
          srvEpoch.isNotEmpty &&
          prefs.getString(_kCleanSlateEpochKey) != srvEpoch;
      if (epochChanged) {
        await applyLocalCleanSlate(srvEpoch, tables: srvTables);
      }

      final serverTime = data['server_time'] as String?;
      final remoteChanges =
          (data['changes'] as Map<String, dynamic>?) ?? const {};
      final appliedCounts =
          (data['applied_counts'] as Map<String, dynamic>?) ?? const {};
      final conflicts =
          (data['conflicts'] as List<dynamic>?) ?? const [];

      final pulledCount = await _applyRemoteChanges(remoteChanges);
      final pushedCount = appliedCounts.values
          .fold<int>(0, (sum, v) => sum + ((v as num?)?.toInt() ?? 0));

      final syncStamp = serverTime ?? DateTime.now().toUtc().toIso8601String();
      if (epochChanged && !forceResetPull) {
        _pendingImmediateSync = true;
      } else {
        await prefs.setString(_kLastPulledAtKey, syncStamp);
        await prefs.setString(_kLastPushedAtKey, syncStamp);
      }
      if (schemaGen < _currentSyncSchemaGen) {
        await prefs.setInt(_kSyncSchemaGenKey, _currentSyncSchemaGen);
      }
      _lastEventCursor ??= syncStamp;

      final conflictNote = conflicts.isEmpty
          ? ''
          : ' (${conflicts.length} conflict${conflicts.length == 1 ? '' : 's'} kept server version)';
      final res = MithDbSyncResult(
        state: MithDbSyncState.synced,
        message: 'Synced $pushedCount up, $pulledCount down.$conflictNote',
        pushedCount: pushedCount,
        pulledCount: pulledCount,
        syncedAt: DateTime.tryParse(syncStamp),
      );
      _emit(res);
      return res;
    } on SocketException {
      final res = MithDbSyncResult(
        state: MithDbSyncState.offline,
        message: 'Offline — saved locally.',
        syncedAt: lastSyncedAt,
      );
      _emit(res);
      return res;
    } on TimeoutException {
      _coldStartRetryTimer?.cancel();
      _coldStartRetryTimer = Timer(const Duration(seconds: 10), () async {
        if (!_isSyncing && await hasSession()) {
          await syncNow(force: true);
        }
      });
      final res = MithDbSyncResult(
        state: MithDbSyncState.offline,
        message: 'Server waking up — retrying in 10s.',
        syncedAt: lastSyncedAt,
      );
      _emit(res);
      return res;
    } catch (e) {
      final res = MithDbSyncResult(
        state: MithDbSyncState.error,
        message: 'Sync error: $e',
        syncedAt: lastSyncedAt,
      );
      _emit(res);
      return res;
    } finally {
      _isSyncing = false;
      if (_pendingImmediateSync) {
        _pendingImmediateSync = false;
        unawaited(syncNow(force: true));
      }
    }
  }

  Future<Map<String, List<Map<String, dynamic>>>> _collectLocalChanges({
    required String? sinceIso,
  }) async {
    final result = <String, List<Map<String, dynamic>>>{};
    final sinceEpochSec = sinceIso == null
        ? null
        : (DateTime.tryParse(sinceIso)?.millisecondsSinceEpoch ?? 0) ~/ 1000;

    for (final table in syncTables) {
      final tableInfo = await db.customSelect('PRAGMA table_info($table)').get();
      if (tableInfo.isEmpty) continue;
      final colMeta = <String, ({String type, bool notNull})>{
        for (final r in tableInfo)
          r.read<String>('name'): (
            type: r.read<String>('type').toUpperCase(),
            notNull: r.read<int>('notnull') == 1,
          ),
      };

      final rows = (sinceEpochSec != null && colMeta.containsKey('updated_at'))
          ? await db
              .customSelect(
                'SELECT * FROM $table WHERE updated_at >= ?',
                variables: [Variable.withInt(sinceEpochSec > 0 ? sinceEpochSec - 1 : 0)],
              )
              .get()
          : await db.customSelect('SELECT * FROM $table').get();

      if (rows.isNotEmpty) {
        result[table] =
            rows.map((r) => _sqliteRowToApi(r.data, colMeta)).toList();
      }
    }

    // Include composite-PK tables (contact_tag_links, library_collection_items, entity_tags)
    for (final compTable in const [
      'contact_tag_links',
      'library_collection_items',
      'entity_tags',
    ]) {
      final info =
          await db.customSelect('PRAGMA table_info($compTable)').get();
      if (info.isEmpty) continue;
      final compRows = sinceEpochSec != null
          ? await db
              .customSelect(
                'SELECT * FROM $compTable WHERE updated_at >= ?',
                variables: [Variable.withInt(sinceEpochSec > 0 ? sinceEpochSec - 1 : 0)],
              )
              .get()
          : await db.customSelect('SELECT * FROM $compTable').get();
      if (compRows.isNotEmpty) {
        result[compTable] =
            compRows.map((r) => _sqliteRowToApi(r.data)).toList();
      }
    }

    // Include local deletions captured by SQLite AFTER DELETE triggers.
    final tombstonesExist = await db
        .customSelect(
          "SELECT name FROM sqlite_master WHERE type='table' AND name='sync_tombstones'",
        )
        .get();
    if (tombstonesExist.isNotEmpty) {
      final tombstones = sinceEpochSec != null
          ? await db
              .customSelect(
                'SELECT table_name, record_id, deleted_at FROM sync_tombstones WHERE deleted_at >= ?',
                variables: [Variable.withInt(sinceEpochSec > 0 ? sinceEpochSec - 1 : 0)],
              )
              .get()
          : await db
              .customSelect(
                'SELECT table_name, record_id, deleted_at FROM sync_tombstones',
              )
              .get();

      for (final row in tombstones) {
        final table = row.read<String>('table_name');
        final recordId = row.read<String>('record_id');
        final deletedEpoch = row.read<int>('deleted_at');
        final iso = DateTime.fromMillisecondsSinceEpoch(
          deletedEpoch * 1000 + 999,
          isUtc: true,
        ).toIso8601String();
        if (table == 'contact_tag_links') {
          final parts = recordId.split('::');
          if (parts.length == 2) {
            result.putIfAbsent(table, () => []).add({
              'contact_id': parts[0],
              'tag_id': parts[1],
              'deleted_at': iso,
              'updated_at': iso,
            });
          }
          continue;
        }
        if (table == 'library_collection_items') {
          final parts = recordId.split('::');
          if (parts.length == 2) {
            result.putIfAbsent(table, () => []).add({
              'collection_id': parts[0],
              'resource_id': parts[1],
              'deleted_at': iso,
              'updated_at': iso,
            });
          }
          continue;
        }
        if (table == 'entity_tags') {
          final parts = recordId.split('::');
          if (parts.length == 3) {
            result.putIfAbsent(table, () => []).add({
              'tag_id': parts[0],
              'entity_type': parts[1],
              'entity_id': parts[2],
              'deleted_at': iso,
              'updated_at': iso,
            });
          }
          continue;
        }
        if (!syncTables.contains(table)) continue;
        result.putIfAbsent(table, () => []).add({
          'id': recordId,
          'deleted_at': iso,
          'updated_at': iso,
        });
      }
    }

    return result;
  }

  Future<int> _applyRemoteChanges(Map<String, dynamic> remoteChanges) async {
    if (remoteChanges.isEmpty) return 0;
    var totalApplied = 0;
    final touchedTables = <TableUpdate>{};

    db.suppressWriteNotifications = true;
    try {
      await db.transaction(() async {
        for (final table in syncTables) {
          final rawRows = remoteChanges[table] as List<dynamic>?;
          if (rawRows == null || rawRows.isEmpty) continue;

          final tableInfo =
              await db.customSelect('PRAGMA table_info($table)').get();
          if (tableInfo.isEmpty) continue;
          final colMeta = <String, ({String type, bool notNull})>{
            for (final r in tableInfo)
              r.read<String>('name'): (
                type: r.read<String>('type').toUpperCase(),
                notNull: r.read<int>('notnull') == 1,
              ),
          };
          final localCols = colMeta.keys.toSet();

          final orderedRows = table == 'goals'
              ? _orderRowsParentFirst(rawRows, 'parent_goal_id')
              : table == 'finance_categories'
                  ? _orderRowsParentFirst(rawRows, 'parent_category_id')
                  : rawRows;

          for (final item in orderedRows) {
              final rawRow = item as Map<String, dynamic>;
              final row = (table == 'contact_tags' || table == 'app_tags') &&
                      rawRow['name'] != null
                  ? {
                      ...rawRow,
                      'name': rawRow['name']
                          .toString()
                          .trim()
                          .replaceFirst(RegExp(r'^#+\s*'), '')
                          .trim(),
                    }
                  : rawRow;
            final deletedAt = row['deleted_at'];
            final id = row['id'];
            if (id == null) continue;

            await db.customStatement('SAVEPOINT sp_sync_row');
            try {
              if (deletedAt != null) {
                await db.customStatement(
                  'DELETE FROM $table WHERE id = ?',
                  [id],
                );
                await db.customStatement(
                  'DELETE FROM sync_tombstones WHERE table_name = ? AND record_id = ?',
                  [table, id],
                );
                await db.customStatement('RELEASE SAVEPOINT sp_sync_row');
                touchedTables.add(TableUpdate(table, kind: UpdateKind.delete));
                totalApplied++;
                continue;
              }

              await _clearSecondaryUniqueConflicts(table, row, id);

              final cols = row.keys.where(localCols.contains).toList();
              if (cols.isEmpty) {
                await db.customStatement('RELEASE SAVEPOINT sp_sync_row');
                continue;
              }

              final placeholders = List.filled(cols.length, '?').join(', ');
              final values = cols
                  .map((c) => _apiValueToSqlite(c, row[c], colMeta[c]))
                  .toList();
              final updateCols = cols.where((c) => c != 'id').toList();

              if (updateCols.isEmpty) {
                await db.customStatement(
                  'INSERT OR IGNORE INTO $table (${cols.join(', ')}) VALUES ($placeholders)',
                  values,
                );
              } else {
                final updates =
                    updateCols.map((c) => '$c = excluded.$c').join(', ');
                await db.customStatement(
                  'INSERT INTO $table (${cols.join(', ')}) VALUES ($placeholders) '
                  'ON CONFLICT(id) DO UPDATE SET $updates',
                  values,
                );
              }
              await db.customStatement('RELEASE SAVEPOINT sp_sync_row');
              touchedTables.add(TableUpdate(table, kind: UpdateKind.insert));
              totalApplied++;
            } catch (_) {
              // Preserve the rest of the sync transaction if one orphan FK or
              // legacy row violates a local SQLite constraint.
              try {
                await db.customStatement('ROLLBACK TO SAVEPOINT sp_sync_row');
                await db.customStatement('RELEASE SAVEPOINT sp_sync_row');
              } catch (_) {}
            }
          }
        }

        // Apply remote contact_tag_links without triggering ON DELETE CASCADE
        final rawTagLinks = remoteChanges['contact_tag_links'] as List<dynamic>?;
        if (rawTagLinks != null && rawTagLinks.isNotEmpty) {
          for (final item in rawTagLinks) {
            final row = item as Map<String, dynamic>;
            final cId = row['contact_id'];
            final tId = row['tag_id'];
            if (cId == null || tId == null) continue;
            await db.customStatement('SAVEPOINT sp_sync_row');
            try {
              if (row['deleted_at'] != null) {
                await db.customStatement(
                  'DELETE FROM contact_tag_links WHERE contact_id = ? AND tag_id = ?',
                  [cId, tId],
                );
                await db.customStatement(
                  'DELETE FROM sync_tombstones WHERE table_name = ? AND record_id = ?',
                  ['contact_tag_links', '$cId::$tId'],
                );
              } else {
                final updatedAt = _apiValueToSqlite('updated_at', row['updated_at']) ??
                    (DateTime.now().millisecondsSinceEpoch ~/ 1000);
                await db.customStatement(
                  'INSERT INTO contact_tag_links (contact_id, tag_id, updated_at) VALUES (?, ?, ?) '
                  'ON CONFLICT(contact_id, tag_id) DO UPDATE SET updated_at = excluded.updated_at',
                  [cId, tId, updatedAt],
                );
              }
              await db.customStatement('RELEASE SAVEPOINT sp_sync_row');
              touchedTables.add(
                  const TableUpdate('contact_tag_links', kind: UpdateKind.insert));
              totalApplied++;
            } catch (_) {
              try {
                await db.customStatement('ROLLBACK TO SAVEPOINT sp_sync_row');
                await db.customStatement('RELEASE SAVEPOINT sp_sync_row');
              } catch (_) {}
            }
          }
        }
        // Apply remote library_collection_items
        final rawColItems =
            remoteChanges['library_collection_items'] as List<dynamic>?;
        if (rawColItems != null && rawColItems.isNotEmpty) {
          for (final item in rawColItems) {
            final row = item as Map<String, dynamic>;
            final colId = row['collection_id'];
            final resId = row['resource_id'];
            if (colId == null || resId == null) continue;
            await db.customStatement('SAVEPOINT sp_sync_row');
            try {
              if (row['deleted_at'] != null) {
                await db.customStatement(
                  'DELETE FROM library_collection_items WHERE collection_id = ? AND resource_id = ?',
                  [colId, resId],
                );
                await db.customStatement(
                  'DELETE FROM sync_tombstones WHERE table_name = ? AND record_id = ?',
                  ['library_collection_items', '$colId::$resId'],
                );
              } else {
                final updatedAt =
                    _apiValueToSqlite('updated_at', row['updated_at']) ??
                        (DateTime.now().millisecondsSinceEpoch ~/ 1000);
                await db.customStatement(
                  'INSERT INTO library_collection_items (collection_id, resource_id, updated_at) VALUES (?, ?, ?) '
                  'ON CONFLICT(collection_id, resource_id) DO UPDATE SET updated_at = excluded.updated_at',
                  [colId, resId, updatedAt],
                );
              }
              await db.customStatement('RELEASE SAVEPOINT sp_sync_row');
              touchedTables.add(const TableUpdate('library_collection_items',
                  kind: UpdateKind.insert));
              totalApplied++;
            } catch (_) {
              try {
                await db.customStatement('ROLLBACK TO SAVEPOINT sp_sync_row');
                await db.customStatement('RELEASE SAVEPOINT sp_sync_row');
              } catch (_) {}
            }
          }
        }

        // Apply remote entity_tags
        final rawEntityTags = remoteChanges['entity_tags'] as List<dynamic>?;
        if (rawEntityTags != null && rawEntityTags.isNotEmpty) {
          for (final item in rawEntityTags) {
            final row = item as Map<String, dynamic>;
            final tagId = row['tag_id'];
            final eType = row['entity_type'];
            final eId = row['entity_id'];
            if (tagId == null || eType == null || eId == null) continue;
            await db.customStatement('SAVEPOINT sp_sync_row');
            try {
              if (row['deleted_at'] != null) {
                await db.customStatement(
                  'DELETE FROM entity_tags WHERE tag_id = ? AND entity_type = ? AND entity_id = ?',
                  [tagId, eType, eId],
                );
                await db.customStatement(
                  'DELETE FROM sync_tombstones WHERE table_name = ? AND record_id = ?',
                  ['entity_tags', '$tagId::$eType::$eId'],
                );
              } else {
                final updatedAt =
                    _apiValueToSqlite('updated_at', row['updated_at']) ??
                        (DateTime.now().millisecondsSinceEpoch ~/ 1000);
                await db.customStatement(
                  'INSERT INTO entity_tags (tag_id, entity_type, entity_id, updated_at) VALUES (?, ?, ?, ?) '
                  'ON CONFLICT(tag_id, entity_type, entity_id) DO UPDATE SET updated_at = excluded.updated_at',
                  [tagId, eType, eId, updatedAt],
                );
              }
              await db.customStatement('RELEASE SAVEPOINT sp_sync_row');
              touchedTables.add(
                  const TableUpdate('entity_tags', kind: UpdateKind.insert));
              totalApplied++;
            } catch (_) {
              try {
                await db.customStatement('ROLLBACK TO SAVEPOINT sp_sync_row');
                await db.customStatement('RELEASE SAVEPOINT sp_sync_row');
              } catch (_) {}
            }
          }
        }
      });
    } finally {
      db.suppressWriteNotifications = false;
      if (touchedTables.isNotEmpty) {
        db.notifyUpdates(touchedTables);
      }
    }

    return totalApplied;
  }

  List<dynamic> _orderRowsParentFirst(List<dynamic> rawRows, String parentCol) {
    final pending = rawRows.whereType<Map<String, dynamic>>().toList();
    final ordered = <Map<String, dynamic>>[];
    final placed = <String>{};
    var progressed = true;
    while (pending.isNotEmpty && progressed) {
      progressed = false;
      final remaining = <Map<String, dynamic>>[];
      for (final row in pending) {
        final parentId = (row[parentCol] ?? '').toString().trim();
        final id = (row['id'] ?? '').toString();
        if (parentId.isEmpty || placed.contains(parentId)) {
          ordered.add(row);
          if (id.isNotEmpty) placed.add(id);
          progressed = true;
        } else {
          remaining.add(row);
        }
      }
      pending
        ..clear()
        ..addAll(remaining);
    }
    ordered.addAll(pending);
    return ordered;
  }

  Future<void> _clearSecondaryUniqueConflicts(
    String table,
    Map<String, dynamic> row,
    Object id,
  ) async {
    switch (table) {
      case 'activity_events':
        final k = (row['dedupe_key'] ?? '').toString();
        if (k.isNotEmpty) {
          await db.customStatement(
            'DELETE FROM activity_events WHERE dedupe_key = ? AND id != ?',
            [k, id],
          );
        }
      case 'calendar_events':
        final gId = (row['google_event_id'] ?? '').toString();
        if (gId.isNotEmpty) {
          await db.customStatement(
            'DELETE FROM calendar_events WHERE google_event_id = ? AND id != ?',
            [gId, id],
          );
        }
      case 'contact_tags':
        final name = (row['name'] ?? '').toString();
        if (name.isNotEmpty) {
          await db.customStatement(
            'DELETE FROM contact_tags WHERE name = ? AND id != ?',
            [name, id],
          );
        }
      case 'habit_completions':
        final hId = row['habit_id'];
        final dKey = row['date_key'];
        if (hId != null && dKey != null) {
          await db.customStatement(
            'DELETE FROM habit_completions WHERE habit_id = ? AND date_key = ? AND id != ?',
            [hId, dKey, id],
          );
        }
      case 'journal_contact_links':
        final dKey = row['date_key'];
        final cId = row['contact_id'];
        if (dKey != null && cId != null) {
          await db.customStatement(
            'DELETE FROM journal_contact_links WHERE date_key = ? AND contact_id = ? AND id != ?',
            [dKey, cId, id],
          );
        }
      case 'daily_clothing_logs':
        final dKey = row['date_key'];
        final clId = row['clothing_item_id'];
        if (dKey != null && clId != null) {
          await db.customStatement(
            'DELETE FROM daily_clothing_logs WHERE date_key = ? AND clothing_item_id = ? AND id != ?',
            [dKey, clId, id],
          );
        }
    }
  }

  Future<Map<String, List<Map<String, dynamic>>>> collectLocalChangesForTest({
    String? sinceIso,
  }) =>
      _collectLocalChanges(sinceIso: sinceIso);

  Future<int> applyRemoteChangesForTest(Map<String, dynamic> remoteChanges) =>
      _applyRemoteChanges(remoteChanges);

  Future<bool> isTwoPillarCacheEmptyForTest() => _isTwoPillarCacheEmpty();

  Map<String, dynamic> sqliteRowToApiForTest(
    Map<String, dynamic> raw, [
    Map<String, ({String type, bool notNull})> colMeta = const {},
  ]) =>
      _sqliteRowToApi(raw, colMeta);

  Map<String, dynamic> _sqliteRowToApi(
    Map<String, dynamic> raw, [
    Map<String, ({String type, bool notNull})> colMeta = const {},
  ]) {
    final out = <String, dynamic>{};
    for (final entry in raw.entries) {
      final col = entry.key;
      final val = entry.value;
      final colType = colMeta[col]?.type ?? '';
      final isTextCol = colType.contains('TEXT') ||
          colType.contains('CHAR') ||
          colType.contains('CLOB');
      if (val == null) {
        out[col] = null;
      } else if (_boolColumns.contains(col)) {
        out[col] = val == 1 || val == true;
      } else if (_jsonColumns.contains(col) && val is String) {
        try {
          out[col] = jsonDecode(val);
        } catch (_) {
          out[col] = val;
        }
      } else if (_dateTimeColumns.contains(col) && val is int && !isTextCol) {
        out[col] =
            DateTime.fromMillisecondsSinceEpoch(val * 1000, isUtc: true)
                .toIso8601String();
      } else {
        out[col] = val;
      }
    }
    return out;
  }

  Object? _apiValueToSqlite(
    String col,
    dynamic val, [
    ({String type, bool notNull})? meta,
  ]) {
    final upperType = meta?.type ?? '';
    final isTextCol = upperType.contains('TEXT') ||
        upperType.contains('CHAR') ||
        upperType.contains('CLOB');
    final isIntCol = upperType.contains('INT');
    final isRealCol = upperType.contains('REAL') ||
        upperType.contains('FLOA') ||
        upperType.contains('DOUB') ||
        upperType.contains('NUM');

    if (val == null) {
      if (meta?.notNull == true) {
        if (_boolColumns.contains(col) || isIntCol) return 0;
        if (isRealCol) return 0.0;
        if (_jsonColumns.contains(col)) {
          return (_jsonObjectColumns.contains(col) ||
                  col.endsWith('_meta') ||
                  col.endsWith('_metadata') ||
                  col.endsWith('_data'))
              ? '{}'
              : '[]';
        }
        return '';
      }
      return null;
    }

    if (_boolColumns.contains(col)) {
      return (val == true || val == 1 || val == 'true') ? 1 : 0;
    }
    if (_jsonColumns.contains(col)) {
      return val is String ? val : jsonEncode(val);
    }
    if (isTextCol) {
      return val is String ? val : val.toString();
    }
    if (_dateTimeColumns.contains(col) && val is String && (meta == null || isIntCol)) {
      final dt = DateTime.tryParse(val);
      if (dt == null) {
        return meta?.notNull == true ? 0 : null;
      }
      return dt.millisecondsSinceEpoch ~/ 1000;
    }
    if (isIntCol && val is num) {
      return val.round();
    }
    return val as Object;
  }
}
