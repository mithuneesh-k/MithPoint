import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/providers/module_providers.dart';
import '../../../core/widgets/empty_state.dart';
import '../data/people_repository.dart';
import '../data/vcf_parser.dart';
import 'contact_form_sheet.dart';
import 'contact_profile_screen.dart';

class PeopleScreen extends ConsumerStatefulWidget {
  const PeopleScreen({super.key});

  @override
  ConsumerState<PeopleScreen> createState() => _PeopleScreenState();
}

class _PeopleScreenState extends ConsumerState<PeopleScreen> {
  String _search = '';
  String? _selectedTagId;
  String _relationFilter = 'all'; // all, met_recently, need_to_meet
  bool _syncingGoogle = false;
  bool _selectionMode = false;
  final Set<String> _selectedIds = {};
  int _mergeSuggestionCount = 0;

  @override
  void initState() {
    super.initState();
    Future.microtask(_runQuietDedupeAndCount);
  }

  Future<void> _runQuietDedupeAndCount() async {
    try {
      final repo = ref.read(peopleRepositoryProvider);
      final syncSvc = ref.read(mithDbSyncServiceProvider);
      await repo.autoMergeExactLocalDuplicates(syncSvc);
      final pairs = await repo.findLocalDuplicatePairs();
      final sugCount = pairs.where((p) => p['confident'] != true).length;
      if (mounted && sugCount != _mergeSuggestionCount) {
        setState(() => _mergeSuggestionCount = sugCount);
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(peopleRepositoryProvider);
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(_selectionMode
            ? '${_selectedIds.length} selected'
            : 'People'),
        leading: _selectionMode
            ? IconButton(
                icon: const Icon(LucideIcons.x),
                onPressed: () => setState(() {
                  _selectionMode = false;
                  _selectedIds.clear();
                }),
              )
            : null,
        actions: [
          if (_selectionMode)
            IconButton(
              tooltip: 'Delete Selected',
              icon: Icon(LucideIcons.trash, color: cs.error),
              onPressed: _selectedIds.isEmpty
                  ? null
                  : () async {
                      await repo.deleteContactsBatch(_selectedIds.toList());
                      if (mounted) {
                        setState(() {
                          _selectionMode = false;
                          _selectedIds.clear();
                        });
                      }
                    },
            )
          else if (_syncingGoogle)
            const Padding(
              padding: EdgeInsets.all(14),
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else
            PopupMenuButton<String>(
              onSelected: (v) async {
                if (v == 'vcf') {
                  await _importVcf(context, repo);
                } else if (v == 'google_sync') {
                  setState(() => _syncingGoogle = true);
                  final msg = await repo.syncGoogleContacts();
                  await _runQuietDedupeAndCount();
                  if (mounted) {
                    setState(() => _syncingGoogle = false);
                    ScaffoldMessenger.of(context)
                        .showSnackBar(SnackBar(content: Text(msg)));
                  }
                } else if (v == 'google_disconnect') {
                  await repo.disconnectGoogleContacts();
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                            'Disconnected Google Contacts. Local records preserved.'),
                      ),
                    );
                  }
                } else if (v == 'tags') {
                  _manageTagsSheet(context, repo);
                } else if (v == 'dedupe') {
                  await _openMergeDuplicatesSheet(context, repo);
                } else if (v == 'select') {
                  setState(() {
                    _selectionMode = true;
                    _selectedIds.clear();
                  });
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(
                    value: 'vcf', child: Text('Import VCF / vCard')),
                PopupMenuItem(
                    value: 'google_sync', child: Text('Sync Google Contacts')),
                PopupMenuItem(
                    value: 'google_disconnect',
                    child: Text('Disconnect Google Contacts')),
                PopupMenuItem(value: 'tags', child: Text('Manage Tags')),
                PopupMenuItem(
                    value: 'dedupe', child: Text('Merge Duplicate Contacts')),
                PopupMenuItem(value: 'select', child: Text('Select & Delete')),
              ],
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          builder: (_) => const ContactFormSheet(),
        ),
        icon: const Icon(LucideIcons.user_plus),
        label: const Text('Add Person'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'Search people, phones, emails, tags...',
                prefixIcon: Icon(LucideIcons.search),
              ),
              onChanged: (v) => setState(() => _search = v),
            ),
          ),
          StreamBuilder<List<ContactTag>>(
            stream: repo.watchAllTags(),
            builder: (context, tagSnap) {
              final tags = tagSnap.data ?? const [];
              if (tags.isEmpty) return const SizedBox.shrink();
              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: FilterChip(
                        label: const Text('All'),
                        selected: _selectedTagId == null,
                        onSelected: (_) =>
                            setState(() => _selectedTagId = null),
                      ),
                    ),
                    for (final t in tags)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: FilterChip(
                          label: Text('#${t.name}'),
                          selected: _selectedTagId == t.id,
                          onSelected: (_) => setState(() =>
                              _selectedTagId =
                                  _selectedTagId == t.id ? null : t.id),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
          Expanded(
            child: StreamBuilder<List<Contact>>(
              stream: repo.watchContacts(
                  search: _search, tagId: _selectedTagId),
              builder: (context, snap) {
                final contacts = snap.data ?? const [];
                if (contacts.isEmpty) {
                  return EmptyState(
                    icon: LucideIcons.users,
                    title: 'No contacts yet',
                    subtitle:
                        'Add people manually, import a .vcf file, or sync Google Contacts.',
                  );
                }

                final metRecentlyList = contacts.where((c) =>
                    c.lastContacted != null &&
                    DateTime.now()
                            .toUtc()
                            .difference(c.lastContacted!)
                            .inDays <=
                        14).toList();
                final needToMeetList = contacts
                    .where((c) =>
                        c.relationshipStrength == '5' ||
                        c.relationshipStrength == '4' ||
                        c.relationshipStrength.toLowerCase() == 'strong')
                    .where((c) =>
                        c.lastContacted == null ||
                        DateTime.now()
                                .toUtc()
                                .difference(c.lastContacted!)
                                .inDays >
                            30)
                    .toList();

                final visibleContacts = switch (_relationFilter) {
                  'met_recently' => metRecentlyList,
                  'need_to_meet' => needToMeetList,
                  _ => contacts,
                };

                return Column(
                  children: [
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
                      child: Row(
                        children: [
                          ChoiceChip(
                            label: Text('All (${contacts.length})'),
                            selected: _relationFilter == 'all',
                            visualDensity: VisualDensity.compact,
                            onSelected: (_) =>
                                setState(() => _relationFilter = 'all'),
                          ),
                          const SizedBox(width: 6),
                          ChoiceChip(
                            avatar: const Icon(LucideIcons.circle_check,
                                size: 15, color: Color(0xFF16A36A)),
                            label: Text('Met Recently (${metRecentlyList.length})'),
                            selected: _relationFilter == 'met_recently',
                            visualDensity: VisualDensity.compact,
                            onSelected: (_) => setState(() => _relationFilter =
                                _relationFilter == 'met_recently'
                                    ? 'all'
                                    : 'met_recently'),
                          ),
                          const SizedBox(width: 6),
                          ChoiceChip(
                            avatar: const Icon(LucideIcons.clock,
                                size: 15, color: Color(0xFFEF6C00)),
                            label: Text('Need to Meet (${needToMeetList.length})'),
                            selected: _relationFilter == 'need_to_meet',
                            visualDensity: VisualDensity.compact,
                            onSelected: (_) => setState(() => _relationFilter =
                                _relationFilter == 'need_to_meet'
                                    ? 'all'
                                    : 'need_to_meet'),
                          ),
                        ],
                      ),
                    ),
                    if (_mergeSuggestionCount > 0)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                        child: Card(
                          color: cs.primaryContainer.withValues(alpha: 0.45),
                          child: ListTile(
                            dense: true,
                            leading: Icon(LucideIcons.git_merge,
                                color: cs.primary, size: 19),
                            title: Text(
                              '$_mergeSuggestionCount duplicate suggestion${_mergeSuggestionCount == 1 ? '' : 's'}',
                              style: const TextStyle(
                                  fontWeight: FontWeight.w800, fontSize: 13),
                            ),
                            subtitle: const Text(
                              'Review similar contacts to merge cleanly',
                              style: TextStyle(fontSize: 11.5),
                            ),
                            trailing: FilledButton.tonal(
                              onPressed: () async {
                                await _openMergeDuplicatesSheet(context, repo);
                                await _runQuietDedupeAndCount();
                              },
                              child: const Text('Review'),
                            ),
                          ),
                        ),
                      ),
                    Expanded(
                      child: ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                        itemCount: visibleContacts.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (context, idx) {
                          final c = visibleContacts[idx];
                    final phones =
                        PeopleRepository.decodeStringList(c.phonesJson);
                    final emails =
                        PeopleRepository.decodeStringList(c.emailsJson);
                    final sub = [
                      if (c.relationshipCategory.isNotEmpty)
                        c.relationshipCategory,
                      if (c.organisation.isNotEmpty) c.organisation,
                      if (phones.isNotEmpty) phones.first,
                      if (phones.isEmpty && emails.isNotEmpty) emails.first,
                    ].join(' • ');
                    final isChecked = _selectedIds.contains(c.id);

                    return Card(
                      child: ListTile(
                        onLongPress: () => setState(() {
                          _selectionMode = true;
                          _selectedIds.add(c.id);
                        }),
                        onTap: () {
                          if (_selectionMode) {
                            setState(() {
                              if (isChecked) {
                                _selectedIds.remove(c.id);
                              } else {
                                _selectedIds.add(c.id);
                              }
                            });
                            return;
                          }
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) =>
                                  ContactProfileScreen(contactId: c.id),
                            ),
                          );
                        },
                        leading: _selectionMode
                            ? Checkbox(
                                value: isChecked,
                                onChanged: (v) => setState(() {
                                  if (v == true) {
                                    _selectedIds.add(c.id);
                                  } else {
                                    _selectedIds.remove(c.id);
                                  }
                                }),
                              )
                            : CircleAvatar(
                          backgroundImage: c.photoPath != null &&
                                  File(c.photoPath!).existsSync()
                              ? FileImage(File(c.photoPath!))
                              : null,
                          child: c.photoPath == null
                              ? Text(c.fullName[0].toUpperCase())
                              : null,
                        ),
                        title: Text(c.fullName,
                            style:
                                const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: sub.isEmpty
                            ? null
                            : Text(
                                sub,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                        trailing: c.relationshipStrength.trim().isNotEmpty
                            ? Text(
                                c.relationshipStrength,
                                style: TextStyle(
                                    fontSize: 11, color: cs.onSurfaceVariant),
                              )
                            : null,
                      ),
                    );
                        },
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _importVcf(BuildContext context, PeopleRepository repo) async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['vcf', 'vcard'],
    );
    if (picked == null || picked.files.single.path == null) return;
    final raw = await File(picked.files.single.path!).readAsString();
    final parsed = VcfParser.parse(raw);
    if (parsed.isEmpty) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No valid contacts found in VCF file.')),
        );
      }
      return;
    }

    final preview = await repo.buildVcfPreview(parsed);
    if (!context.mounted) return;

    var vcfQuery = '';
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) {
          final q = vcfQuery.trim().toLowerCase();
          final filteredPreview = q.isEmpty
              ? preview
              : preview
                  .where((item) =>
                      item.parsed.fullName.toLowerCase().contains(q) ||
                      item.parsed.tags.any((t) => t.toLowerCase().contains(q)))
                  .toList();
          return SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.78,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'VCF Import Preview (${preview.length} contacts)',
                    style: Theme.of(ctx)
                        .textTheme
                        .titleLarge
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    decoration: const InputDecoration(
                      hintText: 'Search contacts in VCF...',
                      prefixIcon: Icon(LucideIcons.search, size: 18),
                      isDense: true,
                    ),
                    onChanged: (v) => setState(() => vcfQuery = v),
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: ListView.separated(
                      itemCount: filteredPreview.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 6),
                      itemBuilder: (ctx, i) {
                        final item = filteredPreview[i];
                      final dup = item.existingDuplicate;
                      return Card(
                        child: ListTile(
                          title: Text(item.parsed.fullName,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600)),
                          subtitle: Text(
                            dup != null
                                ? 'Possible duplicate of ${dup.fullName}'
                                : [
                                    ...item.parsed.phones,
                                    ...item.parsed.emails,
                                    ...item.parsed.tags.map((t) => '#$t'),
                                  ].join(' • '),
                          ),
                          trailing: dup != null
                              ? DropdownButton<DuplicateResolution>(
                                  value: item.resolution,
                                  underline: const SizedBox.shrink(),
                                  items: const [
                                    DropdownMenuItem(
                                        value: DuplicateResolution.skip,
                                        child: Text('Skip')),
                                    DropdownMenuItem(
                                        value: DuplicateResolution.merge,
                                        child: Text('Merge')),
                                    DropdownMenuItem(
                                        value: DuplicateResolution.importAsNew,
                                        child: Text('Import New')),
                                  ],
                                  onChanged: (v) {
                                    if (v != null) {
                                      setState(() => item.resolution = v);
                                    }
                                  },
                                )
                              : const Icon(LucideIcons.circle_check),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 10),
                FilledButton(
                  onPressed: () async {
                    final count = await repo.applyVcfImport(preview);
                    if (ctx.mounted) {
                      Navigator.pop(ctx);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Imported/merged $count contacts')),
                      );
                    }
                  },
                  child: const Text('Confirm Import'),
                ),
              ],
            ),
          ),
        );
        },
      ),
    );
  }

  void _manageTagsSheet(BuildContext context, PeopleRepository repo) {
    var tagQuery = '';
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => Padding(
          padding: const EdgeInsets.all(20),
          child: StreamBuilder<List<ContactTag>>(
            stream: repo.watchAllTags(),
            builder: (ctx, snap) {
              final rawTags = snap.data ?? const [];
              final q = tagQuery.trim().toLowerCase();
              final tags = q.isEmpty
                  ? rawTags
                  : rawTags
                      .where((t) => t.name.toLowerCase().contains(q))
                      .toList();
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Contact Tags',
                      style: Theme.of(ctx)
                          .textTheme
                          .titleLarge
                          ?.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  TextField(
                    decoration: const InputDecoration(
                      hintText: 'Search tags...',
                      prefixIcon: Icon(LucideIcons.search, size: 18),
                      isDense: true,
                    ),
                    onChanged: (v) => setState(() => tagQuery = v),
                  ),
                  const SizedBox(height: 10),
                  if (tags.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Text('No tags found.'),
                    )
                  else
                    Flexible(
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: tags.length,
                        itemBuilder: (ctx, i) {
                          final t = tags[i];
                        return ListTile(
                          title: Text('#${t.name}'),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon:
                                    const Icon(LucideIcons.pencil, size: 18),
                                onPressed: () async {
                                  final c =
                                      TextEditingController(text: t.name);
                                  await showDialog(
                                    context: ctx,
                                    builder: (d) => AlertDialog(
                                      title: const Text('Rename Tag'),
                                      content: TextField(controller: c),
                                      actions: [
                                        TextButton(
                                            onPressed: () => Navigator.pop(d),
                                            child: const Text('Cancel')),
                                        FilledButton(
                                          onPressed: () async {
                                            if (c.text.trim().isNotEmpty) {
                                              await repo.renameTag(
                                                  t.id, c.text);
                                            }
                                            if (d.mounted) Navigator.pop(d);
                                          },
                                          child: const Text('Save'),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                              IconButton(
                                icon:
                                    const Icon(LucideIcons.trash, size: 18),
                                onPressed: () => repo.deleteTag(t.id),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
              ],
            );
          },
        ),
      ),
      ),
    );
  }

  Future<void> _openMergeDuplicatesSheet(
    BuildContext context,
    PeopleRepository repo,
  ) async {
    final syncSvc = ref.read(mithDbSyncServiceProvider);
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );
    Map<String, dynamic> report;
    try {
      report = await repo.fetchDuplicatesReport(syncSvc);
    } finally {
      if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
    }
    if (!context.mounted) return;

    var confident =
        List<Map<String, dynamic>>.from(report['confident_pairs'] ?? const []);
    var uncertain =
        List<Map<String, dynamic>>.from(report['uncertain_pairs'] ?? const []);
    var mergingAll = false;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          final cs = Theme.of(ctx).colorScheme;
          return SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.78,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(LucideIcons.git_merge, color: cs.primary),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Merge Duplicate Contacts',
                          style: TextStyle(
                              fontSize: 18, fontWeight: FontWeight.w800),
                        ),
                      ),
                      if (confident.isNotEmpty)
                        FilledButton.tonalIcon(
                          onPressed: mergingAll
                              ? null
                              : () async {
                                  setSheet(() => mergingAll = true);
                                  final n = await repo
                                      .runAutoDedupeObsidianContacts(syncSvc);
                                  final fresh =
                                      await repo.fetchDuplicatesReport(syncSvc);
                                  if (ctx.mounted) {
                                    setSheet(() {
                                      mergingAll = false;
                                      confident =
                                          List<Map<String, dynamic>>.from(
                                              fresh['confident_pairs'] ??
                                                  const []);
                                      uncertain =
                                          List<Map<String, dynamic>>.from(
                                              fresh['uncertain_pairs'] ??
                                                  const []);
                                    });
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                          content: Text(
                                              'Merged $n confident duplicates into MithDB')),
                                    );
                                  }
                                },
                          icon: const Icon(LucideIcons.sparkles, size: 15),
                          label: Text('Auto-Merge (${confident.length})'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Combines duplicate MithDB entries into one profile while preserving all notes, tags, finances, and relationships.',
                    style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: (confident.isEmpty && uncertain.isEmpty)
                        ? const Center(
                            child: Text(
                              'No duplicate contacts found in MithDB.',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                          )
                        : ListView(
                            children: [
                              if (confident.isNotEmpty) ...[
                                Text(
                                  'Exact Phone / Email / Name Matches (${confident.length})',
                                  style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w800,
                                      color: cs.primary),
                                ),
                                const SizedBox(height: 6),
                                for (final p in confident)
                                  Card(
                                    child: ListTile(
                                      title: Text(
                                        '${p['source_name']} → ${p['target_name']}',
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w700),
                                      ),
                                      subtitle: Text('Match: ${p['reason']}'),
                                      trailing: FilledButton(
                                        onPressed: () async {
                                          await repo.mergeContactsEverywhere(
                                            syncSvc,
                                            '${p['source_id']}',
                                            '${p['target_id']}',
                                          );
                                          setSheet(() => confident.remove(p));
                                        },
                                        child: const Text('Merge'),
                                      ),
                                    ),
                                  ),
                                const SizedBox(height: 10),
                              ],
                              if (uncertain.isNotEmpty) ...[
                                const Text(
                                  'Possible Name / Nickname Matches (Review Side-by-Side)',
                                  style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFFD97706)),
                                ),
                                const SizedBox(height: 6),
                                for (final p in uncertain)
                                  Card(
                                    child: Padding(
                                      padding: const EdgeInsets.all(12),
                                      child: Row(
                                        children: [
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  '${p['source_name']}',
                                                  style: const TextStyle(
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      fontSize: 13),
                                                ),
                                                if ('${p['source_notes'] ?? ''}'
                                                    .isNotEmpty)
                                                  Text(
                                                    '${p['source_notes']}',
                                                    maxLines: 2,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                        fontSize: 11,
                                                        color:
                                                            cs.onSurfaceVariant),
                                                  ),
                                              ],
                                            ),
                                          ),
                                          const Padding(
                                            padding: EdgeInsets.symmetric(
                                                horizontal: 6),
                                            child: Icon(LucideIcons.arrow_right,
                                                size: 16),
                                          ),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  '${p['target_name']}',
                                                  style: TextStyle(
                                                      fontWeight:
                                                          FontWeight.w800,
                                                      fontSize: 13,
                                                      color: cs.primary),
                                                ),
                                                Text(
                                                  '${p['reason']}',
                                                  style: TextStyle(
                                                      fontSize: 11,
                                                      color:
                                                          cs.onSurfaceVariant),
                                                ),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          IconButton(
                                            tooltip: 'Dismiss suggestion',
                                            icon: const Icon(LucideIcons.x,
                                                size: 16),
                                            onPressed: () async {
                                              await ref
                                                  .read(
                                                      preferencesServiceProvider)
                                                  .dismissContactMergePair(
                                                    '${p['source_id']}',
                                                    '${p['target_id']}',
                                                  );
                                              setSheet(
                                                  () => uncertain.remove(p));
                                            },
                                          ),
                                          FilledButton.tonal(
                                            onPressed: () async {
                                              await repo
                                                  .mergeContactsEverywhere(
                                                syncSvc,
                                                '${p['source_id']}',
                                                '${p['target_id']}',
                                              );
                                              setSheet(
                                                  () => uncertain.remove(p));
                                            },
                                            child: const Text('Merge'),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                              ],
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
}

class _OverviewStat extends StatelessWidget {
  const _OverviewStat({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}
