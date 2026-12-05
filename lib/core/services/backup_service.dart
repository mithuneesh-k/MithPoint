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
