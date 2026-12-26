import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/module_providers.dart';
import '../data/library_repository.dart';

class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key});

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> {
  String _mediaType = 'all';
  String _search = '';

  static const _types = <(String key, String label, IconData icon)>[
    ('all', 'All', LucideIcons.library),
    ('book', 'Books', LucideIcons.book_open),
    ('youtube', 'YouTube', LucideIcons.circle_play),
    ('website', 'Websites', LucideIcons.globe),
    ('course', 'Courses', LucideIcons.graduation_cap),
    ('document', 'Docs', LucideIcons.file_text),
    ('movie', 'Movies', LucideIcons.clapperboard),
  ];

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(libraryRepositoryProvider);
    final kRepo = ref.watch(knowledgeRepositoryProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Library'),
        actions: [
          IconButton(
            tooltip: 'New Collection',
            icon: const Icon(LucideIcons.folder_plus),
            onPressed: () => _createCollectionDialog(context, repo),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
            child: TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(LucideIcons.search),
                hintText: 'Search books, videos, courses, docs...',
              ),
              onChanged: (v) => setState(() => _search = v),
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: _types
                  .map((t) => Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: FilterChip(
                          avatar: Icon(t.$3, size: 16),
                          label: Text(t.$2),
                          selected: _mediaType == t.$1,
                          onSelected: (_) =>
                              setState(() => _mediaType = t.$1),
                        ),
                      ))
                  .toList(),
            ),
          ),
          Expanded(
            child: StreamBuilder<List<LibraryItem>>(
              stream: repo.watchItems(mediaType: _mediaType, search: _search),
              builder: (context, snap) {
                final items = snap.data ?? const [];
                if (items.isEmpty) {
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'Your Library is empty.\nAdd books, YouTube videos, courses, websites, or documents.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  );
                }
                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, i) {
                    final item = items[i];
                    return Card(
                      child: ListTile(
                        leading: Icon(_iconForType(item.mediaType)),
                        title: Text(
                          item.title,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          '${item.mediaType.toUpperCase()} • ${item.status}'
                          '${item.creator.isNotEmpty ? ' • ${item.creator}' : ''}'
                          '${item.rating != null ? ' • ${item.rating}/10' : ''}',
                        ),
                        trailing: PopupMenuButton<String>(
                          onSelected: (v) async {
                            if (v == 'note') {
                              final noteId = await kRepo.saveNote(
                                title: 'Notes: ${item.title}',
                                contentMarkdown: item.notes.isNotEmpty
                                    ? item.notes
                                    : 'Source: ${item.title} (${item.creator})',
                                externalUrl: item.url,
                              );
                              await kRepo.addSourceLink(
                                knowledgeNoteId: noteId,
                                libraryItemId: item.id,
                                sourceType: item.mediaType,
                              );
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                      content: Text(
                                          'Created linked Knowledge Note!')),
                                );
                              }
                            } else if (v == 'delete') {
                              await repo.deleteItem(item.id);
                            }
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                                value: 'note',
                                child: Text('Create Knowledge Note')),
                            PopupMenuItem(
                                value: 'delete', child: Text('Delete Resource')),
                          ],
                        ),
                        onTap: () => _openItemForm(context, repo, existing: item),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openItemForm(context, repo),
        icon: const Icon(LucideIcons.plus),
        label: const Text('Add Resource'),
      ),
    );
  }

  IconData _iconForType(String t) => switch (t) {
        'book' => LucideIcons.book_open,
        'youtube' => LucideIcons.circle_play,
        'website' => LucideIcons.globe,
        'course' => LucideIcons.graduation_cap,
        'document' => LucideIcons.file_text,
        'movie' => LucideIcons.clapperboard,
        _ => LucideIcons.bookmark,
      };

  Future<void> _openItemForm(
    BuildContext context,
    LibraryRepository repo, {
    LibraryItem? existing,
  }) async {
    var mediaType = existing?.mediaType ?? 'book';
    var status = existing?.status ?? 'planned';
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final creatorCtrl = TextEditingController(text: existing?.creator ?? '');
    final urlCtrl = TextEditingController(text: existing?.url ?? '');
    final notesCtrl = TextEditingController(text: existing?.notes ?? '');

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 16,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  existing == null ? 'Add Library Resource' : 'Edit Resource',
                  style: Theme.of(ctx)
                      .textTheme
                      .titleLarge
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: mediaType,
                  decoration: const InputDecoration(labelText: 'Resource Type'),
                  items: const [
                    DropdownMenuItem(value: 'book', child: Text('Book')),
                    DropdownMenuItem(value: 'youtube', child: Text('YouTube')),
                    DropdownMenuItem(value: 'website', child: Text('Website / Article')),
                    DropdownMenuItem(value: 'course', child: Text('Course')),
                    DropdownMenuItem(value: 'document', child: Text('Document / PDF')),
                    DropdownMenuItem(value: 'movie', child: Text('Movie / Video')),
                  ],
                  onChanged: (v) => setSheet(() => mediaType = v ?? 'book'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(labelText: 'Title'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: creatorCtrl,
                  decoration: const InputDecoration(
                      labelText: 'Author / Channel / Provider'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: urlCtrl,
                  decoration: const InputDecoration(labelText: 'URL (optional)'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: status,
                  decoration: const InputDecoration(labelText: 'Status'),
                  items: const [
                    DropdownMenuItem(value: 'planned', child: Text('Planned')),
                    DropdownMenuItem(value: 'consuming', child: Text('In Progress')),
                    DropdownMenuItem(value: 'completed', child: Text('Completed')),
                    DropdownMenuItem(value: 'dropped', child: Text('Dropped')),
                  ],
                  onChanged: (v) => setSheet(() => status = v ?? 'planned'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: notesCtrl,
                  minLines: 2,
                  maxLines: 4,
                  decoration: const InputDecoration(labelText: 'Notes'),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () async {
                    if (titleCtrl.text.trim().isEmpty) return;
                    await repo.saveItem(
                      id: existing?.id,
                      mediaType: mediaType,
                      title: titleCtrl.text,
                      creator: creatorCtrl.text,
                      status: status,
                      url: urlCtrl.text,
                      notes: notesCtrl.text,
                    );
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                  child: const Text('Save Resource'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    titleCtrl.dispose();
    creatorCtrl.dispose();
    urlCtrl.dispose();
    notesCtrl.dispose();
  }

  Future<void> _createCollectionDialog(
    BuildContext context,
    LibraryRepository repo,
  ) async {
    final ctrl = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New Library Collection'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Collection Name'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              if (ctrl.text.trim().isEmpty) return;
              await repo.createCollection(name: ctrl.text);
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Create'),
          ),
        ],
      ),
    );
    ctrl.dispose();
  }
}
