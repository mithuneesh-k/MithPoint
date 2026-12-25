import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/calendar/v3.dart' as gcal;
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../../../core/events/activity_event_model.dart';
import '../../../core/events/activity_repository.dart';
import '../../../core/services/preferences_service.dart';
import '../../../core/services/timezone_service.dart';

class CalendarSyncStatus {
  const CalendarSyncStatus({
    required this.isSignedIn,
    this.accountEmail,
    this.lastSyncAt,
    this.lastMessage,
    this.isError = false,
  });

  final bool isSignedIn;
  final String? accountEmail;
  final DateTime? lastSyncAt;
  final String? lastMessage;
  final bool isError;
}

class _GoogleAuthClient extends http.BaseClient {
  _GoogleAuthClient(this._headers);
  final Map<String, String> _headers;
  final http.Client _inner = http.Client();

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    return _inner.send(request..headers.addAll(_headers));
  }
}

class CalendarRepository {
  CalendarRepository({
    required this.db,
    required this.activityRepo,
    this.prefs,
  });

  final AppDatabase db;
  final ActivityRepository activityRepo;
  final PreferencesService? prefs;
  static const _uuid = Uuid();

  // Google Calendar disconnected per MithOS directive (only Google Contacts authorized).
  final GoogleSignIn _googleSignIn = GoogleSignIn(scopes: const []);

  GoogleSignInAccount? get currentUser => _googleSignIn.currentUser;

  Future<GoogleSignInAccount?> trySilentSignIn() async {
    try {
      return await _googleSignIn.signInSilently();
    } catch (_) {
      return null;
    }
  }

  Future<CalendarSyncStatus> signInAndSync() async {
    try {
      final account = await _googleSignIn.signIn();
      if (account == null) {
        return const CalendarSyncStatus(
          isSignedIn: false,
          lastMessage: 'Google sign-in was cancelled.',
        );
      }
      return await syncEvents(account: account);
    } catch (e) {
      return CalendarSyncStatus(
        isSignedIn: false,
        lastMessage:
            'Google Sign-In failed. Ensure Google Cloud OAuth 2.0 Android client ID (package com.mithpoint.mithpoint + SHA-1) is configured: $e',
        isError: true,
      );
    }
  }

  Future<void> signOut() async {
    try {
      await _googleSignIn.signOut();
    } catch (_) {}
  }

