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
                  Row(
                    children: [
                      const Text('Mood (1–10)',
                          style: TextStyle(fontWeight: FontWeight.w600)),
                      const Spacer(),
                      Text(_mood != null ? '$_mood / 10' : 'Not set',
                          style: TextStyle(color: cs.primary)),
                    ],
                  ),
                  Slider(
                    value: (_mood ?? 7).toDouble(),
                    min: 1,
                    max: 10,
                    divisions: 9,
                    label: '${_mood ?? 7}',
                    onChanged: (v) => setState(() => _mood = v.round()),
                  ),
                  Row(
                    children: [
                      const Text('Energy (1–5)',
                          style: TextStyle(fontWeight: FontWeight.w600)),
                      const Spacer(),
                      Text(_energy != null ? '$_energy / 5' : 'Not set',
                          style: TextStyle(color: cs.primary)),
                    ],
                  ),
                  Slider(
                    value: (_energy ?? 3).toDouble(),
                    min: 1,
                    max: 5,
                    divisions: 4,
                    label: '${_energy ?? 3}',
                    onChanged: (v) => setState(() => _energy = v.round()),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Mark as Daily Reflection'),
                    value: _isReflection,
                    onChanged: (v) => setState(() => _isReflection = v),
                  ),
                  TextField(
                    controller: _tagsCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Tags (comma-separated)',
                      hintText: 'e.g. gratitude, work, health',
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_entryId != null) ...[
            const SizedBox(height: 14),
            StreamBuilder<List<JournalAttachment>>(
              stream: repo.watchAttachments(_entryId!),
              builder: (context, snap) {
                final atts = snap.data ?? const [];
                if (atts.isEmpty) return const SizedBox.shrink();
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Attachments',
                        style: Theme.of(context)
                            .textTheme
                            .titleSmall
                            ?.copyWith(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: atts.map((a) {
                        final isImage = a.mimeType.startsWith('image/');
                        return Stack(
                          children: [
                            Container(
                              width: 110,
                              height: 110,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(14),
                                color: cs.surfaceContainerHighest,
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: isImage && File(a.filePath).existsSync()
                                  ? Image.file(File(a.filePath),
                                      fit: BoxFit.cover)
                                  : Center(
                                      child: Padding(
                                        padding: const EdgeInsets.all(8),
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Icon(Icons
                                                .insert_drive_file_rounded),
                                            const SizedBox(height: 4),
                                            Text(
                                              a.fileName,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              textAlign: TextAlign.center,
                                              style:
                                                  const TextStyle(fontSize: 11),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                            ),
                            Positioned(
                              top: 4,
                              right: 4,
                              child: CircleAvatar(
                                radius: 12,
                                backgroundColor: Colors.black54,
                                child: IconButton(
                                  padding: EdgeInsets.zero,
                                  icon: const Icon(Icons.close,
                                      size: 14, color: Colors.white),
                                  onPressed: () => repo.deleteAttachment(a),
                                ),
                              ),
                            ),
                          ],
                        );
                      }).toList(),
                    ),
                  ],
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  Future<String> _save({required bool closeAfter}) async {
    setState(() => _saving = true);
    final tags = _tagsCtrl.text
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();

    final savedId = await ref.read(journalRepositoryProvider).saveEntry(
          id: _entryId,
          dateKey: widget.dateKey,
          title: _titleCtrl.text,
          contentMarkdown: _bodyCtrl.text,
          mood: _mood,
          energy: _energy,
          tags: tags,
          isDailyReflection: _isReflection,
        );
    _entryId = savedId;
    if (mounted) {
      setState(() => _saving = false);
      if (closeAfter) Navigator.of(context).pop();
    }
    return savedId;
  }

  Future<void> _attachImage(JournalRepository repo) async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (picked == null) return;
    final id = _entryId ?? await _save(closeAfter: false);
    await repo.addAttachment(
      entryId: id,
      sourceFile: File(picked.path),
      mimeType: 'image/jpeg',
    );
  }

  Future<void> _attachFile(JournalRepository repo) async {
    final picked = await FilePicker.platform.pickFiles();
    if (picked == null || picked.files.single.path == null) return;
    final id = _entryId ?? await _save(closeAfter: false);
    await repo.addAttachment(
      entryId: id,
      sourceFile: File(picked.files.single.path!),
      mimeType: 'application/octet-stream',
    );
  }

  Future<void> _pickTemplate(
      BuildContext context, JournalRepository repo) async {
    final templates = await repo.watchTemplates().first;
    if (!context.mounted) return;
    await showModalBottomSheet(
      context: context,
      builder: (ctx) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.all(16),
        children: [
          Text('Choose Template',
              style: Theme.of(ctx)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          for (final t in templates)
            ListTile(
              leading: const Icon(Icons.description_outlined),
              title: Text(t.name),
              subtitle: Text(t.description),
              onTap: () {
                setState(() {
                  _titleCtrl.text =
                      repo.applyTemplateVariables(t.titleTemplate, widget.dateKey);
                  _bodyCtrl.text =
                      repo.applyTemplateVariables(t.bodyTemplate, widget.dateKey);
                  if (t.defaultMood != null) _mood = t.defaultMood;
                  final tags = JournalRepository.decodeTags(t.defaultTagsJson);
                  if (tags.isNotEmpty) _tagsCtrl.text = tags.join(', ');
                });
                Navigator.pop(ctx);
              },
            ),
        ],
      ),
    );
  }
}

class _FormatChip extends StatelessWidget {
  const _FormatChip({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: ActionChip(label: Text(label), onPressed: onTap),
    );
  }
}
