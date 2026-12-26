import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/providers/core_providers.dart';
import '../../../core/providers/module_providers.dart';
import '../../../core/services/timezone_service.dart';
import '../data/export_service.dart';

class ExportCentreScreen extends ConsumerStatefulWidget {
  const ExportCentreScreen({super.key});

  @override
  ConsumerState<ExportCentreScreen> createState() => _ExportCentreScreenState();
}

class _ExportCentreScreenState extends ConsumerState<ExportCentreScreen> {
  ExportRangePreset _rangePreset = ExportRangePreset.singleDay;
  ExportFormat _format = ExportFormat.markdown;
  final Set<ExportSection> _sections = ExportSection.values.toSet();
  bool _includeEmpty = false;
  late DateTime _customStart;
  late DateTime _customEnd;
  String? _preview;
  bool _generating = false;

  @override
  void initState() {
    super.initState();
    final selected = TimezoneService.instance
        .parseDateKey(ref.read(selectedDateKeyProvider));
    _customStart = selected;
    _customEnd = selected;
  }

  (DateTime, DateTime) _resolvedRange() {
    final now = TimezoneService.instance.now();
    final today = DateTime(now.year, now.month, now.day);
    return switch (_rangePreset) {
      ExportRangePreset.singleDay => (
          TimezoneService.instance
              .parseDateKey(ref.read(selectedDateKeyProvider)),
          TimezoneService.instance
              .parseDateKey(ref.read(selectedDateKeyProvider)),
        ),
      ExportRangePreset.currentWeek => (
          today.subtract(Duration(days: today.weekday - 1)),
          today,
        ),
      ExportRangePreset.previousWeek => (
          today.subtract(Duration(days: today.weekday + 6)),
          today.subtract(Duration(days: today.weekday)),
        ),
      ExportRangePreset.currentMonth => (
          DateTime(now.year, now.month, 1),
          today,
        ),
      ExportRangePreset.previousMonth => (
          DateTime(now.year, now.month - 1, 1),
          DateTime(now.year, now.month, 0),
        ),
      ExportRangePreset.custom => (_customStart, _customEnd),
    };
  }

  Future<String> _buildOutput() async {
    setState(() => _generating = true);
    final (start, end) = _resolvedRange();
    final svc = ExportCentreService(
      db: ref.read(appDatabaseProvider),
      journalRepo: ref.read(journalRepositoryProvider),
      habitsRepo: ref.read(habitsRepositoryProvider),
      lifestyleRepo: ref.read(lifestyleRepositoryProvider),
    );
    final out = await svc.generateExport(
      startDate: start,
      endDate: end,
      sections: _sections,
      format: _format,
      includeEmptySections: _includeEmpty,
    );
    if (mounted) {
      setState(() {
        _preview = out;
        _generating = false;
      });
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final (start, end) = _resolvedRange();
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Export Centre')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Date Range',
                      style:
                          TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: ExportRangePreset.values.map((p) {
                      return ChoiceChip(
                        label: Text(p.label),
                        selected: _rangePreset == p,
                        onSelected: (_) => setState(() {
                          _rangePreset = p;
                          _preview = null;
                        }),
                      );
                    }).toList(),
                  ),
                  if (_rangePreset == ExportRangePreset.custom) ...[
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final range = await showDateRangePicker(
                          context: context,
                          firstDate: DateTime(2015),
                          lastDate: DateTime(2035),
                          initialDateRange: DateTimeRange(
                              start: _customStart, end: _customEnd),
                        );
                        if (range != null) {
                          setState(() {
                            _customStart = range.start;
                            _customEnd = range.end;
                            _preview = null;
                          });
                        }
                      },
                      icon: const Icon(LucideIcons.calendar_days, size: 18),
                      label: Text(
                          '${DateFormat('dd-MM-yyyy').format(start)} – ${DateFormat('dd-MM-yyyy').format(end)}'),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text('Sections',
                            style: TextStyle(
                                fontWeight: FontWeight.w700, fontSize: 15)),
                      ),
                      TextButton(
                        onPressed: () => setState(() {
                          _sections.addAll(ExportSection.values);
                          _preview = null;
                        }),
                        child: const Text('All'),
                      ),
                      TextButton(
                        onPressed: () => setState(() {
                          _sections.clear();
                          _preview = null;
                        }),
                        child: const Text('None'),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: ExportSection.values.map((s) {
                      return FilterChip(
                        label: Text(s.label),
                        selected: _sections.contains(s),
                        onSelected: (v) => setState(() {
                          if (v) {
                            _sections.add(s);
                          } else {
                            _sections.remove(s);
                          }
                          _preview = null;
                        }),
                      );
                    }).toList(),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Include empty sections'),
                    value: _includeEmpty,
                    onChanged: (v) => setState(() {
                      _includeEmpty = v;
                      _preview = null;
                    }),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Format',
                      style:
                          TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                  const SizedBox(height: 10),
                  SegmentedButton<ExportFormat>(
                    segments: ExportFormat.values
                        .map((f) => ButtonSegment(
                              value: f,
                              label: Text(f.extension.toUpperCase()),
                            ))
                        .toList(),
                    selected: {_format},
                    onSelectionChanged: (s) => setState(() {
                      _format = s.first;
                      _preview = null;
                    }),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _sections.isEmpty || _generating
                      ? null
                      : _buildOutput,
                  icon: const Icon(LucideIcons.eye, size: 18),
                  label: const Text('Preview'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _sections.isEmpty || _generating
                      ? null
                      : () async {
                          final text = _preview ?? await _buildOutput();
                          await Clipboard.setData(ClipboardData(text: text));
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text('Copied to clipboard')),
                            );
                          }
                        },
                  icon: const Icon(LucideIcons.copy, size: 18),
                  label: const Text('Copy'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.icon(
                  onPressed: _sections.isEmpty || _generating
                      ? null
                      : () async {
                          final text = _preview ?? await _buildOutput();
                          final dir = await getTemporaryDirectory();
                          final file = File(p.join(dir.path,
                              'mithpoint_export.${_format.extension}'));
                          await file.writeAsString(text);
                          await Share.shareXFiles([XFile(file.path)],
                              text: 'MithPoint Export');
                        },
                  icon: const Icon(LucideIcons.share_2, size: 18),
                  label: const Text('Share'),
                ),
              ),
            ],
          ),
          if (_preview != null) ...[
            const SizedBox(height: 16),
            Card(
              color: cs.surfaceContainerLow,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: SelectableText(
                  _preview!,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