  Future<CalendarSyncStatus> syncEvents({GoogleSignInAccount? account}) async {
    final user = account ?? _googleSignIn.currentUser ?? await trySilentSignIn();
    if (user == null) {
      return const CalendarSyncStatus(
        isSignedIn: false,
        lastMessage: 'Not signed in to Google Calendar.',
      );
    }

    try {
      final authHeaders = await user.authHeaders;
      final client = _GoogleAuthClient(authHeaders);
      final api = gcal.CalendarApi(client);

      final now = DateTime.now().toUtc();
      final timeMin = now.subtract(const Duration(days: 30));
      final timeMax = now.add(const Duration(days: 90));

      final calListResp = await api.calendarList.list();
      final calendars = calListResp.items ?? const <gcal.CalendarListEntry>[];
      final sources = <Map<String, String>>[];
      final calIdsToSync = <String>[];

      for (final cal in calendars) {
        final rawCid = cal.id;
        if (rawCid == null || rawCid.isEmpty) continue;
        final isPrimary =
            cal.primary == true || rawCid.toLowerCase() == user.email.toLowerCase();
        final cid = isPrimary ? 'primary' : rawCid;
        calIdsToSync.add(cid);
        sources.add({
          'id': cid,
          'summary': (cal.summaryOverride ?? cal.summary ?? cid).trim(),
          'colorHex': cal.backgroundColor ?? '#2563EB',
        });
      }
      if (calIdsToSync.isEmpty) {
        calIdsToSync.add('primary');
        sources.add({'id': 'primary', 'summary': 'Primary', 'colorHex': '#2563EB'});
      }
      await prefs?.setCalendarSources(sources);

      var syncedCount = 0;

      // Single ACID transaction for all calendars + deduplication cleanup.
      await db.transaction(() async {
        // Remove any legacy duplicate rows sharing the same (title, start_time).
        await db.customStatement('''
          DELETE FROM calendar_events
          WHERE id NOT IN (
            SELECT MIN(id) FROM calendar_events GROUP BY title, start_time
          )
        ''');

        for (final calId in calIdsToSync) {
          final eventsResp = await api.events.list(
            calId,
            timeMin: timeMin,
            timeMax: timeMax,
            singleEvents: true,
            orderBy: 'startTime',
            maxResults: 250,
          );

          final items = eventsResp.items ?? const [];

          for (final item in items) {
            final rawGId = item.id;
            if (rawGId == null) continue;
            final gId = calId == 'primary' ? rawGId : '$calId::$rawGId';

            final isAllDay =
                item.start?.date != null && item.start?.dateTime == null;
            final startDt = (item.start?.dateTime ?? item.start?.date)?.toUtc();
            final endDt =
                (item.end?.dateTime ?? item.end?.date)?.toUtc() ?? startDt;
            if (startDt == null || endDt == null) continue;

            final dateKey = TimezoneService.instance.dateKeyFor(startDt);
            final title = (item.summary ?? '(No title)').trim();
            final desc = item.description ?? '';
            final loc = item.location ?? '';
            final reminders = item.reminders?.overrides;
            final hasReminder = reminders != null && reminders.isNotEmpty;
            final reminderMin = hasReminder ? reminders.first.minutes : null;
            final attendees = (item.attendees ?? const [])
                .map((a) => {
                      'email': a.email ?? '',
                      'displayName': a.displayName ?? '',
                    })
                .where((m) => (m['email'] as String).isNotEmpty)
                .toList();
            final attendeesJson = jsonEncode(attendees);

            // Match by canonical gId, rawGId, email-prefixed gId, or (title + startTime)
            final emailPrefixedId = '${user.email}::$rawGId';
            final existing = await (db.select(db.calendarEvents)
                  ..where((c) =>
                      c.googleEventId.equals(gId) |
                      c.googleEventId.equals(rawGId) |
                      c.googleEventId.equals(emailPrefixedId) |
                      (c.title.equals(title) & c.startTime.equals(startDt)))
                  ..limit(1))
                .getSingleOrNull();

            final localId = existing?.id ?? _uuid.v4();

            await db.into(db.calendarEvents).insert(
                  CalendarEventsCompanion.insert(
                    id: localId,
                    googleEventId: Value(gId),
                    calendarId: Value(calId),
                    title: title,
                    description: Value(desc),
                    location: Value(loc),
                    startTime: startDt,
                    endTime: endDt,
                    isAllDay: Value(isAllDay),
                    dateKey: dateKey,
                    hasReminder: Value(hasReminder),
                    reminderMinutes: Value(reminderMin),
                    htmlLink: Value(item.htmlLink),
                    attendeesJson: Value(attendeesJson),
                    syncedAt: now,
                  ),
                  mode: InsertMode.insertOrReplace,
                );

            await activityRepo.recordEvent(
              type: ActivityEventType.calendarEvent,
              occurredAt: startDt,
              dateKey: dateKey,
              referenceId: localId,
              metadata: {'googleEventId': gId, 'title': title},
            );
            syncedCount++;
          }
        }
      });

      return CalendarSyncStatus(
        isSignedIn: true,
        accountEmail: user.email,
        lastSyncAt: DateTime.now(),
        lastMessage:
            'Synced $syncedCount events across ${calIdsToSync.length} calendars from ${user.email}',
      );
    } catch (e) {
      return CalendarSyncStatus(
        isSignedIn: true,
        accountEmail: user.email,
        lastMessage: 'Calendar sync failed: $e',
        isError: true,
      );
    }
  }

  Stream<List<CalendarEvent>> watchEventsForDate(String dateKey) {
    return (db.select(db.calendarEvents)
          ..where((c) => c.dateKey.equals(dateKey))
          ..orderBy([(c) => OrderingTerm.asc(c.startTime)]))
        .watch();
  }

