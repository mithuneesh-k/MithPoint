import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/providers/module_providers.dart';
import '../../../core/widgets/mith_glossy_ui.dart';
import '../../knowledge/data/knowledge_repository.dart';
import '../data/library_repository.dart';
import '../data/library_shelves_spec.dart';

class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key});

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> {
  MithShelfId? _activeShelf;
  String _search = '';
  int _tunedShowIdx = 0;
  final Set<String> _expandedRows = {'lcol_mov_my_favourites', 'lcol_mus_isai_malai'};

  Future<void> _openUrl(String raw) async {
    final uri = Uri.tryParse(raw.trim());
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(libraryRepositoryProvider);
    final kRepo = ref.watch(knowledgeRepositoryProvider);
    final activeDef = _activeShelf != null ? LibraryShelvesSpec.defFor(_activeShelf!) : null;
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        leading: _activeShelf != null
            ? IconButton(
                tooltip: 'Back to Aisle',
                icon: const Icon(LucideIcons.arrow_left),
                onPressed: () => setState(() => _activeShelf = null),
              )
            : null,
        title: Text(activeDef == null
            ? 'MithOS Library'
            : '${activeDef.aisleNumber} · ${activeDef.label}'),
        actions: [
          if (_activeShelf != null)
            IconButton(
              tooltip: 'New List / Row',
              icon: const Icon(LucideIcons.folder_plus),
              onPressed: () => _openCreateRowDialog(context, repo, activeDef!),
            ),
        ],
      ),
      floatingActionButton: _activeShelf != null
          ? FloatingActionButton(
              heroTag: 'library_add_fab',
              onPressed: () => _openItemEditor(
                context,
                repo,
                initialShelf: _activeShelf!,
              ),
              child: const Icon(LucideIcons.plus),
            )
          : null,
      body: StreamBuilder<List<LibraryItem>>(
        stream: repo.watchItems(),
        builder: (context, itemsSnap) {
          final allItems = itemsSnap.data ?? const <LibraryItem>[];
          return StreamBuilder<List<LibraryCollection>>(
            stream: repo.watchCollections(),
            builder: (context, colsSnap) {
              final allCollections = colsSnap.data ?? const <LibraryCollection>[];
              return StreamBuilder<List<LibraryCollectionItem>>(
                stream: repo.watchCollectionLinks(),
                builder: (context, linksSnap) {
                  final allLinks =
                      linksSnap.data ?? const <LibraryCollectionItem>[];

                  return Column(
                    children: [
                      // Search & optional quick Shelf strip when inside a shelf
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
                        child: TextField(
                          decoration: InputDecoration(
                            prefixIcon: const Icon(LucideIcons.search, size: 18),
                            hintText: _activeShelf == null
                                ? 'Search books, 511 movies, shows, 523 tracks...'
                                : 'Search inside ${activeDef!.shortLabel}...',
                            isDense: true,
                          ),
                          onChanged: (v) => setState(() => _search = v),
                        ),
                      ),
                      if (_activeShelf != null)
                        SizedBox(
                          height: 44,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            itemCount: LibraryShelvesSpec.shelves.length,
                            separatorBuilder: (_, __) => const SizedBox(width: 6),
                            itemBuilder: (_, idx) {
                              final def = LibraryShelvesSpec.shelves[idx];
                              final selected = _activeShelf == def.id;
                              return ChoiceChip(
                                avatar: Icon(
                                  def.icon,
                                  size: 15,
                                  color: selected ? Colors.white : def.accentColor,
                                ),
                                label: Text('${def.aisleNumber} ${def.shortLabel}'),
                                selected: selected,
                                selectedColor: def.accentColor,
                                labelStyle: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: selected ? Colors.white : cs.onSurface,
                                ),
                                onSelected: (_) => setState(() {
                                  _activeShelf = def.id;
                                  _tunedShowIdx = 0;
                                }),
                              );
                            },
                          ),
                        ),
                      Expanded(
                        child: _search.trim().isNotEmpty && _activeShelf == null
                            ? _buildSearchResults(
                                context, repo, kRepo, allItems, allCollections, allLinks)
                            : _activeShelf == null
                                ? _buildAisleHall(
                                    context, allItems, allCollections, allLinks)
                                : _buildShelfInterior(
                                    context,
                                    repo,
                                    kRepo,
                                    activeDef!,
                                    allItems,
                                    allCollections,
                                    allLinks,
                                  ),
                      ),
                    ],
                  );
                },
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildSearchResults(
    BuildContext context,
    LibraryRepository repo,
    KnowledgeRepository kRepo,
    List<LibraryItem> allItems,
    List<LibraryCollection> allCollections,
    List<LibraryCollectionItem> allLinks,
  ) {
    final q = _search.trim().toLowerCase();
    final hits = allItems
        .where((i) =>
            i.title.toLowerCase().contains(q) ||
            i.creator.toLowerCase().contains(q) ||
            i.genres.toLowerCase().contains(q) ||
            i.notes.toLowerCase().contains(q))
        .take(80)
        .toList();
    if (hits.isEmpty) {
      return const Center(
        child: Text('No matching library items found.'),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
      itemCount: hits.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, idx) {
        final item = hits[idx];
        final def = LibraryShelvesSpec.defFor(
          LibraryShelvesSpec.shelfForMediaType(item.mediaType),
        );
        return MithGlossyCard(
          padding: const EdgeInsets.all(12),
          onTap: () => _openItemReaderSheet(
            context,
            repo,
            kRepo,
            item,
            def,
            allCollections,
            allLinks,
          ),
          child: Row(
            children: [
              MithCachedCoverImage(
                url: item.coverUrl,
                fallbackIcon: def.icon,
                accentColor: def.accentColor,
                width: 46,
                height: 64,
                fallbackTitle: item.title,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    MithGlassPill(
                      label: '${def.aisleNumber} ${def.shortLabel}',
                      color: def.accentColor,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                      ),
                    ),
                    if (item.creator.isNotEmpty)
                      Text(
                        item.creator,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              const Icon(LucideIcons.chevron_right, size: 18),
            ],
          ),
        );
      },
    );
  }

  Widget _buildAisleHall(
    BuildContext context,
    List<LibraryItem> allItems,
    List<LibraryCollection> allCollections,
    List<LibraryCollectionItem> allLinks,
  ) {
    final cs = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 40),
      children: [
        MithHeroBanner(
          badgeText: 'Curated Personal Archive',
          title: 'Walk the 7 Shelves',
          subtitle:
              'Standing side-view of your personal library. Tap a wooden end-cap to enter its aisle.',
          icon: LucideIcons.library,
          bottom: Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              MithGlassPill(
                icon: LucideIcons.layers,
                label: '${allItems.length} total items',
                onDarkBanner: true,
              ),
              MithGlassPill(
                icon: LucideIcons.folder,
                label: '${allCollections.length} curated rows',
                onDarkBanner: true,
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        for (final def in LibraryShelvesSpec.shelves)
          Builder(
            builder: (context) {
              final rows = LibraryShelvesSpec.buildShelfRows(
                shelfId: def.id,
                allItems: allItems,
                allCollections: allCollections,
                allLinks: allLinks,
              );
              final shelfItems = allItems
                  .where((i) =>
                      LibraryShelvesSpec.shelfForMediaType(i.mediaType) == def.id)
                  .toList();
              final previewCovers = shelfItems
                  .where((i) => i.coverUrl.trim().isNotEmpty)
                  .take(4)
                  .toList();

              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Material(
                  color: Colors.transparent,
                  borderRadius: BorderRadius.circular(22),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(22),
                    onTap: () => setState(() {
                      _activeShelf = def.id;
                      _tunedShowIdx = 0;
                    }),
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(22),
                        color: cs.surface,
                        border: Border.all(
                          color: def.accentColor.withValues(alpha: 0.25),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: def.accentColor.withValues(alpha: 0.08),
                            blurRadius: 16,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Left Side-View Wooden Shelf End Plank
                            Container(
                              width: 72,
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [def.woodTop, def.woodBottom],
                                ),
                                borderRadius: const BorderRadius.horizontal(
                                  left: Radius.circular(21),
                                ),
                              ),
                              padding: const EdgeInsets.symmetric(
                                  vertical: 14, horizontal: 8),
                              child: Column(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(alpha: 0.2),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      def.aisleNumber,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w900,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                  Icon(def.icon, color: Colors.white, size: 24),
                                  Text(
                                    '${shelfItems.length}',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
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
                                        Expanded(
                                          child: Text(
                                            def.label,
                                            style: const TextStyle(
                                              fontSize: 16,
                                              fontWeight: FontWeight.w800,
                                              letterSpacing: -0.3,
                                            ),
                                          ),
                                        ),
                                        MithGlassPill(
                                          label: '${rows.length} rows',
                                          color: def.accentColor,
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      def.subtitle,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: cs.onSurfaceVariant,
                                      ),
                                    ),
                                    if (previewCovers.isNotEmpty) ...[
                                      const SizedBox(height: 10),
                                      SizedBox(
                                        height: 44,
                                        child: ListView.separated(
                                          scrollDirection: Axis.horizontal,
                                          itemCount: previewCovers.length,
                                          separatorBuilder: (_, __) =>
                                              const SizedBox(width: 6),
                                          itemBuilder: (_, j) =>
                                              MithCachedCoverImage(
                                            url: previewCovers[j].coverUrl,
                                            fallbackIcon: def.icon,
                                            accentColor: def.accentColor,
                                            width: 32,
                                            height: 44,
                                            borderRadius: 6,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                            const Padding(
                              padding: EdgeInsets.only(right: 10),
                              child: Icon(LucideIcons.chevron_right, size: 18),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
      ],
    );
  }

  Widget _buildShelfInterior(
    BuildContext context,
    LibraryRepository repo,
    KnowledgeRepository kRepo,
    MithShelfDef def,
    List<LibraryItem> allItems,
    List<LibraryCollection> allCollections,
    List<LibraryCollectionItem> allLinks,
  ) {
    final rows = LibraryShelvesSpec.buildShelfRows(
      shelfId: def.id,
      allItems: allItems,
      allCollections: allCollections,
      allLinks: allLinks,
    );
    final q = _search.trim().toLowerCase();
    final filteredRows = q.isEmpty
        ? rows
        : rows
            .map((r) => MithShelfRowBucket(
                  id: r.id,
                  title: r.title,
                  subtitle: r.subtitle,
                  isToRead: r.isToRead,
                  isRead: r.isRead,
                  collection: r.collection,
                  items: r.items
                      .where((i) =>
                          i.title.toLowerCase().contains(q) ||
                          i.creator.toLowerCase().contains(q) ||
                          i.genres.toLowerCase().contains(q))
                      .toList(),
                ))
            .where((r) => r.items.isNotEmpty)
            .toList();

    // TV Shows get interactive TV Channel Set at top
    if (def.id == MithShelfId.show) {
      final shows = filteredRows.expand((r) => r.items).toList();
      return _buildTvChannelView(
        context,
        repo,
        kRepo,
        def,
        shows,
        allCollections,
        allLinks,
      );
    }

    if (filteredRows.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            def.emptyHint,
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 96),
      itemCount: filteredRows.length,
      separatorBuilder: (_, __) => const SizedBox(height: 14),
      itemBuilder: (context, rIdx) {
        final row = filteredRows[rIdx];
        final isCollapsibleMedium =
            def.id == MithShelfId.movie || def.id == MithShelfId.music;
        final isExpanded = !isCollapsibleMedium ||
            q.isNotEmpty ||
            _expandedRows.contains(row.id) ||
            (rIdx == 0 && _expandedRows.isEmpty);

        return DragTarget<Map<String, String>>(
          onWillAcceptWithDetails: (details) => row.collection != null,
          onAcceptWithDetails: (details) async {
            if (row.collection == null) return;
            final itemId = details.data['itemId']!;
            final fromColId = details.data['fromColId'];
            await repo.moveItemBetweenCollections(
              itemId: itemId,
              fromCollectionId: fromColId,
              toCollectionId: row.collection!.id,
              updatedStatus: def.id == MithShelfId.book
                  ? (row.isRead
                      ? 'completed'
                      : row.isToRead
                          ? 'planned'
                          : null)
                  : null,
            );
          },
          builder: (context, candidateData, _) {
            final isHovering = candidateData.isNotEmpty;
            return AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                color: isHovering
                    ? def.accentColor.withValues(alpha: 0.08)
                    : Theme.of(context).colorScheme.surface,
                border: Border.all(
                  color: isHovering
                      ? def.accentColor
                      : def.accentColor.withValues(alpha: 0.2),
                  width: isHovering ? 2 : 1,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Row Header Bar
                  InkWell(
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(21),
                    ),
                    onTap: isCollapsibleMedium
                        ? () => setState(() {
                              if (isExpanded) {
                                _expandedRows.remove(row.id);
                              } else {
                                _expandedRows.add(row.id);
                              }
                            })
                        : null,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            def.accentColor.withValues(alpha: 0.12),
                            def.accentColor.withValues(alpha: 0.03),
                          ],
                        ),
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(21),
                        ),
                      ),
                      child: Row(
                        children: [
                          if (def.id == MithShelfId.music)
                            Container(
                              width: 24,
                              height: 24,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: RadialGradient(
                                  colors: [
                                    def.accentColor,
                                    def.accentColor,
                                    const Color(0xFF111827),
                                    const Color(0xFF374151),
                                    const Color(0xFF111827),
                                  ],
                                  stops: const [0.0, 0.30, 0.34, 0.72, 1.0],
                                ),
                                border: Border.all(
                                  color: Colors.black54,
                                  width: 1,
                                ),
                              ),
                              child: Center(
                                child: Container(
                                  width: 4,
                                  height: 4,
                                  decoration: const BoxDecoration(
                                    color: Colors.white,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ),
                            )
                          else if (def.id == MithShelfId.movie)
                            Container(
                              width: 24,
                              height: 24,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: SweepGradient(
                                  colors: [
                                    Colors.grey.shade300,
                                    def.accentColor.withValues(alpha: 0.45),
                                    Colors.white,
                                    def.accentColor.withValues(alpha: 0.35),
                                    Colors.grey.shade300,
                                  ],
                                ),
                                border: Border.all(
                                  color: def.accentColor.withValues(alpha: 0.5),
                                  width: 1,
                                ),
                              ),
                              child: Center(
                                child: Container(
                                  width: 6,
                                  height: 6,
                                  decoration: BoxDecoration(
                                    color: Theme.of(context).colorScheme.surface,
                                    shape: BoxShape.circle,
                                    border: Border.all(color: Colors.black26),
                                  ),
                                ),
                              ),
                            )
                          else
                            Icon(
                              def.icon,
                              size: 18,
                              color: def.accentColor,
                            ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  row.title,
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                if (row.subtitle.isNotEmpty)
                                  Text(
                                    row.subtitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          MithGlassPill(
                            label: '${row.items.length}',
                            color: def.accentColor,
                          ),
                          if (row.collection != null)
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              tooltip: 'Add to ${row.title}',
                              icon: const Icon(LucideIcons.plus, size: 17),
                              onPressed: () => _openItemEditor(
                                context,
                                repo,
                                initialShelf: def.id,
                                initialCollectionId: row.collection!.id,
                              ),
                            ),
                          if (isCollapsibleMedium)
                            Icon(
                              isExpanded
                                  ? LucideIcons.chevron_up
                                  : LucideIcons.chevron_down,
                              size: 18,
                            ),
                        ],
                      ),
                    ),
                  ),

                  if (isExpanded) ...[
                    if (row.items.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          def.id == MithShelfId.book
                              ? 'Drag a book onto this wooden shelf plank or tap + to add.'
                              : 'No items in this list yet.',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                          ),
                        ),
                      )
                    else
                      _buildRowContent(
                        context,
                        repo,
                        kRepo,
                        def,
                        row,
                        allCollections,
                        allLinks,
                      ),
                  ],

                  // Wooden shelf ledge at the bottom of Book planks
                  if (def.id == MithShelfId.book)
                    Container(
                      height: 10,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [def.woodTop, def.woodBottom],
                        ),
                        borderRadius: const BorderRadius.vertical(
                          bottom: Radius.circular(21),
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildRowContent(
    BuildContext context,
    LibraryRepository repo,
    KnowledgeRepository kRepo,
    MithShelfDef def,
    MithShelfRowBucket row,
    List<LibraryCollection> allCollections,
    List<LibraryCollectionItem> allLinks,
  ) {
    final cs = Theme.of(context).colorScheme;

    // 1. Movies: 3-column CD Jewel Case Poster Grid with exact #1..#N rank!
    if (def.id == MithShelfId.movie) {
      return GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.all(12),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          crossAxisSpacing: 8,
          mainAxisSpacing: 10,
          childAspectRatio: 0.56,
        ),
        itemCount: row.items.length,
        itemBuilder: (context, idx) {
          final m = row.items[idx];
          return InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => _openItemReaderSheet(
              context,
              repo,
              kRepo,
              m,
              def,
              allCollections,
              allLinks,
              currentRowId: row.collection?.id,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(
                        color: def.accentColor.withValues(alpha: 0.35),
                        width: 1.2,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.14),
                          blurRadius: 8,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        MithCachedCoverImage(
                          url: m.coverUrl,
                          fallbackIcon: LucideIcons.clapperboard,
                          accentColor: def.accentColor,
                          width: double.infinity,
                          height: double.infinity,
                          borderRadius: 10,
                          fallbackTitle: m.title,
                        ),
                        // CD Jewel Case hinge strip
                        Positioned(
                          top: 0,
                          bottom: 0,
                          left: 0,
                          width: 7,
                          child: Container(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  Colors.white.withValues(alpha: 0.35),
                                  Colors.black.withValues(alpha: 0.35),
                                ],
                              ),
                            ),
                          ),
                        ),
                        // Glossy diagonal acrylic sheen
                        IgnorePointer(
                          child: Container(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  Colors.white.withValues(alpha: 0.16),
                                  Colors.transparent,
                                  Colors.black.withValues(alpha: 0.18),
                                ],
                                stops: const [0.0, 0.45, 1.0],
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          top: 5,
                          left: 10,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.72),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '#${idx + 1}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        ),
                        if (m.rating != null)
                          Positioned(
                            bottom: 5,
                            right: 5,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 5, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.amber.shade700,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                '★${m.rating}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  m.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    height: 1.15,
                  ),
                ),
                if (m.releaseYear.isNotEmpty)
                  Text(
                    m.releaseYear,
                    style: TextStyle(fontSize: 10, color: cs.onSurfaceVariant),
                  ),
              ],
            ),
          );
        },
      );
    }

    // 2. Music: Grooved Vinyl Tracklist with exact #1..#N rank & Spotify album covers!
    if (def.id == MithShelfId.music) {
      return ListView.separated(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(vertical: 4),
        itemCount: row.items.length,
        separatorBuilder: (_, __) => Divider(
          height: 1,
          color: cs.outlineVariant.withValues(alpha: 0.3),
        ),
        itemBuilder: (context, idx) {
          final track = row.items[idx];
          return ListTile(
            dense: true,
            onTap: () => _openItemReaderSheet(
              context,
              repo,
              kRepo,
              track,
              def,
              allCollections,
              allLinks,
              currentRowId: row.collection?.id,
            ),
            leading: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 24,
                  child: Text(
                    '${idx + 1}',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: def.accentColor,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                MithCachedCoverImage(
                  url: track.coverUrl,
                  fallbackIcon: LucideIcons.disc,
                  accentColor: def.accentColor,
                  width: 40,
                  height: 40,
                  borderRadius: 8,
                ),
              ],
            ),
            title: Text(
              track.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
            ),
            subtitle: Text(
              track.creator.isNotEmpty ? track.creator : 'Spotify Vinyl Crate',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11.5),
            ),
            trailing: track.url.trim().isNotEmpty
                ? IconButton(
                    icon: Icon(LucideIcons.external_link,
                        size: 16, color: def.accentColor),
                    onPressed: () => _openUrl(track.url),
                  )
                : null,
          );
        },
      );
    }

    // 3. Books / Videos / Articles / Podcasts: Rich Medium Cards with Drag & Move!
    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.all(12),
      itemCount: row.items.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, idx) {
        final item = row.items[idx];
        final isNewspaper = def.id == MithShelfId.article;
        final cardBody = Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isNewspaper
                ? const Color(0xFFFFFBF2)
                : cs.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isNewspaper
                  ? const Color(0xFFD6CEB8)
                  : cs.outlineVariant.withValues(alpha: 0.55),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              MithCachedCoverImage(
                url: item.coverUrl,
                fallbackIcon: def.icon,
                accentColor: def.accentColor,
                width: def.id == MithShelfId.book ? 54 : 62,
                height: def.id == MithShelfId.book ? 78 : 62,
                borderRadius: 10,
                fallbackTitle: item.title,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (isNewspaper)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2),
                            margin: const EdgeInsets.only(right: 6),
                            decoration: BoxDecoration(
                              color: Colors.black87,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: const Text(
                              'PRESS',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 9,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 1,
                              ),
                            ),
                          ),
                        Expanded(
                          child: Text(
                            item.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                              fontFamily: isNewspaper ? 'serif' : null,
                              color: isNewspaper ? Colors.black87 : null,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (item.creator.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        item.creator,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: isNewspaper ? Colors.black54 : cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        if (item.rating != null)
                          MithGlassPill(
                            label: '★ ${item.rating}/10',
                            color: Colors.amber.shade800,
                          ),
                        if (item.pdfUrl.trim().isNotEmpty)
                          MithGlassPill(
                            icon: LucideIcons.file_text,
                            label: 'PDF Ready',
                            color: Colors.red.shade700,
                          ),
                        MithGlassPill(
                          label: item.status.toUpperCase(),
                          color: def.accentColor,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (def.id == MithShelfId.book)
                IconButton(
                  tooltip: 'Move Row',
                  icon: const Icon(LucideIcons.arrow_left_right, size: 17),
                  onPressed: () => _openMoveRowSheet(
                    context,
                    repo,
                    item,
                    def,
                    allCollections,
                    row.collection?.id,
                  ),
                ),
            ],
          ),
        );

        final wrappedCard = InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => _openItemReaderSheet(
            context,
            repo,
            kRepo,
            item,
            def,
            allCollections,
            allLinks,
            currentRowId: row.collection?.id,
          ),
          child: cardBody,
        );

        if (def.id == MithShelfId.book) {
          return LongPressDraggable<Map<String, String>>(
            data: {
              'itemId': item.id,
              if (row.collection != null) 'fromColId': row.collection!.id,
            },
            feedback: Material(
              elevation: 8,
              borderRadius: BorderRadius.circular(16),
              child: SizedBox(width: 280, child: cardBody),
            ),
            child: wrappedCard,
          );
        }
        return wrappedCard;
      },
    );
  }

  Widget _buildTvChannelView(
    BuildContext context,
    LibraryRepository repo,
    KnowledgeRepository kRepo,
    MithShelfDef def,
    List<LibraryItem> shows,
    List<LibraryCollection> allCollections,
    List<LibraryCollectionItem> allLinks,
  ) {
    if (shows.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(def.emptyHint, textAlign: TextAlign.center),
        ),
      );
    }
    final safeIdx = _tunedShowIdx.clamp(0, shows.length - 1);
    final current = shows[safeIdx];

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 96),
      children: [
        // MithOS Retro-Smart TV Screen
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF0F172A), Color(0xFF1E1B4B)],
            ),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: def.accentColor, width: 2.5),
            boxShadow: [
              BoxShadow(
                color: def.accentColor.withValues(alpha: 0.25),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: def.accentColor,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'CH ${(safeIdx + 1).toString().padLeft(2, '0')} · ON AIR',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: 'Prev Channel',
                    icon: const Icon(LucideIcons.chevron_left,
                        color: Colors.white),
                    onPressed: () => setState(() => _tunedShowIdx =
                        (safeIdx - 1 + shows.length) % shows.length),
                  ),
                  IconButton(
                    tooltip: 'Next Channel',
                    icon: const Icon(LucideIcons.chevron_right,
                        color: Colors.white),
                    onPressed: () => setState(
                        () => _tunedShowIdx = (safeIdx + 1) % shows.length),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  MithCachedCoverImage(
                    url: current.coverUrl,
                    fallbackIcon: LucideIcons.tv,
                    accentColor: def.accentColor,
                    width: 86,
                    height: 124,
                    fallbackTitle: current.title,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          current.title,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        if (current.creator.isNotEmpty)
                          Text(
                            current.creator,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12.5,
                            ),
                          ),
                        const SizedBox(height: 8),
                        if (current.synopsis.isNotEmpty ||
                            current.notes.isNotEmpty)
                          Text(
                            current.synopsis.isNotEmpty
                                ? current.synopsis
                                : current.notes,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                            ),
                          ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          children: [
                            FilledButton.tonalIcon(
                              onPressed: () => _openItemReaderSheet(
                                context,
                                repo,
                                kRepo,
                                current,
                                def,
                                allCollections,
                                allLinks,
                              ),
                              icon: const Icon(LucideIcons.info, size: 15),
                              label: const Text('Inspect Show'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const Text(
          'Channel Guide',
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 10),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            childAspectRatio: 1.5,
          ),
          itemCount: shows.length,
          itemBuilder: (context, idx) {
            final s = shows[idx];
            final active = idx == safeIdx;
            return MithGlossyCard(
              accentBorder: active ? def.accentColor : null,
              padding: const EdgeInsets.all(10),
              onTap: () => setState(() => _tunedShowIdx = idx),
              child: Row(
                children: [
                  MithCachedCoverImage(
                    url: s.coverUrl,
                    fallbackIcon: LucideIcons.tv,
                    accentColor: def.accentColor,
                    width: 44,
                    height: 62,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'CH ${(idx + 1).toString().padLeft(2, '0')}',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w900,
                            color: def.accentColor,
                          ),
                        ),
                        Text(
                          s.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }

  Future<void> _openMoveRowSheet(
    BuildContext context,
    LibraryRepository repo,
    LibraryItem item,
    MithShelfDef def,
    List<LibraryCollection> allCollections,
    String? currentColId,
  ) async {
    final prefix = def.colPrefix;
    final candidates = allCollections
        .where((c) =>
            c.id.toLowerCase().startsWith(prefix) ||
            c.id == 'lcol_books_read' ||
            c.name.toLowerCase().startsWith(def.namePrefix.toLowerCase()) ||
            c.name.toLowerCase().contains('read'))
        .toList();
    if (candidates.isEmpty) return;

    await showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              'Move "${item.title}" to Row',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 10),
            for (final c in candidates)
              ListTile(
                leading: Icon(def.icon, color: def.accentColor),
                title: Text(
                    LibraryShelvesSpec.cleanCollectionLabel(c.name, def.namePrefix)),
                trailing: c.id == currentColId
                    ? Icon(LucideIcons.check, color: def.accentColor)
                    : null,
                onTap: () async {
                  await repo.moveItemBetweenCollections(
                    itemId: item.id,
                    fromCollectionId: currentColId,
                    toCollectionId: c.id,
                    updatedStatus: def.id == MithShelfId.book
                        ? (c.id == 'lcol_books_read'
                            ? 'completed'
                            : c.name.toLowerCase().contains('to read')
                                ? 'planned'
                                : null)
                        : null,
                  );
                  if (ctx.mounted) Navigator.pop(ctx);
                },
              ),
          ],
        ),
      ),
    );
  }

  static String _normTitleKey(String raw) => raw
      .toLowerCase()
      .replaceAll(RegExp(r'\(\d{4}\)'), '')
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
      .trim();

  static String _tasteCategoryForShelf(MithShelfId id) => switch (id) {
        MithShelfId.book => 'Book',
        MithShelfId.movie => 'Movie',
        MithShelfId.show => 'TV Show',
        MithShelfId.music => 'Music',
        MithShelfId.video => 'Video',
        MithShelfId.article => 'Article',
        MithShelfId.podcast => 'Podcast',
      };

  Future<void> _saveItemToMithNicleTaste(
    BuildContext context,
    LibraryItem item,
    MithShelfDef def,
    TasteHistoryData? existingTaste,
  ) async {
    final db = ref.read(appDatabaseProvider);
    var status = existingTaste?.preferenceStatus ?? 'favourite';
    final picked = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(existingTaste == null ? 'Link to MithNicle Tastes' : 'Update Taste Link'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(item.title, style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: const [
                  'favourite',
                  'enjoyed',
                  'currently_interested',
                  'previously_interested',
                  'explored',
                  'no_longer_interested',
                ].contains(status)
                    ? status
                    : 'favourite',
                decoration: const InputDecoration(labelText: 'Preference Status'),
                items: const [
                  DropdownMenuItem(value: 'favourite', child: Text('Favourite')),
                  DropdownMenuItem(value: 'enjoyed', child: Text('Enjoyed')),
                  DropdownMenuItem(
                      value: 'currently_interested',
                      child: Text('Currently Interested')),
                  DropdownMenuItem(
                      value: 'previously_interested',
                      child: Text('Past Interest')),
                  DropdownMenuItem(value: 'explored', child: Text('Explored')),
                  DropdownMenuItem(
                      value: 'no_longer_interested',
                      child: Text('Avoided / Not For Me')),
                ],
                onChanged: (v) => setD(() => status = v ?? 'favourite'),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, status),
              child: const Text('Save Taste'),
            ),
          ],
        ),
      ),
    );
    if (picked == null) return;
    final now = DateTime.now().toUtc();
    final cat = _tasteCategoryForShelf(def.id);
    if (existingTaste != null) {
      await (db.update(db.tasteHistory)
            ..where((t) => t.id.equals(existingTaste.id)))
          .write(TasteHistoryCompanion(
        preferenceStatus: Value(picked),
        category: Value(cat),
        updatedAt: Value(now),
      ));
    } else {
      final versions = await db.select(db.lifeVersions).get();
      final currVer = versions
              .where((v) => v.status.trim().toLowerCase() == 'current')
              .firstOrNull ??
          (versions.isNotEmpty ? versions.last : null);
      await db.into(db.tasteHistory).insert(
            TasteHistoryCompanion.insert(
              id: const Uuid().v4(),
              subject: item.title,
              category: Value(cat),
              preferenceStatus: Value(picked),
              startPeriod: Value(item.releaseYear),
              lifeVersionId: Value(currVer?.id),
              notes: Value(item.notes.isNotEmpty ? item.notes : item.creator),
              createdAt: now,
              updatedAt: Value(now),
            ),
          );
    }
    ref.read(mithDbSyncServiceProvider).triggerImmediateSync();
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Linked "${item.title}" with MithNicle Tastes!')),
      );
    }
  }

  Future<void> _openItemReaderSheet(
    BuildContext context,
    LibraryRepository repo,
    KnowledgeRepository kRepo,
    LibraryItem item,
    MithShelfDef def,
    List<LibraryCollection> allCollections,
    List<LibraryCollectionItem> allLinks, {
    String? currentRowId,
  }) async {
    final cs = Theme.of(context).colorScheme;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.72,
          minChildSize: 0.45,
          maxChildSize: 0.94,
          builder: (_, scrollCtrl) => ListView(
            controller: scrollCtrl,
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  MithCachedCoverImage(
                    url: item.coverUrl,
                    fallbackIcon: def.icon,
                    accentColor: def.accentColor,
                    width: 88,
                    height: 126,
                    borderRadius: 14,
                    fallbackTitle: item.title,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        MithGlassPill(
                          label: '${def.aisleNumber} ${def.shortLabel}',
                          color: def.accentColor,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          item.title,
                          style: const TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -0.3,
                          ),
                        ),
                        if (item.creator.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                            item.creator,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            if (item.releaseYear.isNotEmpty)
                              MithGlassPill(
                                label: item.releaseYear,
                                color: cs.primary,
                              ),
                            if ((item.personalRating ?? item.rating) != null)
                              MithGlassPill(
                                label:
                                    '★ ${item.personalRating ?? item.rating}/5',
                                color: Colors.amber.shade800,
                              ),
                            MithGlassPill(
                              label: item.status.toUpperCase(),
                              color: def.accentColor,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (item.genres.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  item.genres,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: cs.primary,
                  ),
                ),
              ],
              if (item.synopsis.isNotEmpty) ...[
                const SizedBox(height: 14),
                const Text('Synopsis',
                    style:
                        TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5)),
                const SizedBox(height: 4),
                Text(item.synopsis,
                    style: const TextStyle(fontSize: 13.5, height: 1.45)),
              ],
              if (item.notes.isNotEmpty) ...[
                const SizedBox(height: 14),
                const Text('Personal Notes & Review',
                    style:
                        TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5)),
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(item.notes,
                      style: const TextStyle(fontSize: 13.5, height: 1.45)),
                ),
              ],
              const SizedBox(height: 14),
              Builder(builder: (context) {
                List<String> decodeList(String raw) {
                  try {
                    final parsed = jsonDecode(raw);
                    if (parsed is List) {
                      return parsed.map((e) => '$e').toList();
                    }
                  } catch (_) {}
                  return <String>[];
                }

                final needles = decodeList(item.needlesJson);
                final cats = decodeList(item.categoriesJson);
                final peopleIds = decodeList(item.peopleIdsJson);
                final curRating = item.personalRating ?? item.rating ?? 0;

                return Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: cs.outlineVariant),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'My Personal Rating',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                            ),
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (var s = 1; s <= 5; s++)
                                InkWell(
                                  onTap: () async {
                                    final nextR = curRating == s ? null : s;
                                    await repo.saveItem(
                                      id: item.id,
                                      mediaType: item.mediaType,
                                      title: item.title,
                                      creator: item.creator,
                                      status: item.status,
                                      rating: nextR,
                                      personalRating: nextR,
                                      needlesJson: item.needlesJson,
                                      peopleIdsJson: item.peopleIdsJson,
                                      categoriesJson: item.categoriesJson,
                                      url: item.url,
                                      notes: item.notes,
                                      consumedDateKey: item.consumedDateKey,
                                      coverUrl: item.coverUrl,
                                      pdfUrl: item.pdfUrl,
                                      synopsis: item.synopsis,
                                      releaseYear: item.releaseYear,
                                      genres: item.genres,
                                    );
                                    ref
                                        .read(mithDbSyncServiceProvider)
                                        .scheduleSync();
                                  },
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 2, vertical: 2),
                                    child: Icon(
                                      s <= curRating
                                          ? Icons.star_rounded
                                          : Icons.star_outline_rounded,
                                      size: 22,
                                      color: s <= curRating
                                          ? Colors.amber.shade700
                                          : cs.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                      const Divider(height: 18),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Needles (${needles.length})',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                            ),
                          ),
                          TextButton.icon(
                            onPressed: () async {
                              final ctrl = TextEditingController();
                              final added = await showDialog<String>(
                                context: context,
                                builder: (dCtx) => AlertDialog(
                                  title: const Text('Add a Needle'),
                                  content: TextField(
                                    controller: ctrl,
                                    autofocus: true,
                                    maxLines: 3,
                                    decoration: const InputDecoration(
                                      hintText:
                                          'Core lesson, insight, or quote...',
                                    ),
                                  ),
                                  actions: [
                                    TextButton(
                                      onPressed: () => Navigator.pop(dCtx),
                                      child: const Text('Cancel'),
                                    ),
                                    FilledButton(
                                      onPressed: () =>
                                          Navigator.pop(dCtx, ctrl.text.trim()),
                                      child: const Text('Save Needle'),
                                    ),
                                  ],
                                ),
                              );
                              ctrl.dispose();
                              if (added != null && added.isNotEmpty) {
                                final next = [...needles, added];
                                await repo.saveItem(
                                  id: item.id,
                                  mediaType: item.mediaType,
                                  title: item.title,
                                  creator: item.creator,
                                  status: item.status,
                                  rating: item.rating,
                                  personalRating: item.personalRating,
                                  needlesJson: jsonEncode(next),
                                  peopleIdsJson: item.peopleIdsJson,
                                  categoriesJson: item.categoriesJson,
                                  url: item.url,
                                  notes: item.notes,
                                  consumedDateKey: item.consumedDateKey,
                                  coverUrl: item.coverUrl,
                                  pdfUrl: item.pdfUrl,
                                  synopsis: item.synopsis,
                                  releaseYear: item.releaseYear,
                                  genres: item.genres,
                                );
                                ref
                                    .read(mithDbSyncServiceProvider)
                                    .scheduleSync();
                              }
                            },
                            icon: const Icon(LucideIcons.plus, size: 14),
                            label: const Text('Add Needle'),
                          ),
                        ],
                      ),
                      for (var idx = 0; idx < needles.length; idx++)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '#${idx + 1} ',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12,
                                  color: cs.primary,
                                ),
                              ),
                              Expanded(
                                child: Text(
                                  needles[idx],
                                  style: const TextStyle(fontSize: 12.5),
                                ),
                              ),
                              InkWell(
                                onTap: () async {
                                  final next = [...needles]..removeAt(idx);
                                  await repo.saveItem(
                                    id: item.id,
                                    mediaType: item.mediaType,
                                    title: item.title,
                                    creator: item.creator,
                                    status: item.status,
                                    rating: item.rating,
                                    personalRating: item.personalRating,
                                    needlesJson: jsonEncode(next),
                                    peopleIdsJson: item.peopleIdsJson,
                                    categoriesJson: item.categoriesJson,
                                    url: item.url,
                                    notes: item.notes,
                                    consumedDateKey: item.consumedDateKey,
                                    coverUrl: item.coverUrl,
                                    pdfUrl: item.pdfUrl,
                                    synopsis: item.synopsis,
                                    releaseYear: item.releaseYear,
                                    genres: item.genres,
                                  );
                                  ref
                                      .read(mithDbSyncServiceProvider)
                                      .scheduleSync();
                                },
                                child: Icon(LucideIcons.x,
                                    size: 14, color: cs.onSurfaceVariant),
                              ),
                            ],
                          ),
                        ),
                      const Divider(height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Categories (${cats.length}) & People (${peopleIds.length})',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              TextButton(
                                onPressed: () async {
                                  final ctrl = TextEditingController();
                                  final added = await showDialog<String>(
                                    context: context,
                                    builder: (dCtx) => AlertDialog(
                                      title: const Text('Add Category'),
                                      content: TextField(
                                        controller: ctrl,
                                        autofocus: true,
                                        decoration: const InputDecoration(
                                          hintText: 'e.g. Philosophy, Career',
                                        ),
                                      ),
                                      actions: [
                                        TextButton(
                                          onPressed: () => Navigator.pop(dCtx),
                                          child: const Text('Cancel'),
                                        ),
                                        FilledButton(
                                          onPressed: () => Navigator.pop(
                                              dCtx, ctrl.text.trim()),
                                          child: const Text('Add'),
                                        ),
                                      ],
                                    ),
                                  );
                                  ctrl.dispose();
                                  if (added != null &&
                                      added.isNotEmpty &&
                                      !cats.contains(added)) {
                                    await repo.saveItem(
                                      id: item.id,
                                      mediaType: item.mediaType,
                                      title: item.title,
                                      creator: item.creator,
                                      status: item.status,
                                      rating: item.rating,
                                      personalRating: item.personalRating,
                                      needlesJson: item.needlesJson,
                                      peopleIdsJson: item.peopleIdsJson,
                                      categoriesJson:
                                          jsonEncode([...cats, added]),
                                      url: item.url,
                                      notes: item.notes,
                                      consumedDateKey: item.consumedDateKey,
                                      coverUrl: item.coverUrl,
                                      pdfUrl: item.pdfUrl,
                                      synopsis: item.synopsis,
                                      releaseYear: item.releaseYear,
                                      genres: item.genres,
                                    );
                                    ref
                                        .read(mithDbSyncServiceProvider)
                                        .scheduleSync();
                                  }
                                },
                                child: const Text('+ Category'),
                              ),
                              TextButton(
                                onPressed: () async {
                                  final db = ref.read(appDatabaseProvider);
                                  final contacts =
                                      await db.select(db.contacts).get();
                                  if (!context.mounted) return;
                                  final selected = Set<String>.from(peopleIds);
                                  await showDialog(
                                    context: context,
                                    builder: (dCtx) => StatefulBuilder(
                                      builder: (dCtx, setD) => AlertDialog(
                                        title: const Text('Important People'),
                                        content: SizedBox(
                                          width: 300,
                                          height: 320,
                                          child: ListView(
                                            children: [
                                              for (final c in contacts)
                                                CheckboxListTile(
                                                  dense: true,
                                                  value:
                                                      selected.contains(c.id),
                                                  title: Text(c.fullName),
                                                  onChanged: (v) {
                                                    setD(() {
                                                      if (v == true) {
                                                        selected.add(c.id);
                                                      } else {
                                                        selected.remove(c.id);
                                                      }
                                                    });
                                                  },
                                                ),
                                            ],
                                          ),
                                        ),
                                        actions: [
                                          TextButton(
                                            onPressed: () =>
                                                Navigator.pop(dCtx),
                                            child: const Text('Cancel'),
                                          ),
                                          FilledButton(
                                            onPressed: () async {
                                              await repo.saveItem(
                                                id: item.id,
                                                mediaType: item.mediaType,
                                                title: item.title,
                                                creator: item.creator,
                                                status: item.status,
                                                rating: item.rating,
                                                personalRating:
                                                    item.personalRating,
                                                needlesJson: item.needlesJson,
                                                peopleIdsJson: jsonEncode(
                                                    selected.toList()),
                                                categoriesJson:
                                                    item.categoriesJson,
                                                url: item.url,
                                                notes: item.notes,
                                                consumedDateKey:
                                                    item.consumedDateKey,
                                                coverUrl: item.coverUrl,
                                                pdfUrl: item.pdfUrl,
                                                synopsis: item.synopsis,
                                                releaseYear: item.releaseYear,
                                                genres: item.genres,
                                              );
                                              ref
                                                  .read(
                                                      mithDbSyncServiceProvider)
                                                  .scheduleSync();
                                              if (dCtx.mounted) {
                                                Navigator.pop(dCtx);
                                              }
                                            },
                                            child: const Text('Save'),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                                child: const Text('+ Person'),
                              ),
                            ],
                          ),
                        ],
                      ),
                      if (cats.isNotEmpty)
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final c in cats)
                              MithGlassPill(label: c, color: Colors.teal),
                          ],
                        ),
                    ],
                  ),
                );
              }),
              const SizedBox(height: 16),
              StreamBuilder<List<TasteHistoryData>>(
                stream: ref.read(appDatabaseProvider).select(ref.read(appDatabaseProvider).tasteHistory).watch(),
                builder: (_, tSnap) {
                  final tastes = tSnap.data ?? const <TasteHistoryData>[];
                  final targetKey = _normTitleKey(item.title);
                  final matchedTaste = tastes
                      .where((t) => _normTitleKey(t.subject) == targetKey)
                      .firstOrNull;
                  return Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (item.pdfUrl.trim().isNotEmpty)
                        FilledButton.icon(
                          onPressed: () => _openUrl(item.pdfUrl),
                          icon: const Icon(LucideIcons.file_text, size: 16),
                          label: const Text('Read PDF'),
                        ),
                      if (item.url.trim().isNotEmpty)
                        FilledButton.tonalIcon(
                          onPressed: () => _openUrl(item.url),
                          icon: const Icon(LucideIcons.external_link, size: 16),
                          label: const Text('Open Link'),
                        ),
                      FilledButton.tonalIcon(
                        onPressed: () => _saveItemToMithNicleTaste(
                            context, item, def, matchedTaste),
                        icon: Icon(
                          matchedTaste != null
                              ? LucideIcons.star
                              : LucideIcons.sparkles,
                          size: 16,
                        ),
                        label: Text(
                          matchedTaste != null
                              ? 'Taste: ${matchedTaste.preferenceStatus}'
                              : '+ Link to MithNicle Taste',
                        ),
                      ),
                      OutlinedButton.icon(
                        onPressed: () async {
                          final noteId = await kRepo.saveNote(
                            title: item.title,
                            contentMarkdown: [
                              if (item.creator.isNotEmpty)
                                '**By:** ${item.creator}',
                              if (item.synopsis.isNotEmpty) item.synopsis,
                              if (item.notes.isNotEmpty) item.notes,
                            ].join('\n\n'),
                            topicName: def.id == MithShelfId.book
                                ? 'Philosophy'
                                : 'Technology',
                            externalUrl: item.url.isNotEmpty
                                ? item.url
                                : item.pdfUrl,
                          );
                          await kRepo.addSourceLink(
                            libraryItemId: item.id,
                            knowledgeNoteId: noteId,
                            sourceType: item.mediaType,
                            contextNote: 'Linked from ${def.label}',
                          );
                          if (ctx.mounted) {
                            ScaffoldMessenger.of(ctx).showSnackBar(
                              const SnackBar(
                                  content:
                                      Text('Saved as a Page in Knowledge!')),
                            );
                          }
                        },
                        icon: const Icon(LucideIcons.book_open_text, size: 16),
                        label: const Text('+ Add to Knowledge'),
                      ),
                      if (def.id == MithShelfId.book)
                        OutlinedButton.icon(
                          onPressed: () async {
                            Navigator.pop(ctx);
                            await _openMoveRowSheet(
                              context,
                              repo,
                              item,
                              def,
                              allCollections,
                              currentRowId,
                            );
                          },
                          icon: const Icon(LucideIcons.arrow_left_right,
                              size: 16),
                          label: const Text('Move Row'),
                        ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  TextButton.icon(
                    onPressed: () async {
                      await repo.deleteItem(item.id);
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                    icon: Icon(LucideIcons.trash, color: cs.error, size: 16),
                    label: Text('Delete', style: TextStyle(color: cs.error)),
                  ),
                  const Spacer(),
                  FilledButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _openItemEditor(context, repo,
                          initialShelf: def.id, existing: item);
                    },
                    icon: const Icon(LucideIcons.pencil, size: 16),
                    label: const Text('Edit Details'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openItemEditor(
    BuildContext context,
    LibraryRepository repo, {
    required MithShelfId initialShelf,
    String? initialCollectionId,
    LibraryItem? existing,
  }) async {
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final creatorCtrl = TextEditingController(text: existing?.creator ?? '');
    final urlCtrl = TextEditingController(text: existing?.url ?? '');
    final coverCtrl = TextEditingController(text: existing?.coverUrl ?? '');
    final pdfCtrl = TextEditingController(text: existing?.pdfUrl ?? '');
    final yearCtrl = TextEditingController(text: existing?.releaseYear ?? '');
    final genresCtrl = TextEditingController(text: existing?.genres ?? '');
    final synopsisCtrl = TextEditingController(text: existing?.synopsis ?? '');
    final notesCtrl = TextEditingController(text: existing?.notes ?? '');
    var status = existing?.status ?? 'planned';
    var rating = existing?.personalRating ?? existing?.rating;
    var mediaType = existing?.mediaType ??
        LibraryShelvesSpec.mediaTypeForShelf(initialShelf);

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 12,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  existing == null ? 'Add to Shelf' : 'Edit Library Item',
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(labelText: 'Title'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: creatorCtrl,
                  decoration: const InputDecoration(
                      labelText: 'Author / Director / Channel / Artist'),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: status,
                        decoration: const InputDecoration(labelText: 'Status'),
                        items: const [
                          DropdownMenuItem(
                              value: 'planned', child: Text('Planned / To Do')),
                          DropdownMenuItem(
                              value: 'consuming',
                              child: Text('In Progress / Watching')),
                          DropdownMenuItem(
                              value: 'completed', child: Text('Completed')),
                          DropdownMenuItem(
                              value: 'dropped', child: Text('Dropped')),
                        ],
                        onChanged: (v) {
                          if (v != null) setSheet(() => status = v);
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<int?>(
                        value: (rating != null && rating! >= 1 && rating! <= 5)
                            ? rating
                            : null,
                        decoration: const InputDecoration(
                            labelText: 'My Rating (1–5 ★)'),
                        items: [
                          const DropdownMenuItem(
                              value: null, child: Text('Unrated')),
                          for (var r = 5; r >= 1; r--)
                            DropdownMenuItem(value: r, child: Text('★ $r/5')),
                        ],
                        onChanged: (v) => setSheet(() => rating = v),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: yearCtrl,
                        decoration:
                            const InputDecoration(labelText: 'Release Year'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: genresCtrl,
                        decoration: const InputDecoration(labelText: 'Genres'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: urlCtrl,
                  decoration: const InputDecoration(
                      labelText: 'Source / Stream URL (optional)'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: coverCtrl,
                  decoration: const InputDecoration(
                      labelText: 'Cover / Poster Image URL (optional)'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: pdfCtrl,
                  decoration: const InputDecoration(
                      labelText: 'Book PDF URL (optional)'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: synopsisCtrl,
                  minLines: 2,
                  maxLines: 3,
                  decoration:
                      const InputDecoration(labelText: 'Synopsis (optional)'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: notesCtrl,
                  minLines: 2,
                  maxLines: 4,
                  decoration:
                      const InputDecoration(labelText: 'Personal Notes'),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () async {
                    if (titleCtrl.text.trim().isEmpty) return;
                    final savedId = await repo.saveItem(
                      id: existing?.id,
                      mediaType: mediaType,
                      title: titleCtrl.text,
                      creator: creatorCtrl.text,
                      status: status,
                      rating: rating,
                      personalRating: rating,
                      needlesJson: existing?.needlesJson,
                      peopleIdsJson: existing?.peopleIdsJson,
                      categoriesJson: existing?.categoriesJson,
                      url: urlCtrl.text,
                      notes: notesCtrl.text,
                      coverUrl: coverCtrl.text,
                      pdfUrl: pdfCtrl.text,
                      synopsis: synopsisCtrl.text,
                      releaseYear: yearCtrl.text,
                      genres: genresCtrl.text,
                    );
                    if (existing == null && initialCollectionId != null) {
                      await repo.addItemToCollection(
                          initialCollectionId, savedId);
                    }
                    ref.read(mithDbSyncServiceProvider).scheduleSync();
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                  child: const Text('Save to Library'),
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
    coverCtrl.dispose();
    pdfCtrl.dispose();
    yearCtrl.dispose();
    genresCtrl.dispose();
    synopsisCtrl.dispose();
    notesCtrl.dispose();
  }

  Future<void> _openCreateRowDialog(
    BuildContext context,
    LibraryRepository repo,
    MithShelfDef def,
  ) async {
    final nameCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('New Row in ${def.shortLabel}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              autofocus: true,
              decoration:
                  const InputDecoration(labelText: 'Row / List Name'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: descCtrl,
              decoration:
                  const InputDecoration(labelText: 'Description (optional)'),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              final raw = nameCtrl.text.trim();
              if (raw.isEmpty) return;
              final formatted = raw.toLowerCase().startsWith(
                      def.namePrefix.toLowerCase())
                  ? raw
                  : '${def.namePrefix} $raw';
              await repo.createCollection(
                name: formatted,
                description: descCtrl.text,
                colorHex: CategoryIconsHex.fromColor(def.accentColor),
              );
              ref.read(mithDbSyncServiceProvider).scheduleSync();
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Create Row'),
          ),
        ],
      ),
    );
    nameCtrl.dispose();
    descCtrl.dispose();
  }
}

class CategoryIconsHex {
  static String fromColor(Color c) {
    final rgb =
        (c.toARGB32() & 0x00FFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase();
    return '#$rgb';
  }
}
