import 'dart:io';

import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

class _DriveAuthClient extends http.BaseClient {
  _DriveAuthClient(this._headers);
  final Map<String, String> _headers;
  final http.Client _inner = http.Client();

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    return _inner.send(request..headers.addAll(_headers));
  }
}

/// Lightweight Google Drive helper (uses `drive.file` scope so MithPoint only
/// accesses files it creates, storing `drive_file_id` in MithDB instead of blobs).
class GoogleDriveService {
  GoogleDriveService._();
  static final GoogleDriveService instance = GoogleDriveService._();

  static const _folderName = 'MithPoint Attachments';
  final GoogleSignIn _googleSignIn = GoogleSignIn(
    scopes: const [drive.DriveApi.driveFileScope],
  );

  Future<drive.DriveApi?> _getApi({bool interactive = false}) async {
    var account = _googleSignIn.currentUser;
    account ??= await _googleSignIn.signInSilently();
    if (account == null && interactive) {
      account = await _googleSignIn.signIn();
    }
    if (account == null) return null;
    final headers = await account.authHeaders;
    return drive.DriveApi(_DriveAuthClient(headers));
  }

  Future<String?> _getOrCreateFolderId(drive.DriveApi api) async {
    final res = await api.files.list(
      q: "name = '$_folderName' and mimeType = 'application/vnd.google-apps.folder' and trashed = false",
      spaces: 'drive',
      $fields: 'files(id, name)',
    );
    if (res.files != null && res.files!.isNotEmpty) {
      return res.files!.first.id;
    }
    final folder = drive.File()
      ..name = _folderName
      ..mimeType = 'application/vnd.google-apps.folder';
    final created = await api.files.create(folder, $fields: 'id');
    return created.id;
  }

  /// Upload a local file to `MithPoint Attachments` in Google Drive.
  /// Returns the created Drive file ID, or null if not signed in / offline.
  Future<String?> uploadAttachment(
    File file, {
    required String mimeType,
    bool interactive = false,
  }) async {
    if (!file.existsSync()) return null;
    try {
      final api = await _getApi(interactive: interactive);
      if (api == null) return null;
      final folderId = await _getOrCreateFolderId(api);
      final meta = drive.File()
        ..name = p.basename(file.path)
        ..parents = folderId != null ? [folderId] : null;
      final media = drive.Media(file.openRead(), file.lengthSync(),
          contentType: mimeType);
      final created = await api.files.create(
        meta,
        uploadMedia: media,
        $fields: 'id',
      );
      return created.id;
    } catch (_) {
      return null;
    }
  }

  Future<void> deleteFile(String driveFileId) async {
    try {
      final api = await _getApi(interactive: false);
      if (api == null) return;
      await api.files.delete(driveFileId);
    } catch (_) {
      // Ignore if offline or already deleted on Drive.
    }
  }
}
