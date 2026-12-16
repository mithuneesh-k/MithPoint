import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/providers/module_providers.dart';
import '../../../core/services/timezone_service.dart';

class SaveLearningScreen extends ConsumerStatefulWidget {
  const SaveLearningScreen({
    super.key,
    this.initialUrl,
    this.existing,
    this.dateKey,
  });

  final String? initialUrl;
  final LearningResource? existing;
  final String? dateKey;

  @override
  ConsumerState<SaveLearningScreen> createState() => _SaveLearningScreenState();
}

class _SaveLearningScreenState extends ConsumerState<SaveLearningScreen> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _urlCtrl;
  late TextEditingController _titleCtrl;
  late TextEditingController _notesCtrl;
  late TextEditingController _categoryCtrl;
  late TextEditingController _tagsCtrl;
  late String _dateKey;
  String? _thumbnailUrl;
  LearningResource? _duplicateMatch;
  bool _fetchingMeta = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _urlCtrl = TextEditingController(text: e?.url ?? widget.initialUrl ?? '');
    _titleCtrl = TextEditingController(text: e?.title ?? '');
    _notesCtrl = TextEditingController(text: e?.notes ?? '');
    _categoryCtrl = TextEditingController(text: e?.category ?? 'General');
    _tagsCtrl = TextEditingController(
      text: e != null ? _decodeTags(e.tagsJson).join(', ') : '',
    );
    _dateKey = e?.dateKey ??
        widget.dateKey ??
        ref.read(selectedDateKeyProvider);
    _thumbnailUrl = e?.thumbnailUrl;

    if (e == null && _urlCtrl.text.trim().isNotEmpty) {
      Future.microtask(() => _inspectUrl(_urlCtrl.text.trim()));
    }
  }

  List<String> _decodeTags(String raw) {
    try {
      final list = jsonDecode(raw);
      if (list is List) return list.map((e) => e.toString()).toList();
    } catch (_) {}
    return const [];
  }

  Future<void> _inspectUrl(String url) async {
    if (url.isEmpty) return;
    final repo = ref.read(learningRepositoryProvider);
    final dup = await repo.findByUrl(url);
    if (mounted) setState(() => _duplicateMatch = dup);

    if (_titleCtrl.text.trim().isEmpty) {
      setState(() => _fetchingMeta = true);
      final meta = await repo.fetchMetadata(url);
      if (mounted) {
        setState(() {
          _fetchingMeta = false;
          if (_titleCtrl.text.trim().isEmpty && meta.title != null) {
            _titleCtrl.text = meta.title!;
          }
          _thumbnailUrl ??= meta.thumbnailUrl;
        });
      }
    }
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    _titleCtrl.dispose();
    _notesCtrl.dispose();
    _categoryCtrl.dispose();
    _tagsCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tz = TimezoneService.instance;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.existing == null ? 'Save Learning' : 'Edit Learning'),
        actions: [
          FilledButton(
            onPressed: _saving ? null : () => _save(),
            child: Text(_saving ? '...' : 'Save'),
          ),
          const SizedBox(width: 10),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_duplicateMatch != null && widget.existing == null)
              Card(
                color: cs.secondaryContainer,
                margin: const EdgeInsets.only(bottom: 12),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'This URL was already saved on ${_duplicateMatch!.dateKey} (${_duplicateMatch!.title}).',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: cs.onSecondaryContainer,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: [
                          FilledButton.tonal(
                            onPressed: () =>
                                _save(updateExistingId: _duplicateMatch!.id),
                            child: const Text('Update Existing'),
                          ),
                          OutlinedButton(
                            onPressed: () =>
                                setState(() => _duplicateMatch = null),
                            child: const Text('Save Again Today'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            TextFormField(
              controller: _urlCtrl,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(
                labelText: 'URL',
                hintText: 'https://...',
                suffixIcon: _fetchingMeta
                    ? const Padding(
                        padding: EdgeInsets.all(12),
                        child: SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    : IconButton(
                        tooltip: 'Fetch Title',
                        icon: const Icon(Icons.auto_fix_high_rounded),
                        onPressed: () => _inspectUrl(_urlCtrl.text.trim()),
                      ),
              ),
              validator: (v) {
                final val = (v ?? '').trim();
                final uri = Uri.tryParse(val);
                if (val.isEmpty || uri == null || !uri.hasScheme) {
                  return 'Enter a valid http/https URL';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _titleCtrl,
              decoration: const InputDecoration(
                labelText: 'Title',
                hintText: 'e.g. Dynamic Programming Lecture',
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _categoryCtrl,
              decoration: const InputDecoration(
                labelText: 'Category',
                hintText: 'e.g. DSA, Flutter, Design',
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _tagsCtrl,
              decoration: const InputDecoration(
                labelText: 'Tags (comma-separated, optional)',
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _notesCtrl,
              minLines: 3,
              maxLines: 6,
              decoration: const InputDecoration(
                labelText: 'What did you learn? (Optional)',
                hintText: 'Key takeaways or summary from this resource...',
              ),
            ),
            const SizedBox(height: 12),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.calendar_today_rounded),
              title: const Text('Date Saved'),
              subtitle: Text(DateFormat('EEE, d MMM yyyy')
                  .format(tz.parseDateKey(_dateKey))),
              onTap: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: tz.parseDateKey(_dateKey),
                  firstDate: DateTime(2015),
                  lastDate: DateTime(2035),
                );
                if (picked != null) {
                  setState(() => _dateKey = tz.dateKeyFor(picked));
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _save({String? updateExistingId}) async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final tags = _tagsCtrl.text
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();

    await ref.read(learningRepositoryProvider).saveResource(
          id: updateExistingId ?? widget.existing?.id,
          url: _urlCtrl.text,
          title: _titleCtrl.text,
          notes: _notesCtrl.text,
          category: _categoryCtrl.text,
          tags: tags,
          thumbnailUrl: _thumbnailUrl,
          dateKey: _dateKey,
        );
    if (mounted) Navigator.of(context).pop(true);
  }
}
