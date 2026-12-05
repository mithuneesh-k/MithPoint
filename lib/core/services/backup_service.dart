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
