import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../../../core/events/activity_event_model.dart';
import '../../../core/events/activity_repository.dart';
import '../../../core/services/backup_service.dart';
import '../../../core/services/google_drive_service.dart';
import '../../../core/services/widget_sync_service.dart';

class PlaylistPreset {
  const PlaylistPreset({
    required this.id,
    required this.name,
    required this.artist,
    required this.url,
    required this.createdAt,
  });

  final String id;
  final String name;
  final String artist;
  final String url;
  final DateTime createdAt;
}

class PlaylistTrack {
  const PlaylistTrack({
    required this.id,
    required this.dateKey,
    required this.title,
    required this.artist,
    required this.url,
    required this.createdAt,
  });

  final String id;
  final String dateKey;
  final String title;
  final String artist;
  final String url;
  final DateTime createdAt;
}

class JournalRepository {
  JournalRepository({
    required this.db,
    required this.activityRepo,
  });

  final AppDatabase db;
  final ActivityRepository activityRepo;
  static const _uuid = Uuid();
  final StreamController<String> _playlistChanges =
      StreamController<String>.broadcast();

  Future<List<PlaylistTrack>> getPlaylist(String dateKey) async {
    final rows = await db.customSelect(
      'SELECT id, date_key, title, artist, url, created_at FROM journal_playlist WHERE date_key = ? ORDER BY created_at ASC',
      variables: [Variable.withString(dateKey)],
    ).get();
    return rows
        .map((r) => PlaylistTrack(
              id: r.read<String>('id'),
              dateKey: r.read<String>('date_key'),
              title: r.read<String>('title'),
              artist: r.read<String>('artist'),
              url: r.read<String>('url'),
              createdAt: DateTime.fromMillisecondsSinceEpoch(
                r.read<int>('created_at'),
                isUtc: true,
              ),
            ))
        .toList();
  }

  Stream<List<PlaylistTrack>> watchPlaylist(String dateKey) async* {
    yield await getPlaylist(dateKey);
    await for (final changedKey in _playlistChanges.stream) {
      if (changedKey == dateKey) {
        yield await getPlaylist(dateKey);
      }
    }
  }

  Future<void> addPlaylistTrack({
    required String dateKey,
    required String title,
    String artist = '',
    String url = '',
  }) async {
    final id = _uuid.v4();
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    await db.customInsert(
      'INSERT INTO journal_playlist (id, date_key, title, artist, url, created_at) VALUES (?, ?, ?, ?, ?, ?)',
      variables: [
        Variable.withString(id),
        Variable.withString(dateKey),
        Variable.withString(title.trim()),
        Variable.withString(artist.trim()),
        Variable.withString(url.trim()),
        Variable.withInt(nowMs),
      ],
    );
    _playlistChanges.add(dateKey);
  }

  Future<void> deletePlaylistTrack(String id, String dateKey) async {
    await db.customUpdate(
      'DELETE FROM journal_playlist WHERE id = ?',
      variables: [Variable.withString(id)],
    );
    _playlistChanges.add(dateKey);
  }

  final StreamController<void> _presetChanges =
      StreamController<void>.broadcast();

  Future<List<PlaylistPreset>> getPlaylistPresets() async {
    final rows = await db.customSelect(
      'SELECT id, name, artist, url, created_at FROM playlist_presets ORDER BY name COLLATE NOCASE ASC',
    ).get();
    return rows
        .map((r) => PlaylistPreset(
              id: r.read<String>('id'),
              name: r.read<String>('name'),
              artist: r.read<String>('artist'),
              url: r.read<String>('url'),
              createdAt: DateTime.fromMillisecondsSinceEpoch(
                r.read<int>('created_at'),
                isUtc: true,
              ),
            ))
        .toList();
  }

  Stream<List<PlaylistPreset>> watchPlaylistPresets() async* {
    yield await getPlaylistPresets();
    await for (final _ in _presetChanges.stream) {
      yield await getPlaylistPresets();
    }
  }

