import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter/services.dart';

class AppReleaseInfo {
  const AppReleaseInfo({
    required this.version,
    required this.tagName,
    required this.releaseNotes,
    required this.apkUrl,
    required this.apkName,
  });

  final String version;
  final String tagName;
  final String releaseNotes;
  final String apkUrl;
  final String apkName;
}

class AppUpdateService {
  AppUpdateService._();
  static final AppUpdateService instance = AppUpdateService._();

  static const _channel = MethodChannel('com.mithpoint.mithpoint/updater');
  static const _latestReleaseApi =
      'https://api.github.com/repos/mithuneesh-k/MithPoint/releases/latest';
  static const fallbackCurrentVersion = '1.3.0';

  /// Compares two semver strings (e.g. "v1.2.0" vs "1.1.0+2").
  static bool isNewerVersion(String latestRaw, String currentRaw) {
    List<int> parse(String s) {
      final cleaned = s.trim().replaceFirst(RegExp(r'^[vV]'), '').split('+').first;
      final parts = cleaned.split('.');
      return [
        if (parts.isNotEmpty) int.tryParse(parts[0]) ?? 0 else 0,
        if (parts.length > 1) int.tryParse(parts[1]) ?? 0 else 0,
        if (parts.length > 2) int.tryParse(parts[2]) ?? 0 else 0,
      ];
    }

    final a = parse(latestRaw);
    final b = parse(currentRaw);
    for (var i = 0; i < 3; i++) {
      if (a[i] > b[i]) return true;
      if (a[i] < b[i]) return false;
    }
    return false;
  }

  Future<String> getCurrentVersion() async {
    try {
      final v = await _channel.invokeMethod<String>('getVersion');
      if (v != null && v.trim().isNotEmpty) return v.trim();
    } catch (_) {}
    return fallbackCurrentVersion;
  }

  Future<AppReleaseInfo?> checkForUpdate() async {
    final current = await getCurrentVersion();
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final req = await client.getUrl(Uri.parse(_latestReleaseApi));
      req.headers.set(HttpHeaders.acceptHeader, 'application/vnd.github+json');
      req.headers.set(HttpHeaders.userAgentHeader, 'MithPoint-App');
      final res = await req.close();
      if (res.statusCode != 200) return null;

      final body = await res.transform(utf8.decoder).join();
      final json = jsonDecode(body) as Map<String, dynamic>;
      final tagName = (json['tag_name'] as String? ?? '').trim();
      if (tagName.isEmpty || !isNewerVersion(tagName, current)) {
        return null;
      }

      final assets = (json['assets'] as List?)?.cast<Map<String, dynamic>>() ??
          const <Map<String, dynamic>>[];
      Map<String, dynamic>? apkAsset;
      for (final a in assets) {
        final name = (a['name'] as String? ?? '').toLowerCase();
        if (name == 'mithpoint.apk') {
          apkAsset = a;
          break;
        }
        if (name.endsWith('.apk')) {
          apkAsset ??= a;
        }
      }
      if (apkAsset == null) return null;

      final url = apkAsset['browser_download_url'] as String? ?? '';
      if (url.isEmpty) return null;

      return AppReleaseInfo(
        version: tagName.replaceFirst(RegExp(r'^[vV]'), ''),
        tagName: tagName,
        releaseNotes: (json['body'] as String? ?? '').trim(),
        apkUrl: url,
        apkName: apkAsset['name'] as String? ?? 'MithPoint.apk',
      );
    } finally {
      client.close(force: true);
    }
  }

  Future<void> downloadAndInstall(
    AppReleaseInfo info,
    void Function(double progress) onProgress,
  ) async {
    final cacheDir = await _channel.invokeMethod<String>('getCacheDir');
    if (cacheDir == null || cacheDir.isEmpty) {
      throw StateError('Unable to access cache directory');
    }
    final targetPath = '$cacheDir/MithPoint-${info.version}.apk';
    final file = File(targetPath);
    if (await file.exists()) {
      await file.delete();
    }

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final req = await client.getUrl(Uri.parse(info.apkUrl));
      req.headers.set(HttpHeaders.userAgentHeader, 'MithPoint-App');
      final res = await req.close();
      if (res.statusCode != 200) {
        throw HttpException('Download failed with HTTP ${res.statusCode}');
      }

      final total = res.contentLength;
      var received = 0;
      final sink = file.openWrite();
      await for (final chunk in res) {
        sink.add(chunk);
        received += chunk.length;
        if (total > 0) {
          onProgress((received / total).clamp(0.0, 1.0));
        }
      }
      await sink.flush();
      await sink.close();
      onProgress(1.0);
    } finally {
      client.close(force: true);
    }

    await _channel.invokeMethod('installApk', {'filePath': targetPath});
  }

  static Future<void> showUpdateDialog(
    BuildContext context,
    AppReleaseInfo info,
  ) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _UpdateDialog(info: info),
    );
  }
}

class _UpdateDialog extends StatefulWidget {
  const _UpdateDialog({required this.info});
  final AppReleaseInfo info;

  @override
  State<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<_UpdateDialog> {
  bool _downloading = false;
  double _progress = 0;
  String? _error;

  @override
  Widget build(BuildContext context) {
    final notes = widget.info.releaseNotes.isEmpty
        ? 'A new MithPoint release is ready to install.'
        : widget.info.releaseNotes;
    return AlertDialog(
      title: Text('Update Available (${widget.info.tagName})'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 180),
            child: SingleChildScrollView(
              child: Text(notes, style: const TextStyle(fontSize: 13)),
            ),
          ),
          if (_downloading) ...[
            const SizedBox(height: 16),
            LinearProgressIndicator(value: _progress > 0 ? _progress : null),
            const SizedBox(height: 6),
            Text(
              'Downloading ${(_progress * 100).round()}%...',
              style: const TextStyle(fontSize: 12),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(
              _error!,
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.error,
              ),
            ),
          ],
        ],
      ),
      actions: [
        if (!_downloading)
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Later'),
          ),
        FilledButton.icon(
          onPressed: _downloading
              ? null
              : () async {
                  setState(() {
                    _downloading = true;
                    _error = null;
                    _progress = 0;
                  });
                  try {
                    await AppUpdateService.instance.downloadAndInstall(
                      widget.info,
                      (p) {
                        if (mounted) setState(() => _progress = p);
                      },
                    );
                    if (mounted) Navigator.pop(context);
                  } catch (e) {
                    if (mounted) {
                      setState(() {
                        _downloading = false;
                        _error = 'Failed to update: $e';
                      });
                    }
                  }
                },
          icon: const Icon(LucideIcons.download, size: 18),
          label: const Text('Update Now'),
        ),
      ],
    );
  }
}
