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

  Future<LinkMetadata> fetchMetadata(String rawUrl) async {
    final domain = domainFor(rawUrl);
    try {
      final uri = Uri.parse(rawUrl.trim());
      final resp = await http
          .get(uri, headers: {'User-Agent': 'MithPoint/1.0'})
          .timeout(const Duration(seconds: 4));
      if (resp.statusCode >= 200 && resp.statusCode < 300) {
        final html = resp.body;
        final ogTitle = RegExp(
          r'<meta[^>]+property=["\x27]og:title["\x27][^>]+content=["\x27]([^"\x27]+)["\x27]',
          caseSensitive: false,
        ).firstMatch(html)?.group(1);
        final titleTag = RegExp(
          r'<title[^>]*>([^<]+)</title>',
          caseSensitive: false,
        ).firstMatch(html)?.group(1);
        final ogImage = RegExp(
          r'<meta[^>]+property=["\x27]og:image["\x27][^>]+content=["\x27]([^"\x27]+)["\x27]',
          caseSensitive: false,
        ).firstMatch(html)?.group(1);

        return LinkMetadata(
          title: (ogTitle ?? titleTag)?.trim(),
          thumbnailUrl: ogImage?.trim(),
          sourceDomain: domain,
        );
      }
    } catch (_) {
      // Optional metadata: ignore network/blocked errors cleanly.
    }
    return LinkMetadata(sourceDomain: domain);
  }

  Future<LearningResource?> findByUrl(String rawUrl) async {
    final norm = normalizeUrl(rawUrl);
    return (db.select(db.learningResources)
          ..where((r) => r.normalizedUrl.equals(norm))
          ..orderBy([(r) => OrderingTerm.desc(r.createdAt)])
          ..limit(1))
        .getSingleOrNull();
  }

  Stream<List<LearningResource>> watchForDate(String dateKey) {
    return (db.select(db.learningResources)
          ..where((r) => r.dateKey.equals(dateKey))
          ..orderBy([(r) => OrderingTerm.desc(r.createdAt)]))
        .watch();
  }

  Stream<List<LearningResource>> watchAll({String? search, String? category}) {
    return (db.select(db.learningResources)
          ..orderBy([
            (r) => OrderingTerm.desc(r.dateKey),
            (r) => OrderingTerm.desc(r.createdAt),
          ]))
        .watch()
        .map((rows) {
      return rows.where((r) {
        if (category != null &&
            category != 'All' &&
            r.category != category) {
          return false;
        }
        if (search != null && search.trim().isNotEmpty) {
          final q = search.trim().toLowerCase();
          if (!r.title.toLowerCase().contains(q) &&
              !r.url.toLowerCase().contains(q) &&
              !r.notes.toLowerCase().contains(q) &&
              !r.sourceDomain.toLowerCase().contains(q)) {
            return false;
          }
        }
        return true;
      }).toList();
    });
  }

  Future<String> saveResource({
    String? id,
    required String url,
    required String title,
    String notes = '',
    String category = 'General',
    List<String> tags = const [],
    String? thumbnailUrl,
    required String dateKey,
  }) async {
    final resId = id ?? _uuid.v4();
    final now = DateTime.now().toUtc();
    final norm = normalizeUrl(url);
    final domain = domainFor(url);

    if (id == null) {
      await db.into(db.learningResources).insert(
            LearningResourcesCompanion.insert(
              id: resId,
              url: url.trim(),
              normalizedUrl: norm,
              title: Value(title.trim().isEmpty ? domain : title.trim()),
              notes: Value(notes.trim()),
              category: Value(category.trim().isEmpty ? 'General' : category.trim()),
              tagsJson: Value(jsonEncode(tags)),
              thumbnailUrl: Value(thumbnailUrl),
              sourceDomain: Value(domain),
              dateKey: dateKey,
              createdAt: now,
              updatedAt: now,
            ),
          );
    } else {
      await (db.update(db.learningResources)..where((r) => r.id.equals(id)))
          .write(
        LearningResourcesCompanion(
          url: Value(url.trim()),
          normalizedUrl: Value(norm),
          title: Value(title.trim().isEmpty ? domain : title.trim()),
          notes: Value(notes.trim()),
          category: Value(category.trim().isEmpty ? 'General' : category.trim()),
          tagsJson: Value(jsonEncode(tags)),
          thumbnailUrl: Value(thumbnailUrl),
          sourceDomain: Value(domain),
          dateKey: Value(dateKey),
          updatedAt: Value(now),
        ),
      );
    }
    return resId;
  }

  Future<void> deleteResource(String id) async {
    await (db.delete(db.learningResources)..where((r) => r.id.equals(id))).go();
  }
}
