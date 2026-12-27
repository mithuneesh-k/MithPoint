import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/module_providers.dart';
import '../../../core/services/timezone_service.dart';
import '../../../core/utils/category_icons.dart';
import '../../../core/widgets/mith_glossy_ui.dart';
import '../../learnings/presentation/learning_library_screen.dart';
import '../../learnings/presentation/save_learning_screen.dart';
import '../data/knowledge_repository.dart';

class _BookNode {
  const _BookNode({
    required this.cat,
    required this.indexCode,
    required this.depth,
    required this.pathString,
    required this.children,
  });

  final KnowledgeCategory cat;
  final String indexCode; // "" for root book, "1", "1.1", "1.1.1"...
  final int depth;
  final String pathString;
  final List<_BookNode> children;
}

class KnowledgeScreen extends ConsumerStatefulWidget {
  const KnowledgeScreen({super.key});

  @override
  ConsumerState<KnowledgeScreen> createState() => _KnowledgeScreenState();
}

class _KnowledgeScreenState extends ConsumerState<KnowledgeScreen> {
  String? _openBookId;
  String? _selectedNodeId; // Selected chapter/subdivision inside open book
  bool _showIndex = true;
  String _search = '';

  ({List<_BookNode> books, Map<String, _BookNode> byId, List<_BookNode> all})
      _buildBookTree(List<KnowledgeCategory> rawCats) {
    final cats = [...rawCats]..sort((a, b) {
        final cmp = a.sortOrder.compareTo(b.sortOrder);
        return cmp != 0 ? cmp : a.createdAt.compareTo(b.createdAt);
      });
    final idSet = {for (final c in cats) c.id};
    final nameSet = {for (final c in cats) c.name.trim().toLowerCase()};

    final roots = cats.where((c) {
      final p = c.parentName.trim();
      if (p.isEmpty) return true;
      return !idSet.contains(p) && !nameSet.contains(p.toLowerCase());
    }).toList();

    final byId = <String, _BookNode>{};
    final all = <_BookNode>[];
    final visited = <String>{};

    void attach(_BookNode parent, String prefix) {
      final pId = parent.cat.id.toLowerCase();
      final pName = parent.cat.name.trim().toLowerCase();
      final childrenCats = cats.where((c) {
        if (visited.contains(c.id)) return false;
        final p = c.parentName.trim().toLowerCase();
        if (p.isEmpty) return false;
        return p == pId || p == pName;
      }).toList();

      for (var i = 0; i < childrenCats.length; i++) {
        final childCat = childrenCats[i];
        visited.add(childCat.id);
        final code = prefix.isEmpty ? '${i + 1}' : '$prefix.${i + 1}';
        final path = '${parent.pathString} › ${childCat.name}';
        final childChildren = <_BookNode>[];
        final node = _BookNode(
          cat: childCat,
          indexCode: code,
          depth: parent.depth + 1,
          pathString: path,
          children: childChildren,
        );
        byId[childCat.id] = node;
        all.add(node);
        parent.children.add(node);
        attach(node, code);
      }
    }

    final books = <_BookNode>[];
    for (final r in roots) {
      if (!visited.add(r.id)) continue;
      final bookNode = _BookNode(
        cat: r,
        indexCode: '',
        depth: 0,
        pathString: r.name,
        children: [],
      );
      byId[r.id] = bookNode;
      all.add(bookNode);
      books.add(bookNode);
      attach(bookNode, '');
    }
    return (books: books, byId: byId, all: all);
  }

  List<_BookNode> _flatten(_BookNode root) {
    final out = <_BookNode>[];
    void walk(_BookNode n) {
      out.add(n);
      for (final ch in n.children) {
        walk(ch);
      }
    }
    walk(root);
    return out;
  }

