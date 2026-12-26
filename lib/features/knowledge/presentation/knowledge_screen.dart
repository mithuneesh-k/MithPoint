import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/module_providers.dart';
import '../../learnings/presentation/learning_library_screen.dart';
import '../../learnings/presentation/save_learning_screen.dart';
import '../data/knowledge_repository.dart';

class KnowledgeScreen extends ConsumerStatefulWidget {
  const KnowledgeScreen({super.key});

  @override
  ConsumerState<KnowledgeScreen> createState() => _KnowledgeScreenState();
}

class _KnowledgeScreenState extends ConsumerState<KnowledgeScreen> {
  String _selectedTopic = '';
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(knowledgeRepositoryProvider);
    final learningRepo = ref.watch(learningRepositoryProvider);

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Knowledge'),
          actions: [
            IconButton(
              tooltip: 'New Chapter / Subdivision',
              icon: const Icon(LucideIcons.folder_plus),
              onPressed: () => _openCreateChapterDialog(context, repo),
            ),
            IconButton(
              tooltip: 'Import Markdown Note',
              icon: const Icon(LucideIcons.upload),
              onPressed: () => _importMarkdownDialog(context, repo),
            ),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Books & Pages'),
              Tab(text: 'Daily Learnings'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _buildNotesTab(repo),
            _buildDailyLearningsTab(repo, learningRepo),
          ],
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => _openNoteEditor(context, repo),
          icon: const Icon(LucideIcons.file_plus),
          label: const Text('Write Page'),
        ),
      ),
    );
  }

  List<(KnowledgeCategory cat, int depth, String pathLabel)> _flattenTree(
      List<KnowledgeCategory> cats) {
    final idSet = {for (final c in cats) c.id};
    final nameLowerSet = {for (final c in cats) c.name.trim().toLowerCase()};
    final roots = cats.where((c) {
      final p = c.parentName.trim();
      if (p.isEmpty) return true;
      return !idSet.contains(p) && !nameLowerSet.contains(p.toLowerCase());
    }).toList();

    final result = <(KnowledgeCategory, int, String)>[];
    final visited = <String>{};

    void walk(KnowledgeCategory node, int depth, String prefix) {
      if (!visited.add(node.id)) return;
      final label = prefix.isEmpty ? node.name : '$prefix › ${node.name}';
      result.add((node, depth, label));
      for (final ch in cats) {
        final p = ch.parentName.trim().toLowerCase();
        if (p == node.id.toLowerCase() || p == node.name.trim().toLowerCase()) {
          walk(ch, depth + 1, label);
        }
      }
    }

    for (final r in roots) {
      walk(r, 0, '');
    }
    return result;
  }

  Widget _buildNotesTab(KnowledgeRepository repo) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
          child: TextField(
            decoration: const InputDecoration(
              prefixIcon: Icon(LucideIcons.search),
              hintText: 'Search knowledge notes...',
            ),
            onChanged: (v) => setState(() => _search = v),
          ),
        ),
        StreamBuilder<List<KnowledgeCategory>>(
          stream: repo.watchCategories(),
          builder: (context, snap) {
            final cats = snap.data ?? const [];
            if (cats.isEmpty) return const SizedBox.shrink();
            final flat = _flattenTree(cats);
            return SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: FilterChip(
                      label: const Text('All Books'),
                      selected: _selectedTopic.isEmpty,
                      onSelected: (_) => setState(() => _selectedTopic = ''),
                    ),
                  ),
                  for (final entry in flat)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: FilterChip(
                        label: Text(entry.$2 == 0
                            ? entry.$1.name
                            : entry.$3),
                        selected: _selectedTopic == entry.$1.name ||
                            _selectedTopic == entry.$1.id,
                        onSelected: (_) => setState(() =>
                            _selectedTopic =
                                _selectedTopic == entry.$1.name
                                    ? ''
                                    : entry.$1.name),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
        Expanded(
          child: StreamBuilder<List<KnowledgeNote>>(
            stream: repo.watchNotes(topic: _selectedTopic, search: _search),
            builder: (context, snap) {
              final notes = snap.data ?? const [];
              if (notes.isEmpty) {
                return const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'No permanent knowledge notes yet.\nCreate one or promote a Daily Learning!',
                      textAlign: TextAlign.center,
                    ),
                  ),
                );
              }
              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                itemCount: notes.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (context, i) {
                  final n = notes[i];
                  return Card(
                    child: ListTile(
                      title: Text(
                        n.title,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        '${n.topicName} • Rev ${n.revision}\n${n.contentMarkdown}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      isThreeLine: true,
                      trailing: PopupMenuButton<String>(
                        onSelected: (v) async {
                          if (v == 'export') {
                            final md = repo.exportNoteToMarkdown(n);
                            await Clipboard.setData(ClipboardData(text: md));
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                    content: Text('Markdown copied to clipboard.')),
                              );
                            }
                          } else if (v == 'delete') {
                            await repo.deleteNote(n.id);
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                              value: 'export', child: Text('Copy Markdown')),
                          PopupMenuItem(
                              value: 'delete', child: Text('Delete Note')),
                        ],
                      ),
                      onTap: () => _openNoteEditor(context, repo, existing: n),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildDailyLearningsTab(
    KnowledgeRepository kRepo,
    dynamic learningRepo,
  ) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
          child: Row(
            children: [
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                        builder: (_) => const SaveLearningScreen()),
                  ),
                  icon: const Icon(LucideIcons.plus),
                  label: const Text('Capture Today\'s Learning'),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(
                      builder: (_) => const LearningLibraryScreen()),
                ),
                child: const Text('Full List'),
              ),
            ],
          ),
        ),
        Expanded(
          child: StreamBuilder<List<LearningResource>>(
            stream: learningRepo.watchAll(),
            builder: (context, snap) {
              final items = snap.data ?? const [];
              if (items.isEmpty) {
                return const Center(
                  child: Text('No daily learning entries recorded yet.'),
                );
              }
              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                itemCount: items.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (context, i) {
                  final l = items[i];
                  return Card(
                    child: ListTile(
                      title: Text(
                        l.title.isNotEmpty ? l.title : l.dateKey,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        '${l.dateKey} • ${l.category}\n${l.notes.isNotEmpty ? l.notes : l.rawCaptureText}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      isThreeLine: true,
                      trailing: TextButton(
                        onPressed: () async {
                          await kRepo.promoteLearningToNote(l);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text('Promoted to Knowledge Note!')),
                            );
                          }
                        },
                        child: const Text('Promote'),
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Future<void> _openCreateChapterDialog(
    BuildContext context,
    KnowledgeRepository repo, {
    String? initialParent,
  }) async {
    final nameCtrl = TextEditingController();
    final cats = await repo.watchCategories().first;
    final flat = _flattenTree(cats);
    var selectedParent = initialParent ??
        (flat.isNotEmpty ? flat.first.$1.id : '');

    if (!context.mounted) return;
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('New Chapter / Subdivision'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                value: flat.any((f) => f.$1.id == selectedParent)
                    ? selectedParent
                    : '',
                isExpanded: true,
                decoration: const InputDecoration(
                    labelText: 'Inside Book or Chapter'),
                items: [
                  const DropdownMenuItem(
                      value: '', child: Text('Top-Level Knowledge Book')),
                  for (final f in flat)
                    DropdownMenuItem(
                      value: f.$1.id,
                      child: Text(f.$3, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) => setDlg(() => selectedParent = v ?? ''),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: nameCtrl,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Chapter / Subdivision Name',
                  hintText: 'e.g. DBMS, Investments, Tamil...',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                final n = nameCtrl.text.trim();
                if (n.isEmpty) return;
                await repo.saveCategory(
                  name: n,
                  parentName: selectedParent,
                );
                if (mounted) setState(() => _selectedTopic = n);
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Create'),
            ),
          ],
        ),
      ),
    );
    nameCtrl.dispose();
  }

  Future<void> _openNoteEditor(
    BuildContext context,
    KnowledgeRepository repo, {
    KnowledgeNote? existing,
  }) async {
    final cats = await repo.watchCategories().first;
    final flat = _flattenTree(cats);
    final initialTopic = existing?.topicName ??
        (_selectedTopic.isNotEmpty
            ? _selectedTopic
            : (flat.isNotEmpty ? flat.first.$1.name : 'Technology'));

    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    var selectedTopic = initialTopic;
    final bodyCtrl =
        TextEditingController(text: existing?.contentMarkdown ?? '');
    final urlCtrl = TextEditingController(text: existing?.externalUrl ?? '');

    if (!context.mounted) return;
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
                  existing == null
                      ? 'Write Book Page'
                      : 'Edit Book Page',
                  style: Theme.of(ctx)
                      .textTheme
                      .titleLarge
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Page Title (e.g. ACID, Active Investment)',
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: flat.any((f) =>
                                f.$1.name.toLowerCase() ==
                                selectedTopic.toLowerCase())
                            ? flat
                                .firstWhere((f) =>
                                    f.$1.name.toLowerCase() ==
                                    selectedTopic.toLowerCase())
                                .$1
                                .name
                            : null,
                        isExpanded: true,
                        decoration: const InputDecoration(
                            labelText: 'Book / Chapter / Subdivision'),
                        items: [
                          for (final f in flat)
                            DropdownMenuItem(
                              value: f.$1.name,
                              child: Text(
                                f.$3,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (v) {
                          if (v != null) setSheet(() => selectedTopic = v);
                        },
                      ),
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      tooltip: 'New Chapter',
                      icon: const Icon(LucideIcons.folder_plus),
                      onPressed: () async {
                        Navigator.pop(ctx);
                        await _openCreateChapterDialog(context, repo);
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: urlCtrl,
                  decoration: const InputDecoration(
                      labelText: 'External Note / Source URL (optional)'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: bodyCtrl,
                  minLines: 5,
                  maxLines: 12,
                  decoration: const InputDecoration(
                      labelText: 'Page Content (Markdown)',
                      alignLabelWithHint: true),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () async {
                    if (titleCtrl.text.trim().isEmpty) return;
                    await repo.saveNote(
                      id: existing?.id,
                      title: titleCtrl.text,
                      contentMarkdown: bodyCtrl.text,
                      topicName: selectedTopic,
                      externalUrl: urlCtrl.text,
                    );
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                  child: const Text('Save Page to Book'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    titleCtrl.dispose();
    bodyCtrl.dispose();
    urlCtrl.dispose();
  }

  Future<void> _importMarkdownDialog(
    BuildContext context,
    KnowledgeRepository repo,
  ) async {
    final titleCtrl = TextEditingController();
    final topicCtrl = TextEditingController(text: 'General');
    final mdCtrl = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Import Markdown Note'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleCtrl,
                decoration: const InputDecoration(labelText: 'Note Title'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: topicCtrl,
                decoration: const InputDecoration(labelText: 'Topic'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: mdCtrl,
                minLines: 4,
                maxLines: 8,
                decoration: const InputDecoration(labelText: 'Markdown Text'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              if (titleCtrl.text.trim().isEmpty) return;
              await repo.importMarkdownNote(
                title: titleCtrl.text,
                markdown: mdCtrl.text,
                topicName: topicCtrl.text,
              );
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Import'),
          ),
        ],
      ),
    );
    titleCtrl.dispose();
    topicCtrl.dispose();
    mdCtrl.dispose();
  }
}
