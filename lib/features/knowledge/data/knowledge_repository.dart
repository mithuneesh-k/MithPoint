import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';

class KnowledgeRepository {
  KnowledgeRepository(this.db, {this.onImmediateSync});

  final AppDatabase db;
  final VoidCallback? onImmediateSync;
  static const _uuid = Uuid();

  Stream<List<KnowledgeCategory>> watchCategories() {
    return (db.select(db.knowledgeCategories)
          ..orderBy([(c) => OrderingTerm.asc(c.sortOrder)]))
        .watch();
  }

  Future<String> saveCategory({
    String? id,
    required String name,
    String parentName = '',
    String iconName = 'book',
    String colorHex = '#2563EB',
    String description = '',
    String coverImage = '',
  }) async {
    final now = DateTime.now().toUtc();
    final cats = await db.select(db.knowledgeCategories).get();
    if (id == null) {
      final newId = 'kcat_${_uuid.v4().replaceAll('-', '').substring(0, 10)}';
      await db.into(db.knowledgeCategories).insert(
            KnowledgeCategoriesCompanion.insert(
              id: newId,
              name: name.trim(),
              parentName: Value(parentName.trim()),
              iconName: Value(iconName),
              colorHex: Value(colorHex),
              sortOrder: Value(cats.length + 1),
              description: Value(description.trim()),
              coverImage: Value(coverImage.trim()),
              createdAt: now,
              updatedAt: Value(now),
            ),
          );
      onImmediateSync?.call();
      return newId;
    }
    await (db.update(db.knowledgeCategories)..where((c) => c.id.equals(id)))
        .write(
      KnowledgeCategoriesCompanion(
        name: Value(name.trim()),
        parentName: Value(parentName.trim()),
        iconName: Value(iconName),
        colorHex: Value(colorHex),
        description: Value(description.trim()),
        coverImage: Value(coverImage.trim()),
        updatedAt: Value(now),
      ),
    );
    onImmediateSync?.call();
    return id;
  }

  Future<void> deleteCategory(String id) async {
    await (db.delete(db.knowledgeCategories)..where((c) => c.id.equals(id)))
        .go();
    onImmediateSync?.call();
  }

  /// Resolves all topic identifiers (names & IDs) in a category subtree cleanly.
  Set<String> collectSubtreeMatchers(
    List<KnowledgeCategory> allCats,
    String rootIdOrName,
  ) {
    final matchers = <String>{};
    final target = rootIdOrName.trim().toLowerCase();
    if (target.isEmpty) return matchers;

    KnowledgeCategory? start;
    for (final c in allCats) {
      if (c.id.toLowerCase() == target || c.name.trim().toLowerCase() == target) {
        start = c;
        break;
      }
    }
    if (start == null) {
      matchers.add(target);
      return matchers;
    }

    final visited = <String>{};
    void walk(KnowledgeCategory node) {
      if (!visited.add(node.id)) return;
      matchers.add(node.id.toLowerCase());
      matchers.add(node.name.trim().toLowerCase());
      for (final ch in allCats) {
        final p = ch.parentName.trim().toLowerCase();
        if (p == node.id.toLowerCase() || p == node.name.trim().toLowerCase()) {
          walk(ch);
        }
      }
    }
    walk(start);
    return matchers;
  }

  Stream<List<KnowledgeNote>> watchNotes({String? topic, String? search}) {
    return db
        .customSelect('SELECT 1', readsFrom: {db.knowledgeNotes, db.knowledgeCategories})
        .watch()
        .asyncMap((_) async {
      final list = await (db.select(db.knowledgeNotes)
            ..orderBy([(n) => OrderingTerm.desc(n.updatedAt)]))
          .get();
      Set<String>? subtreeMatchers;
      if (topic != null && topic.trim().isNotEmpty) {
        final allCats = await db.select(db.knowledgeCategories).get();
        subtreeMatchers = collectSubtreeMatchers(allCats, topic);
      }

      return list.where((n) {
        if (subtreeMatchers != null &&
            !subtreeMatchers.contains(n.topicName.trim().toLowerCase())) {
          return false;
        }
        if (search != null && search.trim().isNotEmpty) {
          final q = search.trim().toLowerCase();
          if (!n.title.toLowerCase().contains(q) &&
              !n.contentMarkdown.toLowerCase().contains(q) &&
              !n.topicName.toLowerCase().contains(q)) {
            return false;
          }
        }
        return true;
      }).toList();
    });
  }

