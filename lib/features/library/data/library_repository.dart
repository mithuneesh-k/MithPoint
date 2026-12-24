import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';

class LibraryRepository {
  LibraryRepository(this.db);

  final AppDatabase db;
  static const _uuid = Uuid();

  Stream<List<LibraryItem>> watchItems({String? mediaType, String? search}) {
    return (db.select(db.libraryItems)
          ..orderBy([(i) => OrderingTerm.desc(i.updatedAt)]))
        .watch()
        .map((items) {
      return items.where((item) {
        if (mediaType != null &&
            mediaType.isNotEmpty &&
            mediaType != 'all' &&
            item.mediaType != mediaType) {
          return false;
        }
        if (search != null && search.trim().isNotEmpty) {
          final q = search.trim().toLowerCase();
          if (!item.title.toLowerCase().contains(q) &&
              !item.creator.toLowerCase().contains(q) &&
              !item.notes.toLowerCase().contains(q)) {
            return false;
          }
        }
        return true;
      }).toList();
    });
  }

  Future<String> saveItem({
    String? id,
    required String mediaType,
    required String title,
    String creator = '',
    String status = 'planned',
    int? rating,
    String url = '',
    String notes = '',
    String? consumedDateKey,
  }) async {
    final now = DateTime.now().toUtc();
    if (id == null) {
      final newId = _uuid.v4();
      await db.into(db.libraryItems).insert(
            LibraryItemsCompanion.insert(
              id: newId,
              mediaType: mediaType,
              title: title.trim(),
              creator: Value(creator.trim()),
              status: Value(status),
              rating: Value(rating),
              url: Value(url.trim()),
              notes: Value(notes.trim()),
              consumedDateKey: Value(consumedDateKey),
              createdAt: now,
              updatedAt: Value(now),
            ),
          );
      return newId;
    }

    await (db.update(db.libraryItems)..where((i) => i.id.equals(id))).write(
      LibraryItemsCompanion(
        mediaType: Value(mediaType),
        title: Value(title.trim()),
        creator: Value(creator.trim()),
        status: Value(status),
        rating: Value(rating),
        url: Value(url.trim()),
        notes: Value(notes.trim()),
        consumedDateKey: Value(consumedDateKey),
        updatedAt: Value(now),
      ),
    );
    return id;
  }

  Future<void> deleteItem(String id) async {
    await (db.delete(db.libraryItems)..where((i) => i.id.equals(id))).go();
  }

  Stream<List<LibraryCollection>> watchCollections() {
    return (db.select(db.libraryCollections)
          ..orderBy([(c) => OrderingTerm.asc(c.name)]))
        .watch();
  }

  Future<String> createCollection({
    required String name,
    String description = '',
    String colorHex = '#2563EB',
  }) async {
    final id = _uuid.v4();
    final now = DateTime.now().toUtc();
    await db.into(db.libraryCollections).insert(
          LibraryCollectionsCompanion.insert(
            id: id,
            name: name.trim(),
            description: Value(description.trim()),
            colorHex: Value(colorHex),
            createdAt: now,
            updatedAt: Value(now),
          ),
        );
    return id;
  }

  Future<void> addItemToCollection(String collectionId, String itemId) async {
    await db.into(db.libraryCollectionItems).insert(
          LibraryCollectionItemsCompanion.insert(
            collectionId: collectionId,
            resourceId: itemId,
            updatedAt: Value(DateTime.now().toUtc()),
          ),
          mode: InsertMode.insertOrIgnore,
        );
  }
}
