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
  final Set<String> _bondFilters = {};
  String? _locationFilter;
  bool _bondView = false;
  String _relationFilter = 'all'; // all, met_recently, need_to_meet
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
          else
            PopupMenuButton<String>(
              onSelected: (v) async {
                if (v == 'vcf') {
                  await _importVcf(context, repo);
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
                PopupMenuItem(value: 'tags', child: Text('Manage Labels')),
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
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    decoration: const InputDecoration(
                      hintText: 'Search any attribute, phone, place, tag...',
                      prefixIcon: Icon(LucideIcons.search),
                    ),
                    onChanged: (v) => setState(() => _search = v),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  tooltip: 'Filter People',
                  icon: Badge(
                    isLabelVisible: _selectedTagId != null ||
                        _bondFilters.isNotEmpty ||
                        _locationFilter != null,
                    child: const Icon(LucideIcons.sliders_horizontal, size: 19),
                  ),
                  onPressed: () => _openFilterSheet(context, repo),
                ),
                const SizedBox(width: 6),
                IconButton.filledTonal(
                  tooltip: _bondView ? 'List View' : 'By Bond View',
                  style: _bondView
                      ? IconButton.styleFrom(
                          backgroundColor: cs.primary,
                          foregroundColor: cs.onPrimary,
                        )
                      : null,
                  icon: const Icon(LucideIcons.layers, size: 19),
                  onPressed: () => setState(() => _bondView = !_bondView),
                ),
              ],
            ),
          ),
          if (_selectionMode && _selectedIds.isNotEmpty)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
              child: Row(
                children: [
                  const Text(
                    'Assign Bond: ',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                  for (final lvl in ['level_5', 'level_4', 'level_3', 'level_2', 'level_1'])
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ActionChip(
                        label: Text(PeopleRepository.bondLevelLabel(lvl)),
                        visualDensity: VisualDensity.compact,
                        onPressed: () async {
                          await repo.updateBondLevelBatch(
                            _selectedIds.toList(),
                            lvl,
                          );
                          if (mounted) {
                            setState(() {
                              _selectionMode = false;
                              _selectedIds.clear();
                            });
                          }
                        },
                      ),
                    ),
                ],
              ),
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
                        'Add people manually or import a .vcf file.',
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
                    .where((c) {
                      final b = PeopleRepository.normalizeBondLevel(
                          c.relationshipStrength);
                      return b == 'level_5' || b == 'level_4';
                    })
                    .where((c) =>
                        c.lastContacted == null ||
                        DateTime.now()
                                .toUtc()
                                .difference(c.lastContacted!)
                                .inDays >
                            30)
                    .toList();

                final baseContacts = switch (_relationFilter) {
                  'met_recently' => metRecentlyList,
                  'need_to_meet' => needToMeetList,
                  _ => contacts,
                };
                final visibleContacts = baseContacts.where((c) {
                  if (_bondFilters.isNotEmpty &&
                      !_bondFilters.contains(PeopleRepository.normalizeBondLevel(
                          c.relationshipStrength))) {
                    return false;
                  }
                  if (_locationFilter != null &&
                      _locationFilter!.trim().isNotEmpty) {
                    final loc = _locationFilter!.trim().toLowerCase();
                    if (!c.hometown.toLowerCase().contains(loc) &&
                        !c.addressesJson.toLowerCase().contains(loc)) {
                      return false;
                    }
                  }
                  return true;
                }).toList();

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
                      child: _bondView
                          ? ListView(
                              padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                              children: [
                                for (final lvl in ['level_5', 'level_4', 'level_3', 'level_2', 'level_1']) ...[
                                  Builder(builder: (_) {
                                    final group = visibleContacts
                                        .where((c) =>
                                            PeopleRepository.normalizeBondLevel(
                                                c.relationshipStrength) ==
                                            lvl)
                                        .toList();
                                    return Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Padding(
                                          padding: const EdgeInsets.symmetric(vertical: 8),
                                          child: Row(
                                            children: [
                                              Container(
                                                padding: const EdgeInsets.symmetric(
                                                    horizontal: 10, vertical: 3),
                                                decoration: BoxDecoration(
                                                  color: cs.primaryContainer,
                                                  borderRadius: BorderRadius.circular(999),
                                                ),
                                                child: Text(
                                                  '${PeopleRepository.bondLevelLabel(lvl)} (${group.length})',
                                                  style: TextStyle(
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w800,
                                                    color: cs.onPrimaryContainer,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        if (group.isEmpty)
                                          Padding(
                                            padding: const EdgeInsets.only(bottom: 8),
                                            child: Text(
                                              'No people in ${PeopleRepository.bondLevelLabel(lvl)}',
                                              style: TextStyle(
                                                  fontSize: 11.5,
                                                  color: cs.onSurfaceVariant),
                                            ),
                                          )
                                        else
                                          for (final c in group)
                                            Card(
                                              margin: const EdgeInsets.only(bottom: 6),
                                              child: ListTile(
                                                onTap: () => Navigator.of(context).push(
                                                  MaterialPageRoute(
                                                    builder: (_) =>
                                                        ContactProfileScreen(contactId: c.id),
                                                  ),
                                                ),
                                                leading: CircleAvatar(
                                                  child: Text(c.fullName[0].toUpperCase()),
                                                ),
                                                title: Text(c.fullName,
                                                    style: const TextStyle(
                                                        fontWeight: FontWeight.w700)),
                                                subtitle: c.hometown.isNotEmpty
                                                    ? Text(c.hometown)
                                                    : null,
                                              ),
                                            ),
                                      ],
                                    );
                                  }),
                                ],
                              ],
                            )
                          : ListView.separated(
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
                        trailing: Text(
                          PeopleRepository.bondLevelLabel(c.relationshipStrength),
                          style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: cs.primary),
                        ),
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

  void _openFilterSheet(BuildContext context, PeopleRepository repo) {
    final locCtrl = TextEditingController(text: _locationFilter ?? '');
    showModalBottomSheet(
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
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Filter People',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        setState(() {
                          _selectedTagId = null;
                          _bondFilters.clear();
                          _locationFilter = null;
                        });
                        Navigator.pop(ctx);
                      },
                      child: const Text('Reset'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text('Bond Levels (Multi-select)',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final lvl in ['level_5', 'level_4', 'level_3', 'level_2', 'level_1'])
                      FilterChip(
                        label: Text(PeopleRepository.bondLevelLabel(lvl)),
                        selected: _bondFilters.contains(lvl),
                        onSelected: (sel) {
                          setState(() {
                            if (sel) {
                              _bondFilters.add(lvl);
                            } else {
                              _bondFilters.remove(lvl);
                            }
                          });
                          setSheet(() {});
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: locCtrl,
                  decoration: const InputDecoration(
                    isDense: true,
                    labelText: 'Location / Hometown (e.g. Erode)',
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (v) => setState(() => _locationFilter = v.trim().isEmpty ? null : v.trim()),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Labels',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                    TextButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _manageTagsSheet(context, repo);
                      },
                      child: const Text('Manage Labels'),
                    ),
                  ],
                ),
                StreamBuilder<List<({ContactTag tag, int contactCount})>>(
                  stream: repo.watchLabelsWithCounts(),
                  builder: (_, snap) {
                    final labels = (snap.data ?? const [])
                        .where((e) => e.contactCount > 0 || e.tag.id == _selectedTagId)
                        .toList();
                    return Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        for (final item in labels)
                          FilterChip(
                            label: Text(
                              '${PeopleRepository.cleanLabelName(item.tag.name)} (${item.contactCount})',
                            ),
                            selected: _selectedTagId == item.tag.id,
                            onSelected: (_) {
                              setState(() {
                                _selectedTagId =
                                    _selectedTagId == item.tag.id ? null : item.tag.id;
                              });
                              setSheet(() {});
                            },
                          ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Apply Filters'),
                  ),
                ),
              ],
            ),
          ),
        ),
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
                                    ...item.parsed.tags
                                        .map(PeopleRepository.cleanLabelName)
                                        .where((t) => t.isNotEmpty),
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
          padding: EdgeInsets.fromLTRB(
            20,
            16,
            20,
            MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: StreamBuilder<List<({ContactTag tag, int contactCount})>>(
            stream: repo.watchLabelsWithCounts(),
            builder: (ctx, snap) {
              final rawLabels = snap.data ?? const [];
              final q = tagQuery.trim().toLowerCase();
              final labels = rawLabels
                  .map((e) => (
                        tag: e.tag,
                        count: e.contactCount,
                        cleanName: PeopleRepository.cleanLabelName(e.tag.name),
                      ))
                  .where((e) =>
                      e.cleanName.isNotEmpty &&
                      (q.isEmpty || e.cleanName.toLowerCase().contains(q)))
                  .toList();
              final unusedCount =
                  rawLabels.where((e) => e.contactCount == 0).length;
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(LucideIcons.tag, size: 20),
                      const SizedBox(width: 8),
                      Text(
                        'Labels',
                        style: Theme.of(ctx)
                            .textTheme
                            .titleLarge
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const Spacer(),
                      TextButton.icon(
                        onPressed: () async {
                          final c = TextEditingController();
                          await showDialog(
                            context: ctx,
                            builder: (d) => AlertDialog(
                              title: const Text('Create label'),
                              content: TextField(
                                controller: c,
                                autofocus: true,
                                decoration: const InputDecoration(
                                  labelText: 'Label name',
                                  hintText: 'e.g. Family, Friends',
                                ),
                              ),
                              actions: [
                                TextButton(
                                    onPressed: () => Navigator.pop(d),
                                    child: const Text('Cancel')),
                                FilledButton(
                                  onPressed: () async {
                                    final clean =
                                        PeopleRepository.cleanLabelName(c.text);
                                    if (clean.isNotEmpty) {
                                      await repo.getOrCreateTag(clean);
                                    }
                                    if (d.mounted) Navigator.pop(d);
                                  },
                                  child: const Text('Create'),
                                ),
                              ],
                            ),
                          );
                          c.dispose();
                        },
                        icon: const Icon(LucideIcons.plus, size: 16),
                        label: const Text('Create'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    decoration: const InputDecoration(
                      hintText: 'Search labels...',
                      prefixIcon: Icon(LucideIcons.search, size: 18),
                      isDense: true,
                    ),
                    onChanged: (v) => setState(() => tagQuery = v),
                  ),
                  if (unusedCount > 0) ...[
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: () async {
                          final deleted = await repo.deleteUnusedTags();
                          if (_selectedTagId != null &&
                              !rawLabels.any((e) =>
                                  e.tag.id == _selectedTagId &&
                                  e.contactCount > 0)) {
                            this.setState(() => _selectedTagId = null);
                          }
                          if (ctx.mounted && deleted > 0) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                  content:
                                      Text('Removed $deleted unused label(s).')),
                            );
                          }
                        },
                        icon: const Icon(LucideIcons.trash, size: 15),
                        label: Text('Remove unused ($unusedCount)'),
                      ),
                    ),
                  ],
                  const SizedBox(height: 6),
                  if (labels.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Text('No labels yet. Create one cleanly above.'),
                    )
                  else
                    Flexible(
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: labels.length,
                        itemBuilder: (ctx, i) {
                          final item = labels[i];
                          final t = item.tag;
                          return ListTile(
                            leading: const Icon(LucideIcons.tag, size: 18),
                            title: Text(item.cleanName),
                            subtitle: Text('${item.count} contact(s)'),
                            onTap: () {
                              this.setState(() => _selectedTagId =
                                  _selectedTagId == t.id ? null : t.id);
                              Navigator.pop(ctx);
                            },
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  icon:
                                      const Icon(LucideIcons.pencil, size: 18),
                                  onPressed: () async {
                                    final c = TextEditingController(
                                        text: item.cleanName);
                                    await showDialog(
                                      context: ctx,
                                      builder: (d) => AlertDialog(
                                        title: const Text('Rename label'),
                                        content: TextField(controller: c),
                                        actions: [
                                          TextButton(
                                              onPressed: () => Navigator.pop(d),
                                              child: const Text('Cancel')),
                                          FilledButton(
                                            onPressed: () async {
                                              final clean = PeopleRepository
                                                  .cleanLabelName(c.text);
                                              if (clean.isNotEmpty) {
                                                await repo.renameTag(
                                                    t.id, clean);
                                              }
                                              if (d.mounted) Navigator.pop(d);
                                            },
                                            child: const Text('Save'),
                                          ),
                                        ],
                                      ),
                                    );
                                    c.dispose();
                                  },
                                ),
                                IconButton(
                                  icon: const Icon(LucideIcons.trash, size: 18),
                                  onPressed: () async {
                                    await repo.deleteTag(t.id);
                                    if (_selectedTagId == t.id) {
                                      this.setState(() => _selectedTagId = null);
                                    }
                                  },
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