  Future<void> addPlaylistPreset({
    required String name,
    String artist = '',
    String url = '',
  }) async {
    final id = _uuid.v4();
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    await db.customInsert(
      'INSERT INTO playlist_presets (id, name, artist, url, created_at) VALUES (?, ?, ?, ?, ?)',
      variables: [
        Variable.withString(id),
        Variable.withString(name.trim()),
        Variable.withString(artist.trim()),
        Variable.withString(url.trim()),
        Variable.withInt(nowMs),
      ],
    );
    _presetChanges.add(null);
  }

  Future<void> deletePlaylistPreset(String id) async {
    await db.customUpdate(
      'DELETE FROM playlist_presets WHERE id = ?',
      variables: [Variable.withString(id)],
    );
    _presetChanges.add(null);
  }

  Stream<JournalEntry?> watchDailyEntry(String dateKey) {
    return (db.select(db.journalEntries)
          ..where((e) => e.dateKey.equals(dateKey))
          ..orderBy([(e) => OrderingTerm.desc(e.updatedAt)])
          ..limit(1))
        .watchSingleOrNull();
  }

  Future<JournalEntry?> getDailyEntry(String dateKey) {
    return (db.select(db.journalEntries)
          ..where((e) => e.dateKey.equals(dateKey))
          ..orderBy([(e) => OrderingTerm.desc(e.updatedAt)])
          ..limit(1))
        .getSingleOrNull();
  }

  Stream<List<JournalEntry>> watchAllEntries({String? search}) {
    return (db.select(db.journalEntries)
          ..orderBy([(e) => OrderingTerm.desc(e.dateKey)]))
        .watch()
        .map((rows) {
      // Ensure at most one entry per dateKey in history view
      final seen = <String>{};
      final deduped = <JournalEntry>[];
      for (final r in rows) {
        if (seen.add(r.dateKey)) {
          deduped.add(r);
        }
      }
      if (search == null || search.trim().isEmpty) return deduped;
      final q = search.trim().toLowerCase();
      return deduped.where((e) {
        return e.contentMarkdown.toLowerCase().contains(q) ||
            e.highlightsJson.toLowerCase().contains(q) ||
            e.learningsJson.toLowerCase().contains(q) ||
            e.dateKey.contains(q);
      }).toList();
    });
  }

  Stream<List<JournalAttachment>> watchAttachments(String entryId) {
    return (db.select(db.journalAttachments)
          ..where((a) => a.entryId.equals(entryId)))
        .watch();
  }

  Future<String> saveDailyEntry({
    required String dateKey,
    String? todayParagraph,
    List<String>? highlights,
    List<String>? learnings,
    int? wakeUpTimeMinutes,
    bool clearWakeUp = false,
    int? sleepTimeMinutes,
    bool clearSleep = false,
    int? mood,
    int? energy,
    String? locationName,
    String? weatherSummary,
    double? latitude,
    double? longitude,
  }) async {
    final existing = await getDailyEntry(dateKey);
    final now = DateTime.now().toUtc();
    final entryId = existing?.id ?? _uuid.v4();

    await db.transaction(() async {
      if (existing == null) {
        await db.into(db.journalEntries).insert(
              JournalEntriesCompanion.insert(
                id: entryId,
                dateKey: dateKey,
                title: Value('Daily Log - $dateKey'),
                contentMarkdown: Value(todayParagraph ?? ''),
                highlightsJson: Value(jsonEncode(highlights ?? const [])),
                learningsJson: Value(jsonEncode(learnings ?? const [])),
                wakeUpTimeMinutes: Value(wakeUpTimeMinutes),
                sleepTimeMinutes: Value(sleepTimeMinutes),
                mood: Value(mood),
                energy: Value(energy),
                locationName: Value(locationName ?? ''),
                weatherSummary: Value(weatherSummary ?? ''),
                latitude: Value(latitude),
                longitude: Value(longitude),
                createdAt: now,
                updatedAt: now,
              ),
            );
      } else {
        await (db.update(db.journalEntries)
              ..where((e) => e.id.equals(existing.id)))
            .write(
          JournalEntriesCompanion(
            contentMarkdown: todayParagraph != null
                ? Value(todayParagraph)
                : const Value.absent(),
            highlightsJson: highlights != null
                ? Value(jsonEncode(highlights))
                : const Value.absent(),
            learningsJson: learnings != null
                ? Value(jsonEncode(learnings))
                : const Value.absent(),
            wakeUpTimeMinutes: clearWakeUp
                ? const Value(null)
                : (wakeUpTimeMinutes != null
                    ? Value(wakeUpTimeMinutes)
                    : const Value.absent()),
            sleepTimeMinutes: clearSleep
                ? const Value(null)
                : (sleepTimeMinutes != null
                    ? Value(sleepTimeMinutes)
                    : const Value.absent()),
            mood: mood != null ? Value(mood) : const Value.absent(),
            energy: energy != null ? Value(energy) : const Value.absent(),
            locationName: locationName != null
                ? Value(locationName)
                : const Value.absent(),
            weatherSummary: weatherSummary != null
                ? Value(weatherSummary)
                : const Value.absent(),
            latitude:
                latitude != null ? Value(latitude) : const Value.absent(),
            longitude:
                longitude != null ? Value(longitude) : const Value.absent(),
            updatedAt: Value(now),
          ),
        );
      }

      await activityRepo.recordEvent(
        type: ActivityEventType.journalCreated,
        occurredAt: now,
        dateKey: dateKey,
        referenceId: entryId,
        metadata: {'dateKey': dateKey},
      );
    });

    unawaited(WidgetSyncService.instance.refreshStreakWidget());
    return entryId;
  }

