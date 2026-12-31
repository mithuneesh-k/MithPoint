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
    int? personalRating,
    String? needlesJson,
    String? peopleIdsJson,
    String? categoriesJson,
    String url = '',
    String notes = '',
    String? consumedDateKey,
    String coverUrl = '',
    String pdfUrl = '',
    String synopsis = '',
    String releaseYear = '',
    String genres = '',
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
              personalRating: Value(personalRating),
              needlesJson: needlesJson != null
                  ? Value(needlesJson)
                  : const Value.absent(),
              peopleIdsJson: peopleIdsJson != null
                  ? Value(peopleIdsJson)
                  : const Value.absent(),
              categoriesJson: categoriesJson != null
                  ? Value(categoriesJson)
                  : const Value.absent(),
              url: Value(url.trim()),
              notes: Value(notes.trim()),
              consumedDateKey: Value(consumedDateKey),
              coverUrl: Value(coverUrl.trim()),
              pdfUrl: Value(pdfUrl.trim()),
              synopsis: Value(synopsis.trim()),
              releaseYear: Value(releaseYear.trim()),
              genres: Value(genres.trim()),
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
        personalRating: personalRating != null
            ? Value(personalRating)
            : const Value.absent(),
        needlesJson: needlesJson != null
            ? Value(needlesJson)
            : const Value.absent(),
        peopleIdsJson: peopleIdsJson != null
            ? Value(peopleIdsJson)
            : const Value.absent(),
        categoriesJson: categoriesJson != null
            ? Value(categoriesJson)
            : const Value.absent(),
        url: Value(url.trim()),
        notes: Value(notes.trim()),
        consumedDateKey: Value(consumedDateKey),
        coverUrl: Value(coverUrl.trim()),
        pdfUrl: Value(pdfUrl.trim()),
        synopsis: Value(synopsis.trim()),
        releaseYear: Value(releaseYear.trim()),
        genres: Value(genres.trim()),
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

  Stream<List<LibraryCollectionItem>> watchCollectionLinks() {
    return db.select(db.libraryCollectionItems).watch();
  }

  Future<void> removeItemFromCollection(
      String collectionId, String itemId) async {
    await (db.delete(db.libraryCollectionItems)
          ..where((l) =>
              l.collectionId.equals(collectionId) & l.resourceId.equals(itemId)))
        .go();
  }

  Future<void> moveItemBetweenCollections({
    required String itemId,
    String? fromCollectionId,
    required String toCollectionId,
    String? updatedStatus,
  }) async {
    await db.transaction(() async {
      if (fromCollectionId != null && fromCollectionId.isNotEmpty) {
        await (db.delete(db.libraryCollectionItems)
              ..where((l) =>
                  l.collectionId.equals(fromCollectionId) &
                  l.resourceId.equals(itemId)))
            .go();
      }
      await db.into(db.libraryCollectionItems).insert(
            LibraryCollectionItemsCompanion.insert(
              collectionId: toCollectionId,
              resourceId: itemId,
              updatedAt: Value(DateTime.now().toUtc()),
            ),
            mode: InsertMode.insertOrIgnore,
          );
      if (updatedStatus != null) {
        await (db.update(db.libraryItems)..where((i) => i.id.equals(itemId)))
            .write(
          LibraryItemsCompanion(
            status: Value(updatedStatus),
            updatedAt: Value(DateTime.now().toUtc()),
          ),
        );
      }
    });
  }

  Future<void> updateCollection({
    required String id,
    required String name,
    String description = '',
    String colorHex = '#2563EB',
  }) async {
    await (db.update(db.libraryCollections)..where((c) => c.id.equals(id)))
        .write(
      LibraryCollectionsCompanion(
        name: Value(name.trim()),
        description: Value(description.trim()),
        colorHex: Value(colorHex),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
  }

  Future<void> deleteCollection(String id) async {
    await (db.delete(db.libraryCollections)..where((c) => c.id.equals(id)))
        .go();
  }
}
