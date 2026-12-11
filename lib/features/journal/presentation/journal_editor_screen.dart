import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/module_providers.dart';
import '../../../core/services/timezone_service.dart';
import '../data/journal_repository.dart';

class JournalEditorScreen extends ConsumerStatefulWidget {
  const JournalEditorScreen({
    super.key,
    required this.dateKey,
    this.existing,
  });

  final String dateKey;
  final JournalEntry? existing;

  @override
  ConsumerState<JournalEditorScreen> createState() =>
      _JournalEditorScreenState();
}

class _JournalEditorScreenState extends ConsumerState<JournalEditorScreen> {
  late TextEditingController _titleCtrl;
  late TextEditingController _bodyCtrl;
  late TextEditingController _tagsCtrl;
  int? _mood;
  int? _energy;
  bool _isReflection = false;
  String? _entryId;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _entryId = e?.id;
    _titleCtrl = TextEditingController(text: e?.title ?? '');
    _bodyCtrl = TextEditingController(text: e?.contentMarkdown ?? '');
    _tagsCtrl = TextEditingController(
      text: e != null ? JournalRepository.decodeTags(e.tagsJson).join(', ') : '',
    );
    _mood = e?.mood;
    _energy = e?.energy;
    _isReflection = e?.isDailyReflection ?? false;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _bodyCtrl.dispose();
    _tagsCtrl.dispose();
    super.dispose();
  }

  void _insertFormatting(String prefix, [String suffix = '']) {
    final text = _bodyCtrl.text;
    final sel = _bodyCtrl.selection;
    final start = sel.isValid ? sel.start : text.length;
    final end = sel.isValid ? sel.end : text.length;
    final selected = text.substring(start, end);
    final inserted = '$prefix$selected$suffix';
    _bodyCtrl.value = TextEditingValue(
      text: text.replaceRange(start, end, inserted),
      selection: TextSelection.collapsed(offset: start + inserted.length),
    );
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(journalRepositoryProvider);
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(TimezoneService.instance.formatDisplayDate(widget.dateKey)),
        actions: [
          if (widget.existing == null)
            IconButton(
              tooltip: 'Use Template',
              icon: const Icon(Icons.auto_awesome_outlined),
              onPressed: () => _pickTemplate(context, repo),
            ),
          IconButton(
            tooltip: 'Attach Photo',
            icon: const Icon(Icons.add_photo_alternate_outlined),
            onPressed: () => _attachImage(repo),
          ),
          IconButton(
            tooltip: 'Attach File',
            icon: const Icon(Icons.attach_file_rounded),
            onPressed: () => _attachFile(repo),
          ),
          FilledButton(
            onPressed: _saving ? null : () => _save(closeAfter: true),
            child: Text(_saving ? '...' : 'Save'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          TextField(
            controller: _titleCtrl,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            decoration: const InputDecoration(
              hintText: 'Entry title...',
              filled: false,
              contentPadding: EdgeInsets.symmetric(vertical: 8),
            ),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _FormatChip(
                    label: 'H2', onTap: () => _insertFormatting('\n## ')),
                _FormatChip(
                    label: 'Bold',
                    onTap: () => _insertFormatting('**', '**')),
                _FormatChip(
                    label: 'Italic',
                    onTap: () => _insertFormatting('*', '*')),
                _FormatChip(
                    label: 'List', onTap: () => _insertFormatting('\n- ')),
                _FormatChip(
                    label: 'Check',
                    onTap: () => _insertFormatting('\n- [ ] ')),
                _FormatChip(
                    label: 'Quote', onTap: () => _insertFormatting('\n> ')),
              ],
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _bodyCtrl,
            minLines: 8,
            maxLines: 18,
            decoration: const InputDecoration(
              hintText: 'Write your thoughts, reflections, and observations...',
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