  Set<String> _subtreeMatchers(_BookNode node) {
    final out = <String>{};
    void walk(_BookNode n) {
      out.add(n.cat.id.toLowerCase());
      out.add(n.cat.name.trim().toLowerCase());
      for (final ch in n.children) {
        walk(ch);
      }
    }
    walk(node);
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(knowledgeRepositoryProvider);
    final learningRepo = ref.watch(learningRepositoryProvider);

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          leading: _openBookId != null
              ? IconButton(
                  tooltip: 'Back to Book Shelf',
                  icon: const Icon(LucideIcons.arrow_left),
                  onPressed: () => setState(() {
                    _openBookId = null;
                    _selectedNodeId = null;
                  }),
                )
              : null,
          title: const Text('Knowledge & Books'),
          actions: [
            IconButton(
              tooltip: _openBookId == null
                  ? 'New Book or Chapter'
                  : 'New Chapter / Subdivision',
              icon: const Icon(LucideIcons.folder_plus),
              onPressed: () => _openCreateChapterDialog(
                context,
                repo,
                initialParent: _selectedNodeId ?? _openBookId,
              ),
            ),
            IconButton(
              tooltip: 'Import Markdown Note',
              icon: const Icon(LucideIcons.upload),
              onPressed: () => _importMarkdownDialog(context, repo),
            ),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Knowledge Books'),
              Tab(text: 'Daily Learnings'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _buildBooksTab(repo),
            _buildDailyLearningsTab(repo, learningRepo),
          ],
        ),
        floatingActionButton: FloatingActionButton.extended(
          heroTag: 'knowledge_write_fab',
          onPressed: () => _openNoteEditor(
            context,
            repo,
            preferredNodeId: _selectedNodeId ?? _openBookId,
          ),
          icon: const Icon(LucideIcons.file_plus),
          label: const Text('Write Page'),
        ),
      ),
    );
  }

  Widget _buildBooksTab(KnowledgeRepository repo) {
    return StreamBuilder<List<KnowledgeCategory>>(
      stream: repo.watchCategories(),
      builder: (context, catSnap) {
        final cats = catSnap.data ?? const <KnowledgeCategory>[];
        final tree = _buildBookTree(cats);

        return StreamBuilder<List<KnowledgeNote>>(
          stream: repo.watchNotes(),
          builder: (context, noteSnap) {
            final allNotes = noteSnap.data ?? const <KnowledgeNote>[];
            final openBook =
                _openBookId != null ? tree.byId[_openBookId!] : null;

            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                  child: TextField(
                    decoration: InputDecoration(
                      prefixIcon: const Icon(LucideIcons.search, size: 18),
                      hintText: openBook == null
                          ? 'Search across all Knowledge Books & Pages...'
                          : 'Search pages inside ${openBook.cat.name}...',
                      isDense: true,
                    ),
                    onChanged: (v) => setState(() => _search = v),
                  ),
                ),
                Expanded(
                  child: openBook == null && _search.trim().isEmpty
                      ? _buildBookShelfView(context, repo, tree.books, allNotes)
                      : openBook == null
                          ? _buildSearchPagesView(
                              context, repo, tree, allNotes)
                          : _buildOpenBookView(
                              context, repo, tree, openBook, allNotes),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildKnowledgeTrackerCard(
    BuildContext context,
    List<_BookNode> books,
    List<KnowledgeNote> allNotes,
  ) {
    final cs = Theme.of(context).colorScheme;
    final totalChapters = books.fold<int>(
      0,
      (sum, b) => sum + (_flatten(b).length - 1).clamp(0, 999),
    );
    final promotedCount = allNotes
        .where((n) => n.externalUrl.trim().isNotEmpty)
        .length;
    final sortedBooks = books.map((b) {
      final matchers = _subtreeMatchers(b);
      final count = allNotes
          .where((n) => matchers.contains(n.topicName.trim().toLowerCase()))
          .length;
      return (book: b, count: count);
    }).toList()
      ..sort((a, b) => b.count.compareTo(a.count));

    return MithGlossyCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(LucideIcons.layers, size: 17, color: cs.primary),
              const SizedBox(width: 8),
              const Text(
                'Knowledge Tracker',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
              ),
              const Spacer(),
              MithGlassPill(
                label: '${allNotes.length} indexed',
                color: cs.primary,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _KnowledgeStatChip(
                  label: 'Books',
                  value: '${books.length}',
                  color: cs.primary,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _KnowledgeStatChip(
                  label: 'Chapters',
                  value: '$totalChapters',
                  color: const Color(0xFF0284C7),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _KnowledgeStatChip(
                  label: 'Pages',
                  value: '${allNotes.length}',
                  color: const Color(0xFF16A36A),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _KnowledgeStatChip(
                  label: 'Linked',
                  value: '$promotedCount',
                  color: const Color(0xFF7C3AED),
                ),
              ),
            ],
          ),
          if (sortedBooks.any((e) => e.count > 0)) ...[
            const SizedBox(height: 10),
            for (final entry in sortedBooks.where((e) => e.count > 0).take(3)) ...[
              Builder(builder: (_) {
                final maxCount = sortedBooks.first.count.clamp(1, 99999);
                final c = CategoryIcons.parseHex(
                  entry.book.cat.colorHex,
                  cs.primary,
                );
                return Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              entry.book.cat.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 12, fontWeight: FontWeight.w700),
                            ),
                          ),
                          Text(
                            '${entry.count}p',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: c,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          value: (entry.count / maxCount).clamp(0.08, 1.0),
                          minHeight: 5,
                          color: c,
                          backgroundColor: c.withValues(alpha: 0.14),
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildBookShelfView(
    BuildContext context,
    KnowledgeRepository repo,
    List<_BookNode> books,
    List<KnowledgeNote> allNotes,
  ) {
    final cs = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 96),
      children: [
        MithHeroBanner(
          badgeText: 'Living Encyclopedia',
          title: 'Your Knowledge Shelf',
          subtitle:
              'Each subject is a permanent Hardcover Book. Subcategories are numbered Chapters; Notes are numbered Pages.',
          icon: LucideIcons.book_open_text,
          bottom: Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              MithGlassPill(
                icon: LucideIcons.book,
                label: '${books.length} Books',
                onDarkBanner: true,
              ),
              MithGlassPill(
                icon: LucideIcons.file_text,
                label: '${allNotes.length} Pages',
                onDarkBanner: true,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _buildKnowledgeTrackerCard(context, books, allNotes),
        const SizedBox(height: 14),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: 0.78,
          ),
          itemCount: books.length,
          itemBuilder: (context, idx) {
            final book = books[idx];
            final color = CategoryIcons.parseHex(book.cat.colorHex, cs.primary);
            final icon = CategoryIcons.forName(
              book.cat.iconName,
              categoryName: book.cat.name,
            );
            final matchers = _subtreeMatchers(book);
            final bookNotes = allNotes
                .where((n) => matchers.contains(n.topicName.trim().toLowerCase()))
                .toList();
            final chapterCount = _flatten(book).length - 1;

            return InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: () => setState(() {
                _openBookId = book.cat.id;
                _selectedNodeId = null;
                _showIndex = true;
              }),
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [color, color.withValues(alpha: 0.78)],
                  ),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: color.withValues(alpha: 0.25),
                      blurRadius: 16,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    // Hardcover spine groove
                    Container(
                      width: 12,
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.18),
                        borderRadius: const BorderRadius.horizontal(
                          left: Radius.circular(20),
                        ),
                      ),
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.2),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Icon(icon, color: Colors.white, size: 19),
                                ),
                                const Spacer(),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.22),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    '${bookNotes.length}p',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const Spacer(),
                            Text(
                              book.cat.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 16.5,
                                fontWeight: FontWeight.w900,
                                letterSpacing: -0.2,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              book.cat.description.isNotEmpty
                                  ? book.cat.description
                                  : '$chapterCount chapters · Tap to open',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.85),
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildOpenBookView(
    BuildContext context,
    KnowledgeRepository repo,
    ({List<_BookNode> books, Map<String, _BookNode> byId, List<_BookNode> all})
        tree,
    _BookNode openBook,
    List<KnowledgeNote> allNotes,
  ) {
    final cs = Theme.of(context).colorScheme;
    final color = CategoryIcons.parseHex(openBook.cat.colorHex, cs.primary);
    final activeNode =
        _selectedNodeId != null ? (tree.byId[_selectedNodeId!] ?? openBook) : openBook;
    final matchers = _subtreeMatchers(activeNode);
    final q = _search.trim().toLowerCase();

    final pages = allNotes.where((n) {
      if (!matchers.contains(n.topicName.trim().toLowerCase())) return false;
      if (q.isEmpty) return true;
      return n.title.toLowerCase().contains(q) ||
          n.contentMarkdown.toLowerCase().contains(q);
    }).toList();

    final indexNodes = _flatten(openBook).where((n) => n.depth > 0).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 96),
      children: [
        // Open Book Cover Header
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [color, color.withValues(alpha: 0.82)],
            ),
            borderRadius: BorderRadius.circular(22),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          openBook.cat.name,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        if (openBook.cat.description.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                            openBook.cat.description,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.88),
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: () => _openCreateChapterDialog(
                      context,
                      repo,
                      initialParent: activeNode.cat.id,
                    ),
                    icon: const Icon(LucideIcons.plus, size: 15),
                    label: const Text('Chapter'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                children: [
                  MithGlassPill(
                    icon: LucideIcons.list_tree,
                    label: '${indexNodes.length} chapters',
                    onDarkBanner: true,
                  ),
                  MithGlassPill(
                    icon: LucideIcons.file_text,
                    label: '${pages.length} pages in view',
                    onDarkBanner: true,
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Interactive Table of Contents Index
        MithGlossyCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              ListTile(
                dense: true,
                leading: Icon(LucideIcons.book_open, color: color, size: 18),
                title: const Text(
                  'Table of Contents / Book Index',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                ),
                trailing: IconButton(
                  icon: Icon(_showIndex
                      ? LucideIcons.chevron_up
                      : LucideIcons.chevron_down),
                  onPressed: () => setState(() => _showIndex = !_showIndex),
                ),
              ),
              if (_showIndex) ...[
                Divider(height: 1, color: cs.outlineVariant.withValues(alpha: 0.35)),
                ListTile(
                  dense: true,
                  selected: _selectedNodeId == null,
                  leading: const Icon(LucideIcons.layers, size: 16),
                  title: Text(
                    'All Chapters & Pages in ${openBook.cat.name}',
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                  onTap: () => setState(() => _selectedNodeId = null),
                ),
                for (final node in indexNodes)
                  ListTile(
                    dense: true,
                    selected: _selectedNodeId == node.cat.id,
                    contentPadding: EdgeInsets.only(
                      left: 16.0 + (node.depth - 1) * 18.0,
                      right: 8,
                    ),
                    leading: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        node.indexCode,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: color,
                        ),
                      ),
                    ),
                    title: Text(
                      node.cat.name,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: _selectedNodeId == node.cat.id
                            ? FontWeight.w800
                            : FontWeight.w600,
                      ),
                    ),
                    trailing: PopupMenuButton<String>(
                      iconSize: 17,
                      onSelected: (v) async {
                        if (v == 'sub') {
                          await _openCreateChapterDialog(context, repo,
                              initialParent: node.cat.id);
                        } else if (v == 'delete') {
                          await repo.deleteCategory(node.cat.id);
                          if (_selectedNodeId == node.cat.id && mounted) {
                            setState(() => _selectedNodeId = null);
                          }
                        }
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(
                            value: 'sub', child: Text('+ Add Subdivision')),
                        PopupMenuItem(
                            value: 'delete', child: Text('Delete Chapter')),
                      ],
                    ),
                    onTap: () => setState(() => _selectedNodeId = node.cat.id),
                  ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Active Chapter Header
        Row(
          children: [
            Expanded(
              child: Text(
                activeNode.pathString,
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 13.5,
                  color: color,
                ),
              ),
            ),
            Text(
              '${pages.length} ${pages.length == 1 ? 'Page' : 'Pages'}',
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
            ),
          ],
        ),
        const SizedBox(height: 8),

        if (pages.isEmpty)
          MithGlossyCard(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                Text(
                  'No pages in "${activeNode.cat.name}" yet.',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                Text(
                  'Tap Write Page to add notes like ACID, Investments, or Concepts.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                ),
              ],
            ),
          )
        else
          for (var pIdx = 0; pIdx < pages.length; pIdx++)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: MithGlossyCard(
                padding: const EdgeInsets.all(14),
                onTap: () => _openBookPageReader(
                  context,
                  repo,
                  pages,
                  pIdx,
                  activeNode.pathString,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        MithGlassPill(
                          label: 'Page ${pIdx + 1}',
                          color: color,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            pages[pIdx].topicName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ),
                        Text(
                          'Rev ${pages[pIdx].revision}',
                          style: TextStyle(
                              fontSize: 11, color: cs.onSurfaceVariant),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      pages[pIdx].title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (pages[pIdx].contentMarkdown.trim().isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        pages[pIdx].contentMarkdown.trim(),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.4,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
      ],
    );
  }

  Widget _buildSearchPagesView(
    BuildContext context,
    KnowledgeRepository repo,
    ({List<_BookNode> books, Map<String, _BookNode> byId, List<_BookNode> all})
        tree,
    List<KnowledgeNote> allNotes,
  ) {
    final q = _search.trim().toLowerCase();
    final hits = allNotes
        .where((n) =>
            n.title.toLowerCase().contains(q) ||
            n.contentMarkdown.toLowerCase().contains(q) ||
            n.topicName.toLowerCase().contains(q))
        .toList();
    if (hits.isEmpty) {
      return const Center(child: Text('No matching book pages found.'));
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      itemCount: hits.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, idx) {
        final note = hits[idx];
        return MithGlossyCard(
          padding: const EdgeInsets.all(14),
          onTap: () =>
              _openBookPageReader(context, repo, hits, idx, note.topicName),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              MithGlassPill(label: note.topicName),
              const SizedBox(height: 6),
              Text(note.title,
                  style: const TextStyle(
                      fontWeight: FontWeight.w800, fontSize: 15)),
              if (note.contentMarkdown.trim().isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  note.contentMarkdown.trim(),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 12.5,
                      color: Theme.of(context).colorScheme.onSurfaceVariant),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  /// Non-editable Book Page Reader (`Page X of Y`) with Prev/Next flip & Edit toggle!
  Future<void> _openBookPageReader(
    BuildContext context,
    KnowledgeRepository repo,
    List<KnowledgeNote> pages,
    int initialIndex,
    String breadcrumb,
  ) async {
    var index = initialIndex.clamp(0, pages.length - 1);
    final cs = Theme.of(context).colorScheme;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          final page = pages[index];
          return SafeArea(
            child: DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.78,
              minChildSize: 0.5,
              maxChildSize: 0.95,
              builder: (_, scrollCtrl) => Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 12, 8),
                    child: Row(
                      children: [
                        MithGlassPill(
                          label: 'Page ${index + 1} of ${pages.length}',
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '$breadcrumb · Rev ${page.revision}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 11.5, color: cs.onSurfaceVariant),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Copy Markdown',
                          icon: const Icon(LucideIcons.copy, size: 18),
                          onPressed: () async {
                            await Clipboard.setData(
                              ClipboardData(
                                  text: repo.exportNoteToMarkdown(page)),
                            );
                            if (ctx.mounted) {
                              ScaffoldMessenger.of(ctx).showSnackBar(
                                const SnackBar(
                                    content:
                                        Text('Page Markdown copied.')),
                              );
                            }
                          },
                        ),
                        IconButton(
                          tooltip: 'Delete Page',
                          icon: Icon(LucideIcons.trash,
                              size: 18, color: cs.error),
                          onPressed: () async {
                            await repo.deleteNote(page.id);
                            if (ctx.mounted) Navigator.pop(ctx);
                          },
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  Expanded(
                    child: ListView(
                      controller: scrollCtrl,
                      padding: const EdgeInsets.fromLTRB(22, 18, 22, 24),
                      children: [
                        Text(
                          page.title,
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -0.4,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Chapter: ${page.topicName}',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: cs.primary,
                          ),
                        ),
                        if (page.externalUrl.trim().isNotEmpty) ...[
                          const SizedBox(height: 10),
                          InkWell(
                            onTap: () async {
                              final u = Uri.tryParse(page.externalUrl.trim());
                              if (u != null) {
                                await launchUrl(u,
                                    mode: LaunchMode.externalApplication);
                              }
                            },
                            child: MithGlassPill(
                              icon: LucideIcons.external_link,
                              label: page.externalUrl,
                            ),
                          ),
                        ],
                        const SizedBox(height: 16),
                        SelectableText(
                          page.contentMarkdown.trim().isEmpty
                              ? '(This page has no written text yet. Tap Edit Page below to write.)'
                              : page.contentMarkdown,
                          style: const TextStyle(fontSize: 15, height: 1.65),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
                    child: Row(
                      children: [
                        OutlinedButton.icon(
                          onPressed: index > 0
                              ? () => setSheet(() => index--)
                              : null,
                          icon: const Icon(LucideIcons.chevron_left, size: 16),
                          label: const Text('Prev'),
                        ),
                        const SizedBox(width: 8),
                        OutlinedButton.icon(
                          onPressed: index < pages.length - 1
                              ? () => setSheet(() => index++)
                              : null,
                          icon: const Icon(LucideIcons.chevron_right, size: 16),
                          label: const Text('Next'),
                        ),
                        const Spacer(),
                        FilledButton.icon(
                          onPressed: () {
                            Navigator.pop(ctx);
                            _openNoteEditor(context, repo, existing: page);
                          },
                          icon: const Icon(LucideIcons.pencil, size: 15),
                          label: const Text('Edit Page'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildDailyLearningsTab(
    KnowledgeRepository kRepo,
    dynamic learningRepo,
  ) {
    final tz = TimezoneService.instance;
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
                child: const Text('All Captures'),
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
                  final body = l.takeaway.isNotEmpty
                      ? l.takeaway
                      : (l.notes.isNotEmpty ? l.notes : l.rawCaptureText);
                  return MithGlossyCard(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            MithGlassPill(
                              label: l.sourceType.toUpperCase(),
                            ),
                            const SizedBox(width: 6),
                            MithGlassPill(
                              label: l.category,
                              color: Colors.teal.shade700,
                            ),
                            const Spacer(),
                            Text(
                              tz.formatDdMmYyyy(tz.parseDateKey(l.dateKey)),
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          l.title.isNotEmpty
                              ? l.title
                              : tz.formatDdMmYyyy(tz.parseDateKey(l.dateKey)),
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                          ),
                        ),
                        if (body.trim().isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            body.trim(),
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
                          ),
                        ],
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            TextButton.icon(
                              onPressed: () async {
                                await kRepo.promoteLearningToNote(l);
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                        content: Text(
                                            'Added as a Book Page in Knowledge!')),
                                  );
                                }
                              },
                              icon: const Icon(LucideIcons.book_plus, size: 15),
                              label: const Text('Add as Book Page'),
                            ),
                          ],
                        ),
                      ],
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
    final descCtrl = TextEditingController();
    final cats = await repo.watchCategories().first;
    final tree = _buildBookTree(cats);
    var selectedParent =
        (initialParent != null && tree.byId.containsKey(initialParent))
            ? initialParent
            : '';

    if (!context.mounted) return;
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('New Book / Chapter / Subdivision'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                value: selectedParent,
                isExpanded: true,
                decoration:
                    const InputDecoration(labelText: 'Inside Book or Chapter'),
                items: [
                  const DropdownMenuItem(
                      value: '', child: Text('Top-Level Knowledge Book')),
                  for (final n in tree.all)
                    DropdownMenuItem(
                      value: n.cat.id,
                      child: Text(n.pathString, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) => setDlg(() => selectedParent = v ?? ''),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: nameCtrl,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Title',
                  hintText: 'e.g. DBMS, Investments, Psychology...',
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: descCtrl,
                decoration: const InputDecoration(
                    labelText: 'Description (optional)'),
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
                final newId = await repo.saveCategory(
                  name: n,
                  parentName: selectedParent,
                  description: descCtrl.text,
                );
                if (mounted) {
                  setState(() {
                    if (selectedParent.isEmpty) {
                      _openBookId = newId;
                      _selectedNodeId = null;
                    } else {
                      _selectedNodeId = newId;
                    }
                  });
                }
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Create'),
            ),
          ],
        ),
      ),
    );
    nameCtrl.dispose();
    descCtrl.dispose();
  }

  Future<void> _openNoteEditor(
    BuildContext context,
    KnowledgeRepository repo, {
    KnowledgeNote? existing,
    String? preferredNodeId,
  }) async {
    final cats = await repo.watchCategories().first;
    final tree = _buildBookTree(cats);
    final preferredNode =
        preferredNodeId != null ? tree.byId[preferredNodeId] : null;
    final initialTopic = existing?.topicName ??
        preferredNode?.cat.name ??
        (tree.books.isNotEmpty ? tree.books.first.cat.name : 'Technology');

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
                  existing == null ? 'Write Book Page' : 'Edit Book Page',
                  style: Theme.of(ctx)
                      .textTheme
                      .titleLarge
                      ?.copyWith(fontWeight: FontWeight.w800),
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
                        value: tree.all.any((f) =>
                                f.cat.name.toLowerCase() ==
                                selectedTopic.toLowerCase())
                            ? tree.all
                                .firstWhere((f) =>
                                    f.cat.name.toLowerCase() ==
                                    selectedTopic.toLowerCase())
                                .cat
                                .name
                            : null,
                        isExpanded: true,
                        decoration: const InputDecoration(
                            labelText: 'Book / Chapter / Subdivision'),
                        items: [
                          for (final f in tree.all)
                            DropdownMenuItem(
                              value: f.cat.name,
                              child: Text(
                                f.pathString,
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
                        await _openCreateChapterDialog(context, repo,
                            initialParent: _selectedNodeId ?? _openBookId);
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
                  minLines: 6,
                  maxLines: 14,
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
    final topicCtrl = TextEditingController(text: 'Technology');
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
                decoration: const InputDecoration(labelText: 'Page Title'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: topicCtrl,
                decoration:
                    const InputDecoration(labelText: 'Book / Chapter'),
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

class _KnowledgeStatChip extends StatelessWidget {
  const _KnowledgeStatChip({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.22)),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w900,
              color: color,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 1),
          Text(
            label,
            style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}