  Stream<List<CalendarEvent>> watchUpcomingEvents() {
    final cutoff = DateTime.now().toUtc().subtract(const Duration(hours: 2));
    return (db.select(db.calendarEvents)
          ..where((c) => c.endTime.isBiggerOrEqualValue(cutoff))
          ..orderBy([(c) => OrderingTerm.asc(c.startTime)])
          ..limit(50))
        .watch();
  }

  Stream<List<CalendarEvent>> watchAllEvents() {
    return (db.select(db.calendarEvents)
          ..orderBy([(c) => OrderingTerm.asc(c.startTime)]))
        .watch();
  }

  Future<String> saveLocalEventAndPush({
    String? id,
    required String title,
    String description = '',
    String location = '',
    required DateTime startTime,
    required DateTime endTime,
    bool isAllDay = false,
    String calendarId = 'primary',
  }) async {
    final now = DateTime.now().toUtc();
    final eventId = id ?? _uuid.v4();
    final startUtc = startTime.toUtc();
    final endUtc = endTime.isAfter(startTime)
        ? endTime.toUtc()
        : startUtc.add(const Duration(hours: 1));
    final dk = TimezoneService.instance.dateKeyFor(startUtc);

    CalendarEvent? existing;
    if (id != null) {
      existing = await (db.select(db.calendarEvents)
            ..where((c) => c.id.equals(id)))
          .getSingleOrNull();
    }

    String? gId = existing?.googleEventId;

    // Push to Google Calendar if connected and not pull_only
    final syncMode = prefs?.calendarSyncMode ?? 'two_way';
    final user = _googleSignIn.currentUser;
    if (user != null && syncMode != 'pull_only' && syncMode != 'off') {
      try {
        final headers = await user.authHeaders;
        final api = gcal.CalendarApi(_GoogleAuthClient(headers));
        final gEvent = gcal.Event()
          ..summary = title.trim()
          ..description = description.trim()
          ..location = location.trim()
          ..start = gcal.EventDateTime(dateTime: startUtc)
          ..end = gcal.EventDateTime(dateTime: endUtc);

        if (gId != null && gId.isNotEmpty) {
          final rawGId = gId.contains('::') ? gId.split('::').last : gId;
          await api.events.patch(gEvent, calendarId, rawGId);
        } else {
          final created = await api.events.insert(gEvent, calendarId);
          if (created.id != null) {
            gId = calendarId == 'primary'
                ? created.id
                : '$calendarId::${created.id}';
          }
        }
      } catch (_) {
        // Offline-first: keep local event even if Google push fails
      }
    }

    await db.into(db.calendarEvents).insert(
          CalendarEventsCompanion.insert(
            id: eventId,
            googleEventId: Value(gId),
            calendarId: Value(calendarId),
            title: title.trim(),
            description: Value(description.trim()),
            location: Value(location.trim()),
            startTime: startUtc,
            endTime: endUtc,
            isAllDay: Value(isAllDay),
            dateKey: dk,
            syncedAt: now,
            updatedAt: Value(now),
          ),
          mode: InsertMode.insertOrReplace,
        );
    return eventId;
  }

  Future<void> deleteEventAndPush(CalendarEvent ev) async {
    await (db.delete(db.calendarEvents)..where((c) => c.id.equals(ev.id))).go();
    final syncMode = prefs?.calendarSyncMode ?? 'two_way';
    final user = _googleSignIn.currentUser;
    if (user != null &&
        syncMode == 'two_way' &&
        ev.googleEventId != null &&
        ev.googleEventId!.isNotEmpty) {
      try {
        final headers = await user.authHeaders;
        final api = gcal.CalendarApi(_GoogleAuthClient(headers));
        final rawGId = ev.googleEventId!.contains('::')
            ? ev.googleEventId!.split('::').last
            : ev.googleEventId!;
        await api.events.delete(ev.calendarId, rawGId);
      } catch (_) {}
    }
  }
}