  Future<String> saveNote({
    String? id,
    required String title,
    required String contentMarkdown,
    String topicName = 'General',
    List<String> tags = const [],
    String externalUrl = '',
  }) async {
    final now = DateTime.now().toUtc();
    if (id == null) {
      final newId = _uuid.v4();
      await db.into(db.knowledgeNotes).insert(
            KnowledgeNotesCompanion.insert(
              id: newId,
              title: title.trim(),
              contentMarkdown: Value(contentMarkdown),
              topicName: Value(topicName.trim().isEmpty ? 'General' : topicName.trim()),
              tagsJson: Value(jsonEncode(tags)),
              externalUrl: Value(externalUrl.trim()),
              createdAt: now,
              updatedAt: Value(now),
            ),
          );
      return newId;
    }

    final existing = await (db.select(db.knowledgeNotes)
          ..where((n) => n.id.equals(id)))
        .getSingleOrNull();
    final nextRev = (existing?.revision ?? 0) + 1;
    await (db.update(db.knowledgeNotes)..where((n) => n.id.equals(id))).write(
      KnowledgeNotesCompanion(
        title: Value(title.trim()),
        contentMarkdown: Value(contentMarkdown),
        topicName: Value(topicName.trim().isEmpty ? 'General' : topicName.trim()),
        tagsJson: Value(jsonEncode(tags)),
        externalUrl: Value(externalUrl.trim()),
        revision: Value(nextRev),
        updatedAt: Value(now),
      ),
    );
    onImmediateSync?.call();
    return id;
  }

  Future<void> deleteNote(String id) async {
    await (db.delete(db.knowledgeNotes)..where((n) => n.id.equals(id))).go();
    onImmediateSync?.call();
  }

  /// Promote a daily learning record into a permanent Knowledge Note and link them.
  Future<String> promoteLearningToNote(LearningResource learning) async {
    final title = learning.title.isNotEmpty
        ? learning.title
        : 'Learning (${learning.dateKey})';
    final body = [
      if (learning.takeaway.isNotEmpty) '## Key Takeaway\n${learning.takeaway}',
      if (learning.notes.isNotEmpty) '## Notes\n${learning.notes}',
      if (learning.rawCaptureText.isNotEmpty)
        '## Original Capture\n${learning.rawCaptureText}',
    ].join('\n\n');

    final noteId = await saveNote(
      title: title,
      contentMarkdown: body,
      topicName: learning.category,
      externalUrl: learning.url,
    );

    await addSourceLink(
      learningId: learning.id,
      knowledgeNoteId: noteId,
      contactId: learning.contactId,
      sourceType: learning.sourceType,
      contextNote: 'Promoted from daily learning (${learning.dateKey})',
    );
    return noteId;
  }

  /// Import Markdown text without overwriting any existing note with the same title.
  Future<String> importMarkdownNote({
    required String title,
    required String markdown,
    String topicName = 'General',
  }) async {
    final cleanTitle = title.trim();
    final existing = await (db.select(db.knowledgeNotes)
          ..where((n) => n.title.equals(cleanTitle)))
        .getSingleOrNull();
    final finalTitle = existing == null
        ? cleanTitle
        : '$cleanTitle (Imported ${DateTime.now().toIso8601String().split('T').first})';
    return saveNote(
      title: finalTitle,
      contentMarkdown: markdown,
      topicName: topicName,
    );
  }

  String exportNoteToMarkdown(KnowledgeNote note) {
    return '# ${note.title}\n\n'
        'Topic: ${note.topicName}\n'
        'Revision: ${note.revision}\n'
        '${note.externalUrl.isNotEmpty ? 'Source: ${note.externalUrl}\n' : ''}\n'
        '${note.contentMarkdown}\n';
  }

  // ---- Many-to-Many Learning / Knowledge Sources ----

  Stream<List<LearningSource>> watchSourcesForNote(String noteId) {
    return (db.select(db.learningSources)
          ..where((s) => s.knowledgeNoteId.equals(noteId)))
        .watch();
  }

  Stream<List<LearningSource>> watchSourcesForLearning(String learningId) {
    return (db.select(db.learningSources)
          ..where((s) => s.learningId.equals(learningId)))
        .watch();
  }

  Stream<List<LearningSource>> watchSourcesForLibraryItem(String itemId) {
    return (db.select(db.learningSources)
          ..where((s) => s.libraryItemId.equals(itemId)))
        .watch();
  }

  Future<void> addSourceLink({
    String? learningId,
    String? knowledgeNoteId,
    String? libraryItemId,
    String? contactId,
    String sourceType = 'general',
    String pageRange = '',
    int? timestampSeconds,
    String sectionRef = '',
    String contextNote = '',
  }) async {
    final now = DateTime.now().toUtc();
    await db.into(db.learningSources).insert(
          LearningSourcesCompanion.insert(
            id: _uuid.v4(),
            learningId: Value(learningId),
            knowledgeNoteId: Value(knowledgeNoteId),
            libraryItemId: Value(libraryItemId),
            contactId: Value(contactId),
            sourceType: Value(sourceType),
            pageRange: Value(pageRange.trim()),
            timestampSeconds: Value(timestampSeconds),
            sectionRef: Value(sectionRef.trim()),
            contextNote: Value(contextNote.trim()),
            createdAt: now,
            updatedAt: Value(now),
          ),
        );
  }
}
