import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/providers/module_providers.dart';
import '../../../core/services/timezone_service.dart';

/// Detects the source platform name from a shared or pasted URL.
String detectLearningPlatform(String rawUrl) {
  final trimmed = rawUrl.trim();
  if (trimmed.isEmpty) return '';
  if (trimmed.startsWith('book://')) return 'Book';
  final uri = Uri.tryParse(trimmed);
  final host = (uri?.host ?? '').toLowerCase();
  if (host.isEmpty) return '';
  if (host.contains('youtube.com') || host.contains('youtu.be')) {
    return 'YouTube';
  }
  if (host.contains('spotify.com')) return 'Spotify';
  if (host.contains('github.com')) return 'GitHub';
  if (host.contains('medium.com')) return 'Medium';
  if (host.contains('coursera.org')) return 'Coursera';
  if (host.contains('udemy.com')) return 'Udemy';
  if (host.contains('reddit.com')) return 'Reddit';
  if (host.contains('x.com') || host.contains('twitter.com')) {
    return 'X (Twitter)';
  }
  if (host.contains('instagram.com')) return 'Instagram';
  if (host.contains('facebook.com') || host.contains('fb.watch')) {
    return 'Facebook';
  }
  if (host.contains('linkedin.com')) return 'LinkedIn';
  if (host.contains('geeksforgeeks.org')) return 'GeeksforGeeks';
  if (host.contains('leetcode.com')) return 'LeetCode';
  if (host.contains('stackoverflow.com')) return 'Stack Overflow';
  return 'Web Article';
}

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
  final _bookPagesCtrl = TextEditingController();
  late String _dateKey;
  String? _thumbnailUrl;
  LearningResource? _duplicateMatch;
  bool _fetchingMeta = false;
  bool _saving = false;
  bool _userPickedSource = false;
  String _detectedPlatform = '';
  String? _selectedPersonName;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _urlCtrl = TextEditingController(
      text: (e?.url.startsWith('book://') ?? false)
          ? ''
          : (e?.url ?? widget.initialUrl ?? ''),
    );
    _titleCtrl = TextEditingController(text: e?.title ?? '');
    _notesCtrl = TextEditingController(text: e?.notes ?? '');
    _categoryCtrl = TextEditingController(text: e?.category ?? 'General');
    final initialTags = e != null ? _decodeTags(e.tagsJson) : <String>[];
    final taughtTag =
        initialTags.where((t) => t.startsWith('taughtBy:')).firstOrNull;
    if (taughtTag != null) {
      _selectedPersonName = taughtTag.substring('taughtBy:'.length);
    }
    _tagsCtrl = TextEditingController(
      text: initialTags.where((t) => !t.startsWith('taughtBy:')).join(', '),
    );
    _dateKey =
        e?.dateKey ?? widget.dateKey ?? ref.read(selectedDateKeyProvider);
    _thumbnailUrl = e?.thumbnailUrl;
    _detectedPlatform = detectLearningPlatform(e?.url ?? _urlCtrl.text);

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
    final platform = detectLearningPlatform(url);
    if (mounted) {
      setState(() {
        _detectedPlatform = platform;
        if (!_userPickedSource && platform == 'YouTube') {
          _categoryCtrl.text = 'YouTube';
        }
      });
    }
    if (url.isEmpty || url.startsWith('book://')) return;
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
    _bookPagesCtrl.dispose();
    super.dispose();
  }

  Future<void> _addCustomSourceDialog() async {
    final ctrl = TextEditingController();
    final added = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Learning Source'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Source name',
            hintText: 'e.g. Podcast, Workshop, Docs',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    if (added != null && added.isNotEmpty) {
      await ref.read(preferencesServiceProvider).addLearningSource(added);
      if (mounted) {
        setState(() {
          _userPickedSource = true;
          _categoryCtrl.text = added;
        });
      }
    }
  }

  Future<void> _pickPerson() async {
    final contacts =
        await ref.read(peopleRepositoryProvider).watchContacts().first;
    if (!mounted) return;
    String query = '';
    final picked = await showModalBottomSheet<Contact>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final q = query.trim().toLowerCase();
          final filtered = q.isEmpty
              ? contacts
              : contacts
                  .where((c) => c.fullName.toLowerCase().contains(q))
                  .toList();
          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.6,
            maxChildSize: 0.9,
            builder: (_, scrollCtrl) => Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: TextField(
                    decoration: const InputDecoration(
                      hintText: 'Search contacts...',
                      prefixIcon: Icon(Icons.search_rounded, size: 18),
                      isDense: true,
                    ),
                    onChanged: (v) => setModalState(() => query = v),
                  ),
                ),
                Expanded(
                  child: filtered.isEmpty
                      ? const Center(child: Text('No matching contacts'))
                      : ListView.builder(
                          controller: scrollCtrl,
                          itemCount: filtered.length,
                          itemBuilder: (_, i) {
                            final c = filtered[i];
                            return ListTile(
                              leading: CircleAvatar(
                                child: Text(
                                  c.fullName.isNotEmpty
                                      ? c.fullName[0].toUpperCase()
                                      : '?',
                                ),
                              ),
                              title: Text(c.fullName),
                              subtitle: c.organisation.isNotEmpty
                                  ? Text(c.organisation)
                                  : null,
                              onTap: () => Navigator.pop(ctx, c),
                            );
                          },
                        ),
                ),
              ],
            ),
          );
        },
      ),
    );
    if (picked != null && mounted) {
      setState(() => _selectedPersonName = picked.fullName);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tz = TimezoneService.instance;
    final sources = ref.watch(preferencesServiceProvider).learningSources;
    final currentSource = _categoryCtrl.text.trim();
    final isBook = currentSource.toLowerCase() == 'book';
    final isFromPerson = currentSource.toLowerCase() == 'from person';

    return Scaffold(
      appBar: AppBar(
        title:
            Text(widget.existing == null ? 'Save Learning' : 'Edit Learning'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(
              onPressed: _saving ? null : _save,
              child: const Text('Save'),
            ),
          ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_duplicateMatch != null && widget.existing == null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: cs.secondaryContainer.withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'This link was already saved on ${_duplicateMatch!.dateKey}.',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'You can still save it again for $_dateKey or update the existing record.',
                      style: const TextStyle(fontSize: 12.5),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: () =>
                          _save(updateExistingId: _duplicateMatch!.id),
                      child: const Text('Update Existing Record'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
            Text(
              'Source / Category',
              style: Theme.of(context)
                  .textTheme
                  .labelLarge
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final src in sources)
                  ChoiceChip(
                    label: Text(src),
                    selected:
                        currentSource.toLowerCase() == src.toLowerCase(),
                    onSelected: (_) {
                      setState(() {
                        _userPickedSource = true;
                        _categoryCtrl.text = src;
                      });
                    },
                  ),
                ActionChip(
                  avatar: const Icon(Icons.add_rounded, size: 16),
                  label: const Text('Add Source'),
                  onPressed: _addCustomSourceDialog,
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (isFromPerson || _selectedPersonName != null) ...[
              Card(
                child: ListTile(
                  leading: const Icon(Icons.person_outline_rounded),
                  title: Text(
                    _selectedPersonName != null
                        ? 'Taught by $_selectedPersonName'
                        : 'Select who taught you',
                  ),
                  subtitle: Text(
                    _selectedPersonName != null
                        ? 'Tap to change contact'
                        : 'Pick a person from your MithPoint contacts',
                  ),
                  trailing: _selectedPersonName != null
                      ? IconButton(
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () =>
                              setState(() => _selectedPersonName = null),
                        )
                      : const Icon(Icons.chevron_right_rounded),
                  onTap: _pickPerson,
                ),
              ),
              const SizedBox(height: 12),
            ],
            TextFormField(
              controller: _urlCtrl,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(
                labelText: isBook
                    ? 'Book Link / Reference URL (Optional)'
                    : 'Resource URL',
                hintText: 'https://...',
                prefixIcon: const Icon(Icons.link_rounded),
                suffixIcon: _fetchingMeta
                    ? const Padding(
                        padding: EdgeInsets.all(12),
                        child: SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    : IconButton(
                        tooltip: 'Detect platform & title',
                        icon: const Icon(Icons.refresh_rounded),
                        onPressed: () => _inspectUrl(_urlCtrl.text.trim()),
                      ),
              ),
              onChanged: (v) {
                final platform = detectLearningPlatform(v);
                if (platform != _detectedPlatform) {
                  setState(() {
                    _detectedPlatform = platform;
                    if (!_userPickedSource && platform == 'YouTube') {
                      _categoryCtrl.text = 'YouTube';
                    }
                  });
                }
              },
              validator: (v) {
                final val = (v ?? '').trim();
                if (isBook && val.isEmpty) return null;
                final uri = Uri.tryParse(val);
                if (val.isEmpty || uri == null || !uri.hasScheme) {
                  return 'Enter a valid http/https URL (or switch to Book)';
                }
                return null;
              },
            ),
            if (_detectedPlatform.isNotEmpty) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: Chip(
                  avatar: const Icon(Icons.language_rounded, size: 16),
                  label: Text('Detected Platform: $_detectedPlatform'),
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ],
            const SizedBox(height: 12),
            TextFormField(
              controller: _titleCtrl,
              decoration: InputDecoration(
                labelText: isBook ? 'Book Title' : 'Title',
                hintText: isBook
                    ? 'e.g. Atomic Habits'
                    : 'e.g. Dynamic Programming Lecture',
              ),
              validator: (v) {
                if (isBook && (v ?? '').trim().isEmpty) {
                  return 'Enter the book title';
                }
                return null;
              },
            ),
            if (isBook) ...[
              const SizedBox(height: 12),
              TextFormField(
                controller: _bookPagesCtrl,
                decoration: const InputDecoration(
                  labelText: 'Chapter / Pages Read (Optional)',
                  hintText: 'e.g. Chapter 3, pp. 42–68',
                  prefixIcon: Icon(Icons.menu_book_rounded),
                ),
              ),
            ],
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
              decoration: InputDecoration(
                labelText: isBook
                    ? 'What did you read / learn today? (Optional)'
                    : 'What did you learn? (Optional)',
                hintText: isBook
                    ? 'Key ideas, quotes, or summary from today\'s reading...'
                    : 'Key takeaways or summary from this resource...',
              ),
            ),
            const SizedBox(height: 12),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.calendar_today_rounded),
              title: const Text('Date Saved'),
              subtitle: Text(
                  DateFormat('EEE, d MMM yyyy').format(tz.parseDateKey(_dateKey))),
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
    if (_selectedPersonName != null && _selectedPersonName!.isNotEmpty) {
      tags.add('taughtBy:$_selectedPersonName');
    }
    if (_detectedPlatform.isNotEmpty &&
        _detectedPlatform != 'Web Article' &&
        !tags.any((t) => t.toLowerCase() == _detectedPlatform.toLowerCase())) {
      tags.add(_detectedPlatform);
    }

    var finalUrl = _urlCtrl.text.trim();
    if (finalUrl.isEmpty &&
        _categoryCtrl.text.trim().toLowerCase() == 'book') {
      final slug = _titleCtrl.text
          .trim()
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9]+'), '-');
      finalUrl = 'book://local/$slug-$_dateKey';
    }

    var finalNotes = _notesCtrl.text.trim();
    final pages = _bookPagesCtrl.text.trim();
    if (pages.isNotEmpty) {
      finalNotes = finalNotes.isEmpty
          ? 'Read: $pages'
          : 'Read: $pages\n$finalNotes';
    }

    await ref.read(learningRepositoryProvider).saveResource(
          id: updateExistingId ?? widget.existing?.id,
          url: finalUrl,
          title: _titleCtrl.text.trim(),
          notes: finalNotes,
          category: _categoryCtrl.text.trim().isEmpty
              ? 'General'
              : _categoryCtrl.text.trim(),
          tags: tags,
          thumbnailUrl: _thumbnailUrl,
          dateKey: _dateKey,
        );
    if (mounted) Navigator.of(context).pop(true);
  }
}