  Future<JournalAttachment> addAttachment({
    required String entryId,
    required File sourceFile,
    required String mimeType,
  }) async {
    final attDir = await BackupService.attachmentsDir();
    final attId = _uuid.v4();
    final ext = p.extension(sourceFile.path);
    final fileName = p.basename(sourceFile.path);
    final destPath = p.join(attDir.path, '$attId$ext');
    await sourceFile.copy(destPath);
    final size = File(destPath).lengthSync();

    await db.into(db.journalAttachments).insert(
          JournalAttachmentsCompanion.insert(
            id: attId,
            entryId: entryId,
            filePath: destPath,
            fileName: fileName,
            mimeType: Value(mimeType),
            fileSizeBytes: Value(size),
            createdAt: DateTime.now().toUtc(),
          ),
        );

    final saved = await (db.select(db.journalAttachments)
          ..where((a) => a.id.equals(attId)))
        .getSingle();

    unawaited(_uploadAttachmentToDrive(saved));
    return saved;
  }

  Future<void> _uploadAttachmentToDrive(JournalAttachment att) async {
    final driveId = await GoogleDriveService.instance.uploadAttachment(
      File(att.filePath),
      mimeType: att.mimeType,
    );
    if (driveId != null && driveId.isNotEmpty) {
      await (db.update(db.journalAttachments)
            ..where((a) => a.id.equals(att.id)))
          .write(
        JournalAttachmentsCompanion(
          driveFileId: Value(driveId),
          updatedAt: Value(DateTime.now().toUtc()),
        ),
      );
    }
  }

  Future<void> deleteAttachment(JournalAttachment att) async {
    await (db.delete(db.journalAttachments)..where((a) => a.id.equals(att.id)))
        .go();
    final f = File(att.filePath);
    if (f.existsSync()) {
      await f.delete();
    }
    if (att.driveFileId != null && att.driveFileId!.isNotEmpty) {
      unawaited(GoogleDriveService.instance.deleteFile(att.driveFileId!));
    }
  }

  static List<String> decodeStringList(String jsonStr) {
    try {
      final decoded = jsonDecode(jsonStr);
      if (decoded is List) return decoded.map((e) => e.toString()).toList();
    } catch (_) {}
    return const [];
  }

  static String formatMinutesOfDay(int? mins) {
    if (mins == null) return 'Not set';
    final h24 = (mins ~/ 60) % 24;
    final m = mins % 60;
    final period = h24 >= 12 ? 'PM' : 'AM';
    final h12 = h24 % 12 == 0 ? 12 : h24 % 12;
    return '$h12:${m.toString().padLeft(2, '0')} $period';
  }
}
