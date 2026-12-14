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
