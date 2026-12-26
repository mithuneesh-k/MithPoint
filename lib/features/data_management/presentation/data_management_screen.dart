import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/providers/core_providers.dart';
import '../../../core/providers/module_providers.dart';
import '../../../core/services/timezone_service.dart';
import '../../../core/services/widget_sync_service.dart';
import '../../export/data/export_service.dart';
import '../data/data_management_service.dart';

final dataManagementServiceProvider = Provider<DataManagementService>((ref) {
  return DataManagementService(
    db: ref.watch(appDatabaseProvider),
    prefs: ref.watch(preferencesServiceProvider),
    activityRepo: ref.watch(activityRepositoryProvider),
    peopleRepo: ref.watch(peopleRepositoryProvider),
  );
});

class DataManagementScreen extends ConsumerStatefulWidget {
  const DataManagementScreen({super.key, this.initialTab = 0});

  final int initialTab;

  @override
  ConsumerState<DataManagementScreen> createState() =>
      _DataManagementScreenState();
}

class _DataManagementScreenState extends ConsumerState<DataManagementScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabs;

  // Import state
  ImportFormat _importFormat = ImportFormat.autoJson;
  CsvImportTarget _csvTarget = CsvImportTarget.finance;
  ParsedImportBundle? _parsedImport;
  Set<DataModuleKey> _importModules = Set.of(DataModuleKey.values);
  bool _overwriteExisting = false;
  bool _importing = false;
  String? _pickedFileName;

  // Export state
  String _exportFormat = 'json'; // json, csv, md, txt
  String _exportRange = 'all'; // all, week, month, custom
  late DateTime _customStart;
  late DateTime _customEnd;
  Set<DataModuleKey> _exportModules = Set.of(DataModuleKey.values);
  String _exportPreview = '';
  bool _exporting = false;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.initialTab.clamp(0, 1),
    );
    final now = TimezoneService.instance.now();
    _customStart = DateTime(now.year, now.month, 1);
    _customEnd = DateTime(now.year, now.month, now.day);
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Data Management'),
        bottom: TabBar(
          controller: _tabs,
          tabs: const [
            Tab(icon: Icon(LucideIcons.download), text: 'Import (A–Z)'),
            Tab(icon: Icon(LucideIcons.upload), text: 'Export (A–Z)'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          _buildImportTab(context),
          _buildExportTab(context),
        ],
      ),
    );
  }

  Widget _buildImportTab(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '1. Choose Import Format',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: ImportFormat.values.map((f) {
                    return ChoiceChip(
                      label: Text(f.label),
                      selected: _importFormat == f,
                      onSelected: (_) => setState(() {
                        _importFormat = f;
                        _parsedImport = null;
                      }),
                    );
                  }).toList(),
                ),
                if (_importFormat == ImportFormat.csv) ...[
                  const SizedBox(height: 12),
                  DropdownButtonFormField<CsvImportTarget>(
                    value: _csvTarget,
                    decoration: const InputDecoration(
                      labelText: 'Target Module for CSV Rows',
                    ),
                    items: CsvImportTarget.values
                        .map((t) =>
                            DropdownMenuItem(value: t, child: Text(t.label)))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _csvTarget = v);
                    },
                  ),
                ],
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _pickImportFile,
                        icon: const Icon(LucideIcons.folder_open),
                        label: Text(_pickedFileName == null
                            ? 'Select File'
                            : _pickedFileName!),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.tonalIcon(
                      onPressed: _downloadTemplate,
                      icon: const Icon(LucideIcons.download),
                      label: const Text('Template'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        if (_parsedImport != null) ...[
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '2. Preview (${_parsedImport!.totalItems} items detected)',
                          style: const TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 15),
                        ),
                      ),
                      TextButton(
                        onPressed: () => setState(() {
                          if (_importModules.length ==
                              _parsedImport!.counts.length) {
                            _importModules.clear();
                          } else {
                            _importModules =
                                Set.of(_parsedImport!.counts.keys);
                          }
                        }),
                        child: const Text('Toggle All'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  if (_parsedImport!.counts.isEmpty)
                    Text(
                      'No matching MithPoint records found in this file.',
                      style: TextStyle(color: cs.error),
                    )
                  else
                    for (final entry in _parsedImport!.counts.entries)
                      CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(entry.key.label),
                        subtitle: Text('${entry.value} items'),
                        value: _importModules.contains(entry.key),
                        onChanged: (v) {
                          setState(() {
                            if (v == true) {
                              _importModules.add(entry.key);
                            } else {
                              _importModules.remove(entry.key);
                            }
                          });
                        },
                      ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Update existing matching IDs'),
                    subtitle: const Text(
                        'Off = safely skip duplicates; On = merge/update existing records'),
                    value: _overwriteExisting,
                    onChanged: (v) => setState(() => _overwriteExisting = v),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _importing || _importModules.isEmpty
                          ? null
                          : _runImport,
                      icon: const Icon(LucideIcons.check),
                      label: Text(_importing ? 'Importing...' : 'Import Now'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildExportTab(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '1. Export Format',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
                const SizedBox(height: 10),
                SegmentedButton<String>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: 'json', label: Text('JSON (A–Z)')),
                    ButtonSegment(value: 'csv', label: Text('CSV')),
                    ButtonSegment(value: 'md', label: Text('Markdown')),
                    ButtonSegment(value: 'txt', label: Text('Text')),
                  ],
                  selected: {_exportFormat},
                  onSelectionChanged: (s) =>
                      setState(() => _exportFormat = s.first),
                ),
                const SizedBox(height: 14),
                const Text(
                  '2. Date Range',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final r in [
                      ('all', 'All Time'),
                      ('week', 'This Week'),
                      ('month', 'This Month'),
                    ])
                      ChoiceChip(
                        label: Text(r.$2),
                        selected: _exportRange == r.$1,
                        onSelected: (_) => setState(() => _exportRange = r.$1),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        '3. Modules to Export',
                        style: TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 15),
                      ),
                    ),
                    TextButton(
                      onPressed: () => setState(() {
                        if (_exportModules.length ==
                            DataModuleKey.values.length) {
                          _exportModules.clear();
                        } else {
                          _exportModules = Set.of(DataModuleKey.values);
                        }
                      }),
                      child: const Text('All / None'),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: DataModuleKey.values.map((m) {
                    return FilterChip(
                      label: Text(m.name.toUpperCase(),
                          style: const TextStyle(fontSize: 11.5)),
                      selected: _exportModules.contains(m),
                      onSelected: (v) {
                        setState(() {
                          if (v) {
                            _exportModules.add(m);
                          } else {
                            _exportModules.remove(m);
                          }
                        });
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.tonalIcon(
                        onPressed: _exporting || _exportModules.isEmpty
                            ? null
                            : _generatePreview,
                        icon: const Icon(LucideIcons.eye),
                        label: const Text('Preview'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _exporting || _exportModules.isEmpty
                            ? null
                            : _shareExportFile,
                        icon: const Icon(LucideIcons.share),
                        label: const Text('Share / Save'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        if (_exportPreview.isNotEmpty) ...[
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text('Preview',
                            style: TextStyle(fontWeight: FontWeight.w700)),
                      ),
                      IconButton(
                        tooltip: 'Copy',
                        icon: const Icon(LucideIcons.copy, size: 18),
                        onPressed: () {
                          Clipboard.setData(
                              ClipboardData(text: _exportPreview));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                                content: Text('Copied export to clipboard')),
                          );
                        },
                      ),
                    ],
                  ),
                  SelectableText(
                    _exportPreview.length > 3500
                        ? '${_exportPreview.substring(0, 3500)}\n... (truncated preview)'
                        : _exportPreview,
                    style: const TextStyle(fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _pickImportFile() async {
    final res = await FilePicker.platform.pickFiles(type: FileType.any);
    if (res == null || res.files.single.path == null) return;
    final path = res.files.single.path!;
    try {
      String raw;
      if (path.toLowerCase().endsWith('.zip')) {
        final bytes = await File(path).readAsBytes();
        final archive = ZipDecoder().decodeBytes(bytes);
        final jsonEntry = archive.files.firstWhere(
          (f) => f.isFile && f.name.toLowerCase().endsWith('.json'),
          orElse: () => throw const FormatException('No .json file found inside ZIP archive.'),
        );
        raw = utf8.decode(jsonEntry.content as List<int>);
      } else {
        raw = await File(path).readAsString();
      }
      final svc = ref.read(dataManagementServiceProvider);
      final parsed = svc.parseInput(
        content: raw,
        format: _importFormat,
        csvTarget: _csvTarget,
      );
      if (mounted) {
        setState(() {
          _pickedFileName = p.basename(path);
          _parsedImport = parsed;
          _importModules = Set.of(parsed.counts.keys);
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not parse file: $e')),
        );
      }
    }
  }

  Future<void> _downloadTemplate() async {
    final svc = ref.read(dataManagementServiceProvider);
    final content = svc.generateTemplate(_importFormat, csvTarget: _csvTarget);
    final dir = await getTemporaryDirectory();
    final name = _importFormat == ImportFormat.csv
        ? 'mithpoint_template_${_csvTarget.name}.csv'
        : 'mithpoint_template_${_importFormat.name}.${_importFormat.ext}';
    final file = File(p.join(dir.path, name));
    await file.writeAsString(content);
    await Share.shareXFiles(
      [XFile(file.path)],
      text: 'MithPoint Import Template ($name)',
    );
  }

  Future<void> _runImport() async {
    if (_parsedImport == null) return;
    setState(() => _importing = true);
    try {
      final svc = ref.read(dataManagementServiceProvider);
      final outcome = await svc.executeImport(
        bundle: _parsedImport!,
        selectedModules: _importModules,
        overwriteExisting: _overwriteExisting,
      );
      await WidgetSyncService.instance.refreshStreakWidget();
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(outcome.summary)));
        setState(() {
          _importing = false;
          _parsedImport = null;
          _pickedFileName = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _importing = false);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Import failed: $e')));
      }
    }
  }

  Future<String> _buildExportText() async {
    final tz = TimezoneService.instance;
    final now = tz.now();
    String? startKey;
    String? endKey;
    DateTime startDt = DateTime(2020, 1, 1);
    DateTime endDt = now;

    if (_exportRange == 'week') {
      startDt = now.subtract(Duration(days: now.weekday - 1));
      startKey = tz.dateKeyFor(startDt);
      endKey = tz.dateKeyFor(endDt);
    } else if (_exportRange == 'month') {
      startDt = DateTime(now.year, now.month, 1);
      startKey = tz.dateKeyFor(startDt);
      endKey = tz.dateKeyFor(endDt);
    }

    if (_exportFormat == 'json') {
      return ref.read(dataManagementServiceProvider).exportJson(
            modules: _exportModules,
            startDateKey: startKey,
            endDateKey: endKey,
          );
    }

    final exportSvc = ExportCentreService(
      db: ref.read(appDatabaseProvider),
      journalRepo: ref.read(journalRepositoryProvider),
      habitsRepo: ref.read(habitsRepositoryProvider),
      lifestyleRepo: ref.read(lifestyleRepositoryProvider),
    );
    final fmt = switch (_exportFormat) {
      'csv' => ExportFormat.csv,
      'md' => ExportFormat.markdown,
      _ => ExportFormat.plainText,
    };
    return exportSvc.generateExport(
      startDate: _exportRange == 'all' ? _customStart : startDt,
      endDate: _exportRange == 'all' ? _customEnd : endDt,
      sections: Set.of(ExportSection.values),
      format: fmt,
    );
  }

  Future<void> _generatePreview() async {
    setState(() => _exporting = true);
    final text = await _buildExportText();
    if (mounted) {
      setState(() {
        _exportPreview = text;
        _exporting = false;
      });
    }
  }

  Future<void> _shareExportFile() async {
    setState(() => _exporting = true);
    final text = await _buildExportText();
    final dir = await getTemporaryDirectory();
    final file = File(p.join(dir.path, 'mithpoint_export.$_exportFormat'));
    await file.writeAsString(text);
    if (mounted) setState(() => _exporting = false);
    await Share.shareXFiles([XFile(file.path)], text: 'MithPoint Data Export');
  }
}
