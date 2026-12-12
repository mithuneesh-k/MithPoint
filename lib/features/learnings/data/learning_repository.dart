import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';

class LinkMetadata {
  const LinkMetadata({
    this.title,
    this.thumbnailUrl,
    required this.sourceDomain,
  });

  final String? title;
  final String? thumbnailUrl;
  final String sourceDomain;
}

class LearningRepository {
  LearningRepository(this.db);

  final AppDatabase db;
  static const _uuid = Uuid();

  static String? extractUrlFromText(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final match = RegExp(r'https?://[^\s<>"]+', caseSensitive: false)
        .firstMatch(raw);
    return match?.group(0);
  }

  static String normalizeUrl(String raw) {
    final trimmed = raw.trim();
    final uri = Uri.tryParse(trimmed);
    if (uri == null) return trimmed.toLowerCase();
    return uri.replace(fragment: '').toString().trim();
  }

  static String domainFor(String rawUrl) {
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null || uri.host.isEmpty) return 'web';
    return uri.host.replaceFirst(RegExp(r'^www\.'), '');
  }
