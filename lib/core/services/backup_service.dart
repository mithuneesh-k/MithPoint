import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../database/app_database.dart';
import 'preferences_service.dart';

class BackupResult {
  const BackupResult({
    required this.filePath,
    required this.fileCount,
    required this.sizeBytes,
  });

  final String filePath;
  final int fileCount;
  final int sizeBytes;
}

class RestoreValidationResult {
  const RestoreValidationResult({
    required this.isValid,
    required this.message,
    this.attachmentCount = 0,
  });

  final bool isValid;
  final String message;
  final int attachmentCount;
}

class BackupService {
  BackupService({
    required this.db,
    required this.prefs,
  });

  final AppDatabase db;
  final PreferencesService prefs;

  static Future<Directory> attachmentsDir() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docs.path, 'attachments'));
    if (!dir.existsSync()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<BackupResult> createBackupZip() async {
    final docs = await getApplicationDocumentsDirectory();
    final backupsDir = Directory(p.join(docs.path, 'backups'));
    if (!backupsDir.existsSync()) {
      await backupsDir.create(recursive: true);
    }

    final timestamp = DateTime.now()
        .toIso8601String()
        .replaceAll(':', '-')
        .split('.')
        .first;
    final zipPath = p.join(backupsDir.path, 'mithpoint_backup_$timestamp.zip');

    // Checkpoint WAL so the main sqlite file has all committed transactions.
    await db.customStatement('PRAGMA wal_checkpoint(FULL);');

    final dbFile = await AppDatabase.databaseFile();
    final attDir = await attachmentsDir();

    final encoder = ZipFileEncoder();
    encoder.create(zipPath);

    var fileCount = 0;
    if (dbFile.existsSync()) {
      await encoder.addFile(dbFile, 'mithpoint.sqlite');
      fileCount++;
    }

    final manifest = {
      'app': 'MithPoint',
      'schemaVersion': db.schemaVersion,
      'createdAt': DateTime.now().toUtc().toIso8601String(),
      'preferences': prefs.exportForBackup(),
    };
    final manifestBytes = utf8.encode(jsonEncode(manifest));
    encoder.addArchiveFile(
      ArchiveFile('manifest.json', manifestBytes.length, manifestBytes),
    );
    fileCount++;

    if (attDir.existsSync()) {
      for (final entity in attDir.listSync(recursive: true)) {
        if (entity is File) {
          final rel = p.relative(entity.path, from: attDir.path);
          await encoder.addFile(entity, p.join('attachments', rel));
          fileCount++;
        }
      }
    }

    encoder.close();
    final zipFile = File(zipPath);
    final size = zipFile.existsSync() ? zipFile.lengthSync() : 0;
    await prefs.recordBackupStatus('Backup created ($fileCount files)');
    return BackupResult(filePath: zipPath, fileCount: fileCount, sizeBytes: size);
  }

  Future<RestoreValidationResult> validateBackupZip(String zipPath) async {
    final file = File(zipPath);
    if (!file.existsSync()) {
      return const RestoreValidationResult(
        isValid: false,
        message: 'Selected backup file does not exist.',
      );
    }
    try {
      final bytes = await file.readAsBytes();
      final archive = ZipDecoder().decodeBytes(bytes);
      final hasDb = archive.any((f) => f.name == 'mithpoint.sqlite');
      final hasManifest = archive.any((f) => f.name == 'manifest.json');
      if (!hasDb || !hasManifest) {
        return const RestoreValidationResult(
          isValid: false,
          message: 'Invalid MithPoint backup: missing database or manifest.',
        );
      }
      final manifestFile =
          archive.firstWhere((f) => f.name == 'manifest.json');
      final manifestJson =
          jsonDecode(utf8.decode(manifestFile.content as List<int>))
              as Map<String, dynamic>;
      if (manifestJson['app'] != 'MithPoint') {
        return const RestoreValidationResult(
          isValid: false,
          message: 'Backup manifest does not belong to MithPoint.',
        );
      }
      final attCount = archive
          .where((f) => f.isFile && f.name.startsWith('attachments/'))
          .length;
      return RestoreValidationResult(
        isValid: true,
        message: 'Valid MithPoint backup (${manifestJson['createdAt']}).',
        attachmentCount: attCount,
      );
    } catch (e) {
      return RestoreValidationResult(
        isValid: false,
        message: 'Failed to read backup archive: $e',
      );
    }
  }

  Future<void> restoreFromBackupZip(String zipPath) async {
    final validation = await validateBackupZip(zipPath);
    if (!validation.isValid) {
      throw StateError(validation.message);
    }

    final bytes = await File(zipPath).readAsBytes();
    final archive = ZipDecoder().decodeBytes(bytes);

    await db.close();

    final dbFile = await AppDatabase.databaseFile();
    final dbEntry = archive.firstWhere((f) => f.name == 'mithpoint.sqlite');
    await dbFile.writeAsBytes(dbEntry.content as List<int>, flush: true);

    final walFile = File('${dbFile.path}-wal');
    final shmFile = File('${dbFile.path}-shm');
    if (walFile.existsSync()) await walFile.delete();
    if (shmFile.existsSync()) await shmFile.delete();

    final attDir = await attachmentsDir();
    for (final entry in archive) {
      if (entry.isFile && entry.name.startsWith('attachments/')) {
        final rel = entry.name.substring('attachments/'.length);
        final outFile = File(p.join(attDir.path, rel));
        await outFile.parent.create(recursive: true);
        await outFile.writeAsBytes(entry.content as List<int>, flush: true);
      }
    }

    final manifestEntry =
        archive.firstWhere((f) => f.name == 'manifest.json');
    final manifestJson =
        jsonDecode(utf8.decode(manifestEntry.content as List<int>))
            as Map<String, dynamic>;
    if (manifestJson['preferences'] is Map<String, dynamic>) {
      await prefs.importFromBackup(jsonEncode(manifestJson['preferences']));
    }
    await prefs.recordBackupStatus('Restored from backup');
  }
}
