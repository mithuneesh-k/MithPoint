import 'dart:convert';

import 'package:drift/drift.dart' show InsertMode, Value;
import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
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
  if (trimmed.startsWith('college://')) return 'College';
  if (trimmed.startsWith('person://')) return 'From Person';
  if (trimmed.startsWith('learning://')) return 'Note';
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
  final _fromPageCtrl = TextEditingController();
  final _toPageCtrl = TextEditingController();
  late String _dateKey;
  String? _thumbnailUrl;
  LearningResource? _duplicateMatch;
  bool _fetchingMeta = false;
  bool _saving = false;
  bool _userPickedSource = false;
  String _detectedPlatform = '';
  String? _selectedPersonName;
  String? _selectedSubject;

  bool _isInternalUri(String? url) {
    if (url == null) return false;
    return url.startsWith('book://') ||
        url.startsWith('college://') ||
        url.startsWith('person://') ||
        url.startsWith('learning://');
  }

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    final initialUrl = _isInternalUri(e?.url)
        ? ''
        : (e?.url ?? widget.initialUrl ?? '');
    _urlCtrl = TextEditingController(text: initialUrl);
    _titleCtrl = TextEditingController(text: e?.title ?? '');
    _notesCtrl = TextEditingController(text: e?.notes ?? '');
    _categoryCtrl = TextEditingController(
      text: e?.category ?? (initialUrl.isNotEmpty ? 'YouTube' : 'General'),
    );
    final initialTags = e != null ? _decodeTags(e.tagsJson) : <String>[];
    final taughtTag =
        initialTags.where((t) => t.startsWith('taughtBy:')).firstOrNull;
    if (taughtTag != null) {
      _selectedPersonName = taughtTag.substring('taughtBy:'.length);
    }
    final subjTag =
        initialTags.where((t) => t.startsWith('subject:')).firstOrNull;
    if (subjTag != null) {
      _selectedSubject = subjTag.substring('subject:'.length);
    }
    _tagsCtrl = TextEditingController(
      text: initialTags
          .where((t) => !t.startsWith('taughtBy:') && !t.startsWith('subject:'))
          .join(', '),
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
    if (url.isEmpty || _isInternalUri(url)) return;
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
    _fromPageCtrl.dispose();
    _toPageCtrl.dispose();
    super.dispose();
  }

  Future<void> _addCustomDialog({
    required String title,
    required String label,
    required String hint,
    required Future<void> Function(String value) onAdded,
  }) async {
    final ctrl = TextEditingController();
    final added = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: InputDecoration(labelText: label, hintText: hint),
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
      await onAdded(added);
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
                      prefixIcon: Icon(LucideIcons.search, size: 18),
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
    final prefs = ref.watch(preferencesServiceProvider);
    final sources = prefs.learningSources;
    final subjects = prefs.learningSubjects;
    final savedBooks = prefs.learningBooks;

    final currentSource = _categoryCtrl.text.trim();
    final lowerSrc = currentSource.toLowerCase();
    final isBook = lowerSrc == 'book';
    final isCollege = lowerSrc == 'college';
    final isYouTube = lowerSrc == 'youtube';
    final isFromPerson = lowerSrc == 'from person';

    return Scaffold(
      appBar: AppBar(
        title:
            Text(widget.existing == null ? 'Add Learning' : 'Edit Learning'),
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
              'Learning Source',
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
                    selected: lowerSrc == src.toLowerCase(),
                    onSelected: (_) {
                      setState(() {
                        _userPickedSource = true;
                        _categoryCtrl.text = src;
                      });
                    },
                  ),
                ActionChip(
                  avatar: const Icon(LucideIcons.plus, size: 16),
                  label: const Text('Add Source'),
                  onPressed: () => _addCustomDialog(
                    title: 'Add Learning Source',
                    label: 'Source name',
                    hint: 'e.g. Podcast, Workshop, Docs',
                    onAdded: (val) async {
                      await prefs.addLearningSource(val);
                      if (mounted) {
                        setState(() {
                          _userPickedSource = true;
                          _categoryCtrl.text = val;
                        });
                      }
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // COLLEGE MODE: Preset Subjects
            if (isCollege) ...[
              Text(
                'Subject',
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
                  for (final subj in subjects)
                    ChoiceChip(
                      label: Text(subj),
                      selected: (_selectedSubject ?? '').toLowerCase() ==
                          subj.toLowerCase(),
                      onSelected: (_) => setState(() => _selectedSubject = subj),
                    ),
                  ActionChip(
                    avatar: const Icon(LucideIcons.plus, size: 16),
                    label: const Text('Add Subject'),
                    onPressed: () => _addCustomDialog(
                      title: 'Add Preset Subject',
                      label: 'Subject name',
                      hint: 'e.g. Compiler Design, AI/ML',
                      onAdded: (val) async {
                        await prefs.addLearningSubject(val);
                        if (mounted) setState(() => _selectedSubject = val);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
            ],

            // BOOK MODE: Dynamic Book Chips + Page Numbers
            if (isBook) ...[
              if (savedBooks.isNotEmpty) ...[
                Text(
                  'Your Books',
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
                    for (final b in savedBooks)
                      ChoiceChip(
                        label: Text(b),
                        selected: _titleCtrl.text.trim().toLowerCase() ==
                            b.toLowerCase(),
                        onSelected: (_) =>
                            setState(() => _titleCtrl.text = b),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
              ],
            ],

            // FROM PERSON MODE: Contact Picker
            if (isFromPerson || _selectedPersonName != null) ...[
              Card(
                child: ListTile(
                  leading: const Icon(LucideIcons.user),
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
                          icon: const Icon(LucideIcons.x, size: 18),
                          onPressed: () =>
                              setState(() => _selectedPersonName = null),
                        )
                      : const Icon(LucideIcons.chevron_right),
                  onTap: _pickPerson,
                ),
              ),
              const SizedBox(height: 12),
            ],

            // TITLE / TOPIC / BOOK NAME
            TextFormField(
              controller: _titleCtrl,
              decoration: InputDecoration(
                labelText: isBook
                    ? 'Book Title'
                    : isCollege
                        ? 'Topic / Lecture Title'
                        : 'Title / What did you learn?',
                hintText: isBook
                    ? 'e.g. Atomic Habits'
                    : isCollege
                        ? 'e.g. Dijkstra Shortest Path'
                        : 'e.g. Dynamic Programming Lecture',
                prefixIcon: Icon(
                  isBook
                      ? LucideIcons.book_open
                      : isCollege
                          ? LucideIcons.graduation_cap
                          : LucideIcons.lightbulb,
                ),
              ),
              validator: (v) {
                if (!isYouTube && (v ?? '').trim().isEmpty) {
                  return isBook
                      ? 'Enter the book title'
                      : 'Enter a title or topic';
                }
                return null;
              },
            ),

            // BOOK MODE: Page numbers read
            if (isBook) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _fromPageCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'From Page (Optional)',
                        hintText: 'e.g. 42',
                        prefixIcon: Icon(LucideIcons.book_open_text),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _toPageCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'To Page (Optional)',
                        hintText: 'e.g. 68',
                      ),
                    ),
                  ),
                ],
              ),
            ],

            const SizedBox(height: 12),

            // URL FIELD (Required only for YouTube; optional everywhere else)
            TextFormField(
              controller: _urlCtrl,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(
                labelText: isYouTube
                    ? 'YouTube / Video Link'
                    : 'Reference Link (Optional)',
                hintText: 'https://...',
                prefixIcon: const Icon(LucideIcons.link),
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
                        icon: const Icon(LucideIcons.refresh_cw),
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
                if (val.isEmpty) {
                  return isYouTube ? 'Paste a YouTube / video URL' : null;
                }
                final uri = Uri.tryParse(val);
                if (uri == null || !uri.hasScheme) {
                  return 'Enter a valid http/https URL';
                }
                return null;
              },
            ),
            if (_detectedPlatform.isNotEmpty) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: Chip(
                  avatar: const Icon(LucideIcons.languages, size: 16),
                  label: Text('Detected Platform: $_detectedPlatform'),
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ],

            const SizedBox(height: 12),
            TextFormField(
              controller: _notesCtrl,
              minLines: 3,
              maxLines: 6,
              decoration: InputDecoration(
                labelText: isBook
                    ? 'Notes / Key takeaways from reading (Optional)'
                    : 'Notes / What did you learn? (Optional)',
                hintText: isBook
                    ? 'Key ideas, quotes, or summary from today\'s pages...'
                    : 'Write your notes, key formulas, or summary...',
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
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(LucideIcons.calendar_1),
              title: const Text('Date Saved'),
              subtitle: Text(
                  DateFormat('EEE, dd-MM-yyyy').format(tz.parseDateKey(_dateKey))),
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

    final prefs = ref.read(preferencesServiceProvider);
    final category = _categoryCtrl.text.trim().isEmpty
        ? 'General'
        : _categoryCtrl.text.trim();
    final lowerCat = category.toLowerCase();

    final tags = _tagsCtrl.text
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    if (_selectedPersonName != null && _selectedPersonName!.isNotEmpty) {
      tags.add('taughtBy:$_selectedPersonName');
    }
    if (_selectedSubject != null && _selectedSubject!.isNotEmpty) {
      tags.add('subject:$_selectedSubject');
    }
    if (_detectedPlatform.isNotEmpty &&
        _detectedPlatform != 'Web Article' &&
        !tags.any((t) => t.toLowerCase() == _detectedPlatform.toLowerCase())) {
      tags.add(_detectedPlatform);
    }

    var finalTitle = _titleCtrl.text.trim();
    if (lowerCat == 'book' && finalTitle.isNotEmpty) {
      await prefs.addLearningBook(finalTitle);
    }
    if (lowerCat == 'college' &&
        _selectedSubject != null &&
        _selectedSubject!.isNotEmpty &&
        !finalTitle.toLowerCase().contains(_selectedSubject!.toLowerCase())) {
      finalTitle = '[${_selectedSubject!}] $finalTitle';
    }

    var finalUrl = _urlCtrl.text.trim();
    if (finalUrl.isEmpty) {
      final slug = (finalTitle.isEmpty ? category : finalTitle)
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9]+'), '-');
      final scheme = switch (lowerCat) {
        'book' => 'book',
        'college' => 'college',
        'from person' => 'person',
        _ => 'learning',
      };
      finalUrl =
          '$scheme://local/$slug-$_dateKey-${DateTime.now().millisecondsSinceEpoch}';
    }

    var finalNotes = _notesCtrl.text.trim();
    final fromP = _fromPageCtrl.text.trim();
    final toP = _toPageCtrl.text.trim();
    if (fromP.isNotEmpty || toP.isNotEmpty) {
      final pageStr = (fromP.isNotEmpty && toP.isNotEmpty)
          ? 'Pages $fromP–$toP'
          : 'Page ${fromP.isNotEmpty ? fromP : toP}';
      finalNotes =
          finalNotes.isEmpty ? pageStr : '$pageStr\n$finalNotes';
    }

    final resId = await ref.read(learningRepositoryProvider).saveResource(
          id: updateExistingId ?? widget.existing?.id,
          url: finalUrl,
          title: finalTitle.isEmpty ? category : finalTitle,
          notes: finalNotes,
          category: category,
          tags: tags,
          thumbnailUrl: _thumbnailUrl,
          dateKey: _dateKey,
        );

    // Mirror shared video URLs (YouTube, Instagram, Facebook) directly into MithDB Library Videos
    if (finalUrl.trim().isNotEmpty &&
        (_detectedPlatform == 'YouTube' ||
            _detectedPlatform == 'Instagram' ||
            _detectedPlatform == 'Facebook' ||
            lowerCat == 'youtube')) {
      final db = ref.read(appDatabaseProvider);
      final existingVid = await (db.select(db.libraryItems)
            ..where((l) => l.url.equals(finalUrl))
            ..limit(1))
          .getSingleOrNull();
      final cleanId = resId.replaceAll('-', '');
      final shortId = cleanId.length >= 12 ? cleanId.substring(0, 12) : cleanId;
      final vidId = existingVid?.id ?? 'lib_vid_$shortId';
      if (existingVid == null) {
        final now = DateTime.now().toUtc();
        await db.into(db.libraryItems).insert(
              LibraryItemsCompanion.insert(
                id: vidId,
                mediaType: 'video',
                title: finalTitle.isEmpty ? _detectedPlatform : finalTitle,
                creator: Value(_detectedPlatform.isEmpty ? 'Video' : _detectedPlatform),
                status: const Value('completed'),
                url: Value(finalUrl),
                notes: Value(finalNotes),
                consumedDateKey: Value(_dateKey),
                createdAt: now,
                updatedAt: Value(now),
              ),
              mode: InsertMode.insertOrIgnore,
            );
      }
      ref.read(mithDbSyncServiceProvider).triggerImmediateSync();
    }
    if (mounted) Navigator.of(context).pop(true);
  }
}
