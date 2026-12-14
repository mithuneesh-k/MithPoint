import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/calendar/v3.dart' as gcal;
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../../../core/events/activity_event_model.dart';
import '../../../core/events/activity_repository.dart';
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
  });

  final AppDatabase db;
  final ActivityRepository activityRepo;
  static const _uuid = Uuid();

  final GoogleSignIn _googleSignIn = GoogleSignIn(
    scopes: const [gcal.CalendarApi.calendarReadonlyScope],
  );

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
      final timeMin = now.subtract(const Duration(days: 14));
      final timeMax = now.add(const Duration(days: 45));

      final eventsResp = await api.events.list(
        'primary',
        timeMin: timeMin,
        timeMax: timeMax,
        singleEvents: true,
        orderBy: 'startTime',
        maxResults: 250,
      );

      final items = eventsResp.items ?? const [];
      var syncedCount = 0;
