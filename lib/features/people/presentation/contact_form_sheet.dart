import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/providers/module_providers.dart';
import '../../map/presentation/world_map_screen.dart';
import '../data/people_repository.dart';

const _contactCategoryPresets = <String>[
  'Family',
  'Relatives',
  'Friends',
  'Classmates',
  'College Professors',
  'School',
  'Colleagues',
  'Mentors',
  'Acquaintances',
  'Other',
];

bool _isAcademicContactCategory(String cat) {
  final s = cat.trim().toLowerCase();
  return s.contains('classmate') ||
      s.contains('college') ||
      s.contains('professor') ||
      s.contains('school') ||
      s.contains('faculty') ||
      s.contains('teacher');
}

class ContactFormSheet extends ConsumerStatefulWidget {
  const ContactFormSheet({super.key, this.existing, this.initialName});

  final Contact? existing;
  final String? initialName;

  @override
  ConsumerState<ContactFormSheet> createState() => _ContactFormSheetState();
}

class _ContactFormSheetState extends ConsumerState<ContactFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _nameCtrl;
  late TextEditingController _firstNameCtrl;
  late TextEditingController _lastNameCtrl;
  late TextEditingController _phoneticCtrl;
  final List<TextEditingController> _nicknameCtrls = [];
  late TextEditingController _genderCtrl;
  late TextEditingController _nationalityCtrl;
  late TextEditingController _languageCtrl;

  final List<TextEditingController> _phoneCtrls = [];
  final List<TextEditingController> _emailCtrls = [];
  final List<TextEditingController> _addressCtrls = [];
  final List<({TextEditingController label, TextEditingController url})>
      _linkCtrls = [];

  late TextEditingController _bdayCtrl;
  late TextEditingController _orgCtrl;
  late TextEditingController _schoolCtrl;
  late TextEditingController _collegeCtrl;
  late TextEditingController _deptCtrl;
  late TextEditingController _rollCtrl;
  late TextEditingController _hometownCtrl;
  late TextEditingController _titleCtrl;
  final List<({TextEditingController key, TextEditingController value})>
      _customFieldCtrls = [];
  late TextEditingController _relCatCtrl;
  late TextEditingController _howWeMetCtrl;
  late TextEditingController _firstMetCtrl;
  late TextEditingController _interestsCtrl;
  late TextEditingController _strengthsCtrl;
  late TextEditingController _weaknessesCtrl;
  late TextEditingController _valuesCtrl;
  late TextEditingController _careerCtrl;
  late TextEditingController _goalsCtrl;
  late TextEditingController _topicsCtrl;
  late TextEditingController _dislikesCtrl;
  late TextEditingController _funFactsCtrl;
  late TextEditingController _notesCtrl;

  String _strengthLevel = '3';
  String? _photoPath;
  final Set<String> _selectedTagIds = {};
  final List<Map<String, dynamic>> _pendingMapPins = [];
  bool _saving = false;

  static const _strengthOptions = <(String value, String label)>[
    ('level_1', 'Level 1'),
    ('level_2', 'Level 2'),
    ('level_3', 'Level 3'),
    ('level_4', 'Level 4'),
    ('level_5', 'Level 5'),
  ];

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameCtrl =
        TextEditingController(text: e?.fullName ?? widget.initialName ?? '');
    _firstNameCtrl = TextEditingController(text: e?.firstName ?? '');
    _lastNameCtrl = TextEditingController(text: e?.lastName ?? '');
    _phoneticCtrl = TextEditingController(text: e?.phoneticName ?? '');
    _genderCtrl = TextEditingController(text: e?.gender ?? '');
    _nationalityCtrl = TextEditingController(text: e?.nationality ?? '');
    _languageCtrl = TextEditingController(text: e?.language ?? '');

    final nicks = e != null
        ? PeopleRepository.decodeStringList(e.nicknamesJson)
        : const <String>[];
    for (final n in nicks) {
      _nicknameCtrls.add(TextEditingController(text: n));
    }
    if (_nicknameCtrls.isEmpty && e != null && e.nickname.isNotEmpty) {
      _nicknameCtrls.add(TextEditingController(text: e.nickname));
    }
    if (_nicknameCtrls.isEmpty) _nicknameCtrls.add(TextEditingController());

    final phones = e != null
        ? PeopleRepository.decodeStringList(e.phonesJson)
        : const <String>[];
    for (final p in phones) {
      _phoneCtrls.add(TextEditingController(text: p));
    }
    if (_phoneCtrls.isEmpty) _phoneCtrls.add(TextEditingController());

    final emails = e != null
        ? PeopleRepository.decodeStringList(e.emailsJson)
        : const <String>[];
    for (final em in emails) {
      _emailCtrls.add(TextEditingController(text: em));
    }
    if (_emailCtrls.isEmpty) _emailCtrls.add(TextEditingController());

    final addrs = e != null
        ? PeopleRepository.decodeStringList(e.addressesJson)
        : const <String>[];
    for (final a in addrs) {
      _addressCtrls.add(TextEditingController(text: a));
    }
    if (_addressCtrls.isEmpty) _addressCtrls.add(TextEditingController());

    if (e != null && e.socialLinksJson.isNotEmpty && e.socialLinksJson != '{}') {
      try {
        final decoded = jsonDecode(e.socialLinksJson);
        if (decoded is Map) {
          decoded.forEach((k, v) {
            _linkCtrls.add((
              label: TextEditingController(text: k.toString()),
              url: TextEditingController(text: v.toString()),
            ));
          });
        }
      } catch (_) {}
    }
    if (_linkCtrls.isEmpty) {
      _linkCtrls.add((
        label: TextEditingController(text: 'Instagram'),
        url: TextEditingController(),
      ));
    }

    _bdayCtrl = TextEditingController(text: e?.birthday ?? '');
    _orgCtrl = TextEditingController(text: e?.organisation ?? '');
    _schoolCtrl = TextEditingController(text: e?.school ?? '');
    _collegeCtrl = TextEditingController(text: e?.college ?? '');
    _deptCtrl = TextEditingController(text: e?.department ?? '');
    _rollCtrl = TextEditingController(text: e?.rollNumber ?? '');
    _hometownCtrl = TextEditingController(text: e?.hometown ?? '');
    if (e != null) {
      PeopleRepository.decodeCustomFields(e.customFieldsJson).forEach((k, v) {
        _customFieldCtrls.add((
          key: TextEditingController(text: k),
          value: TextEditingController(text: v),
        ));
      });
    }
    _titleCtrl = TextEditingController(text: e?.jobTitle ?? '');
    _relCatCtrl = TextEditingController(text: e?.relationshipCategory ?? '');
    _howWeMetCtrl = TextEditingController(text: e?.howWeMet ?? '');
    _firstMetCtrl = TextEditingController(text: e?.firstMet ?? '');
    _interestsCtrl = TextEditingController(text: e?.interests ?? '');
    _strengthsCtrl = TextEditingController(text: e?.strengths ?? '');
    _weaknessesCtrl = TextEditingController(text: e?.weaknesses ?? '');
    _valuesCtrl = TextEditingController(text: e?.valuesText ?? '');
    _careerCtrl = TextEditingController(text: e?.career ?? '');
    _goalsCtrl = TextEditingController(text: e?.goals ?? '');
    _topicsCtrl = TextEditingController(text: e?.favoriteTopics ?? '');
    _dislikesCtrl = TextEditingController(text: e?.dislikes ?? '');
    _funFactsCtrl = TextEditingController(text: e?.funFacts ?? '');
    _notesCtrl = TextEditingController(text: e?.notes ?? '');
    _photoPath = e?.photoPath;

    _strengthLevel = PeopleRepository.normalizeBondLevel(
      e?.relationshipStrength ?? 'level_3',
    );

    if (e != null) {
      Future.microtask(() async {
        final tags =
            await ref.read(peopleRepositoryProvider).getTagsForContact(e.id);
        if (mounted) {
          setState(() => _selectedTagIds.addAll(tags.map((t) => t.id)));
        }
      });
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _firstNameCtrl.dispose();
    _lastNameCtrl.dispose();
    _phoneticCtrl.dispose();
    _genderCtrl.dispose();
    _nationalityCtrl.dispose();
    _languageCtrl.dispose();
    for (final c in _nicknameCtrls) {
      c.dispose();
    }
    for (final c in _phoneCtrls) {
      c.dispose();
    }
    for (final c in _emailCtrls) {
      c.dispose();
    }
    for (final c in _addressCtrls) {
      c.dispose();
    }
    for (final l in _linkCtrls) {
      l.label.dispose();
      l.url.dispose();
    }
    _bdayCtrl.dispose();
    _orgCtrl.dispose();
    _schoolCtrl.dispose();
    _collegeCtrl.dispose();
    _deptCtrl.dispose();
    _rollCtrl.dispose();
    _hometownCtrl.dispose();
    for (final cf in _customFieldCtrls) {
      cf.key.dispose();
      cf.value.dispose();
    }
    _titleCtrl.dispose();
    _relCatCtrl.dispose();
    _howWeMetCtrl.dispose();
    _firstMetCtrl.dispose();
    _interestsCtrl.dispose();
    _strengthsCtrl.dispose();
    _weaknessesCtrl.dispose();
    _valuesCtrl.dispose();
    _careerCtrl.dispose();
    _goalsCtrl.dispose();
    _topicsCtrl.dispose();
    _dislikesCtrl.dispose();
    _funFactsCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(peopleRepositoryProvider);

    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 8,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.existing == null ? 'New Contact' : 'Edit Contact',
                style: Theme.of(context)
                    .textTheme
                    .titleLarge
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  GestureDetector(
                    onTap: () async {
                      final picked = await ImagePicker()
                          .pickImage(source: ImageSource.gallery);
                      if (picked != null) {
                        setState(() => _photoPath = picked.path);
                      }
                    },
                    child: CircleAvatar(
                      radius: 28,
                      backgroundImage: _photoPath != null &&
                              File(_photoPath!).existsSync()
                          ? FileImage(File(_photoPath!))
                          : null,
                      child: _photoPath == null
                          ? const Icon(LucideIcons.camera)
                          : null,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _nameCtrl,
                      decoration: const InputDecoration(labelText: 'Full Name'),
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'Enter full name'
                          : null,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _firstNameCtrl,
                      decoration: const InputDecoration(labelText: 'First Name'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _lastNameCtrl,
                      decoration: const InputDecoration(labelText: 'Last Name'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _phoneticCtrl,
                decoration: const InputDecoration(labelText: 'Phonetic Name'),
              ),
              const SizedBox(height: 10),
              _buildMultiFieldSection(
                label: 'Nickname',
                icon: LucideIcons.id_card,
                controllers: _nicknameCtrls,
                keyboardType: TextInputType.name,
                onAdd: () =>
                    setState(() => _nicknameCtrls.add(TextEditingController())),
              ),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _genderCtrl,
                      decoration: const InputDecoration(labelText: 'Gender'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _nationalityCtrl,
                      decoration:
                          const InputDecoration(labelText: 'Nationality'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _languageCtrl,
                      decoration: const InputDecoration(labelText: 'Language'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _buildMultiFieldSection(
                label: 'Phone',
                icon: LucideIcons.phone,
                controllers: _phoneCtrls,
                keyboardType: TextInputType.phone,
                onAdd: () =>
                    setState(() => _phoneCtrls.add(TextEditingController())),
              ),
              _buildMultiFieldSection(
                label: 'Email',
                icon: LucideIcons.mail,
                controllers: _emailCtrls,
                keyboardType: TextInputType.emailAddress,
                onAdd: () =>
                    setState(() => _emailCtrls.add(TextEditingController())),
              ),
              _buildMultiFieldSection(
                label: 'Address',
                icon: LucideIcons.map_pin,
                controllers: _addressCtrls,
                keyboardType: TextInputType.streetAddress,
                onAdd: () =>
                    setState(() => _addressCtrls.add(TextEditingController())),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: OutlinedButton.icon(
                    onPressed: _chooseLocationOnMap,
                    icon: const Icon(LucideIcons.map_pin, size: 16),
                    label: const Text('Choose / Pin on Map'),
                  ),
                ),
              ),
              // Multiple URL / Social Links
              for (var i = 0; i < _linkCtrls.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 105,
                        child: TextFormField(
                          controller: _linkCtrls[i].label,
                          decoration: const InputDecoration(labelText: 'Site'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextFormField(
                          controller: _linkCtrls[i].url,
                          keyboardType: TextInputType.url,
                          decoration:
                              const InputDecoration(labelText: 'Profile / URL'),
                        ),
                      ),
                      if (_linkCtrls.length > 1)
                        IconButton(
                          icon: const Icon(LucideIcons.x, size: 18),
                          onPressed: () {
                            setState(() {
                              final rem = _linkCtrls.removeAt(i);
                              rem.label.dispose();
                              rem.url.dispose();
                            });
                          },
                        ),
                    ],
                  ),
                ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => setState(() => _linkCtrls.add((
                        label: TextEditingController(text: 'Website'),
                        url: TextEditingController(),
                      ))),
                  icon: const Icon(LucideIcons.link_horizontal, size: 16),
                  label: const Text('Add Link / URL'),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _orgCtrl,
                      decoration: const InputDecoration(
                          labelText: 'Organisation'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _titleCtrl,
                      decoration: const InputDecoration(labelText: 'Job Title'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      isExpanded: true,
                      value: _contactCategoryPresets
                              .contains(_relCatCtrl.text.trim())
                          ? _relCatCtrl.text.trim()
                          : 'Other',
                      decoration: const InputDecoration(
                        labelText: 'Category',
                      ),
                      items: _contactCategoryPresets
                          .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                          .toList(),
                      onChanged: (v) =>
                          setState(() => _relCatCtrl.text = v ?? 'Friends'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _bdayCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Birthday',
                        hintText: 'DD-MM-YYYY or DD-MM',
                      ),
                    ),
                  ),
                ],
              ),
              if (_isAcademicContactCategory(_relCatCtrl.text) ||
                  _schoolCtrl.text.trim().isNotEmpty ||
                  _collegeCtrl.text.trim().isNotEmpty ||
                  _deptCtrl.text.trim().isNotEmpty ||
                  _rollCtrl.text.trim().isNotEmpty) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _schoolCtrl,
                        decoration: const InputDecoration(labelText: 'School'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _collegeCtrl,
                        decoration: const InputDecoration(labelText: 'College'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _deptCtrl,
                        decoration: const InputDecoration(
                            labelText: 'Department / Class'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _rollCtrl,
                        decoration:
                            const InputDecoration(labelText: 'Roll / Reg No.'),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 10),
              TextFormField(
                controller: _hometownCtrl,
                decoration:
                    const InputDecoration(labelText: 'Hometown / Place'),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: _strengthLevel,
                decoration:
                    const InputDecoration(labelText: 'Relationship Strength'),
                items: _strengthOptions
                    .map((s) => DropdownMenuItem(value: s.$1, child: Text(s.$2)))
                    .toList(),
                onChanged: (v) => setState(() => _strengthLevel = v ?? '3'),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _howWeMetCtrl,
                      decoration:
                          const InputDecoration(labelText: 'How We Met'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _firstMetCtrl,
                      decoration:
                          const InputDecoration(labelText: 'First Met Date'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              // Clean Google-Contacts-style searchable Labels picker (zero '#' prefix)
              ListTile(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(
                      color: Theme.of(context).colorScheme.outlineVariant),
                ),
                leading: const Icon(LucideIcons.tag),
                title: const Text('Labels'),
                subtitle: Text(_selectedTagIds.isEmpty
                    ? 'Tap to assign labels (e.g. Family, Friends)'
                    : '${_selectedTagIds.length} label(s) selected'),
                trailing: const Icon(LucideIcons.chevron_right),
                onTap: () => _openSearchableTagsPicker(context, repo),
              ),
              const SizedBox(height: 10),
              ExpansionTile(
                title: const Text('Personality & Context (MithOS)'),
                tilePadding: EdgeInsets.zero,
                children: [
                  TextFormField(
                    controller: _interestsCtrl,
                    decoration: const InputDecoration(
                        labelText: 'Interests & Hobbies (e.g. Marvel, Chess)'),
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _topicsCtrl,
                    decoration:
                        const InputDecoration(labelText: 'Favorite Topics'),
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _strengthsCtrl,
                    decoration: const InputDecoration(labelText: 'Strengths'),
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _weaknessesCtrl,
                    decoration: const InputDecoration(labelText: 'Weaknesses'),
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _valuesCtrl,
                    decoration:
                        const InputDecoration(labelText: 'Values & Beliefs'),
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _careerCtrl,
                    decoration:
                        const InputDecoration(labelText: 'Career / Studies'),
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _goalsCtrl,
                    decoration: const InputDecoration(labelText: 'Goals'),
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _dislikesCtrl,
                    decoration:
                        const InputDecoration(labelText: 'Things They Dislike'),
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _funFactsCtrl,
                    decoration: const InputDecoration(labelText: 'Fun Facts'),
                  ),
                  const SizedBox(height: 8),
                ],
              ),
              const SizedBox(height: 10),
              ExpansionTile(
                title: const Text('Custom Fields (MithOS)'),
                tilePadding: EdgeInsets.zero,
                children: [
                  for (var i = 0; i < _customFieldCtrls.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 120,
                            child: TextFormField(
                              controller: _customFieldCtrls[i].key,
                              decoration:
                                  const InputDecoration(labelText: 'Field'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextFormField(
                              controller: _customFieldCtrls[i].value,
                              decoration:
                                  const InputDecoration(labelText: 'Value'),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(LucideIcons.x, size: 18),
                            onPressed: () {
                              setState(() {
                                final rem = _customFieldCtrls.removeAt(i);
                                rem.key.dispose();
                                rem.value.dispose();
                              });
                            },
                          ),
                        ],
                      ),
                    ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => setState(() => _customFieldCtrls.add((
                            key: TextEditingController(),
                            value: TextEditingController(),
                          ))),
                      icon: const Icon(LucideIcons.plus, size: 16),
                      label: const Text('Add Custom Field'),
                    ),
                  ),
                ],
              ),
              StreamBuilder<List<Place>>(
                stream: ref.read(appDatabaseProvider).select(ref.read(appDatabaseProvider).places).watch(),
                builder: (_, pSnap) {
                  final places = pSnap.data ?? const <Place>[];
                  final contactId = widget.existing?.id;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          const Text('Pinned Map Places',
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                          const Spacer(),
                          TextButton.icon(
                            onPressed: _chooseLocationOnMap,
                            icon: const Icon(LucideIcons.map_pin, size: 15),
                            label: const Text('Choose on Map', style: TextStyle(fontSize: 12)),
                          ),
                        ],
                      ),
                      if (contactId != null && places.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            for (final pl in places)
                              FilterChip(
                                label: Text(
                                  pl.cityRegion.isNotEmpty
                                      ? '${pl.name} · ${pl.cityRegion}'
                                      : pl.name,
                                  style: const TextStyle(fontSize: 11),
                                ),
                                selected: () {
                                  try {
                                    final list = jsonDecode(pl.linkedContactIdsJson) as List<dynamic>;
                                    return list.map((e) => e.toString()).contains(contactId);
                                  } catch (_) {
                                    return false;
                                  }
                                }(),
                                onSelected: (sel) async {
                                  final db = ref.read(appDatabaseProvider);
                                  List<String> prev = [];
                                  try {
                                    prev = (jsonDecode(pl.linkedContactIdsJson) as List<dynamic>)
                                        .map((e) => e.toString())
                                        .toList();
                                  } catch (_) {}
                                  if (sel && !prev.contains(contactId)) {
                                    prev.add(contactId);
                                  } else if (!sel) {
                                    prev.remove(contactId);
                                  }
                                  await (db.update(db.places)..where((x) => x.id.equals(pl.id))).write(
                                    PlacesCompanion(
                                      linkedContactIdsJson: Value(jsonEncode(prev)),
                                      updatedAt: Value(DateTime.now().toUtc()),
                                    ),
                                  );
                                },
                              ),
                          ],
                        ),
                      ],
                    ],
                  );
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _notesCtrl,
                minLines: 3,
                maxLines: 5,
                decoration: InputDecoration(
                  labelText: 'Notes',
                  hintText: 'Write personal notes, shared memories, gift ideas...',
                  filled: true,
                  fillColor: Theme.of(context).colorScheme.surface,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(
                      color: Theme.of(context).colorScheme.outline,
                      width: 1.4,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _saving ? null : _submit,
                child: Text(_saving
                    ? 'Saving...'
                    : (widget.existing == null
                        ? 'Save Contact'
                        : 'Update Contact')),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openSearchableTagsPicker(
      BuildContext context, PeopleRepository repo) async {
    var search = '';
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
          child: SizedBox(
            height: 420,
            child: Column(
              children: [
                Row(
                  children: [
                    const Text('Add to labels',
                        style: TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 17)),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: () => _addTagDialog(ctx, repo, setSheet),
                      icon: const Icon(LucideIcons.plus, size: 16),
                      label: const Text('Create label'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  decoration: const InputDecoration(
                    prefixIcon: Icon(LucideIcons.search),
                    hintText: 'Search labels...',
                  ),
                  onChanged: (v) => setSheet(() => search = v),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: StreamBuilder<List<ContactTag>>(
                    stream: repo.watchAllTags(),
                    builder: (_, snap) {
                      final tags = (snap.data ?? const [])
                          .map((t) => (
                                tag: t,
                                cleanName:
                                    PeopleRepository.cleanLabelName(t.name),
                              ))
                          .where((x) =>
                              x.cleanName.isNotEmpty &&
                              (search.trim().isEmpty ||
                                  x.cleanName
                                      .toLowerCase()
                                      .contains(search.trim().toLowerCase())))
                          .toList();
                      return ListView.builder(
                        itemCount: tags.length,
                        itemBuilder: (_, i) {
                          final item = tags[i];
                          final t = item.tag;
                          final checked = _selectedTagIds.contains(t.id);
                          return CheckboxListTile(
                            value: checked,
                            secondary: const Icon(LucideIcons.tag, size: 18),
                            title: Text(item.cleanName),
                            onChanged: (v) {
                              setSheet(() {
                                if (v == true) {
                                  _selectedTagIds.add(t.id);
                                } else {
                                  _selectedTagIds.remove(t.id);
                                }
                              });
                              setState(() {});
                            },
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _addTagDialog(
    BuildContext context,
    PeopleRepository repo,
    StateSetter setSheet,
  ) async {
    final ctrl = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Create label'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Label name',
            hintText: 'e.g. Family, Friends, Work',
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              final clean = PeopleRepository.cleanLabelName(ctrl.text);
              if (clean.isEmpty) return;
              final id = await repo.getOrCreateTag(clean);
              setSheet(() => _selectedTagIds.add(id));
              setState(() {});
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Create'),
          ),
        ],
      ),
    );
    ctrl.dispose();
  }

  Widget _buildMultiFieldSection({
    required String label,
    required IconData icon,
    required List<TextEditingController> controllers,
    required TextInputType keyboardType,
    required VoidCallback onAdd,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < controllers.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: controllers[i],
                    keyboardType: keyboardType,
                    decoration: InputDecoration(
                      prefixIcon: Icon(icon, size: 18),
                      labelText: controllers.length == 1
                          ? label
                          : '$label ${i + 1}',
                    ),
                  ),
                ),
                if (controllers.length > 1)
                  IconButton(
                    icon: const Icon(LucideIcons.x, size: 18),
                    onPressed: () {
                      setState(() {
                        final removed = controllers.removeAt(i);
                        removed.dispose();
                      });
                    },
                  ),
              ],
            ),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: onAdd,
            icon: const Icon(LucideIcons.plus, size: 16),
            label: Text('Add $label'),
          ),
        ),
      ],
    );
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final phones = _phoneCtrls
        .map((c) => c.text.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    final emails = _emailCtrls
        .map((c) => c.text.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    final addresses = _addressCtrls
        .map((c) => c.text.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    final nicknames = _nicknameCtrls
        .map((c) => c.text.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    final links = <String, String>{};
    for (final l in _linkCtrls) {
      final k = l.label.text.trim();
      final v = l.url.text.trim();
      if (k.isNotEmpty && v.isNotEmpty) links[k] = v;
    }

    final customFields = <String, String>{};
    for (final cf in _customFieldCtrls) {
      final k = cf.key.text.trim();
      final v = cf.value.text.trim();
      if (k.isNotEmpty && v.isNotEmpty) customFields[k] = v;
    }

    final savedId = await ref.read(peopleRepositoryProvider).saveContact(
          id: widget.existing?.id,
          fullName: _nameCtrl.text,
          firstName: _firstNameCtrl.text,
          lastName: _lastNameCtrl.text,
          phoneticName: _phoneticCtrl.text,
          nicknames: nicknames,
          gender: _genderCtrl.text,
          nationality: _nationalityCtrl.text,
          language: _languageCtrl.text,
          photoPath: _photoPath,
          phones: phones,
          emails: emails,
          addresses: addresses,
          socialLinks: links,
          birthday: _bdayCtrl.text,
          organisation: _orgCtrl.text,
          jobTitle: _titleCtrl.text,
          school: _schoolCtrl.text,
          college: _collegeCtrl.text,
          department: _deptCtrl.text,
          rollNumber: _rollCtrl.text,
          hometown: _hometownCtrl.text,
          customFields: customFields,
          relationshipCategory: _relCatCtrl.text,
          relationshipStrength: _strengthLevel,
          howWeMet: _howWeMetCtrl.text,
          firstMet: _firstMetCtrl.text,
          interests: _interestsCtrl.text,
          strengths: _strengthsCtrl.text,
          weaknesses: _weaknessesCtrl.text,
          valuesText: _valuesCtrl.text,
          career: _careerCtrl.text,
          goals: _goalsCtrl.text,
          favoriteTopics: _topicsCtrl.text,
          dislikes: _dislikesCtrl.text,
          funFacts: _funFactsCtrl.text,
          notes: _notesCtrl.text,
          tagIds: _selectedTagIds.toList(),
        );
    if (_pendingMapPins.isNotEmpty) {
      final db = ref.read(appDatabaseProvider);
      final now = DateTime.now().toUtc();
      for (final pin in _pendingMapPins) {
        final fullAddr = [
          (pin['city'] as String?) ?? '',
          (pin['state'] as String?) ?? '',
          (pin['country'] as String?) ?? '',
        ].where((s) => s.isNotEmpty).join(', ');
        await db.into(db.places).insert(
              PlacesCompanion.insert(
                id: const Uuid().v4(),
                name: (pin['name'] as String?) ?? 'Pinned Location',
                placeType: const Value('other'),
                customLabel: Value((pin['label'] as String?) ?? 'Home'),
                iconName: Value((pin['icon'] as String?) ?? ''),
                colorHex: Value((pin['color'] as String?) ?? ''),
                latitude: Value((pin['lat'] as num).toDouble()),
                longitude: Value((pin['lng'] as num).toDouble()),
                address: Value(fullAddr),
                cityRegion: Value((pin['city'] as String?) ?? ''),
                stateRegion: Value((pin['state'] as String?) ?? ''),
                country: Value((pin['country'] as String?) ?? ''),
                linkedContactIdsJson: Value(jsonEncode([savedId])),
                notes: Value('${pin['label'] ?? 'Home'} location for ${_nameCtrl.text.trim()}'),
                createdAt: now,
                updatedAt: Value(now),
              ),
            );
      }
      ref.read(mithDbSyncServiceProvider).triggerImmediateSync();
    }
    if (mounted) Navigator.of(context).pop(savedId);
  }

  Future<void> _chooseLocationOnMap() async {
    final res = await Navigator.of(context).push<Map<String, dynamic>>(
      MaterialPageRoute(
        builder: (_) => WorldMapScreen(
          pickForContactId: widget.existing?.id,
          pickForContactName: _nameCtrl.text.trim().isEmpty
              ? 'Contact'
              : _nameCtrl.text.trim(),
        ),
      ),
    );
    if (res == null || !mounted) return;
    final name = (res['name'] as String?)?.trim() ?? '';
    final city = (res['city'] as String?)?.trim() ?? '';
    final state = (res['state'] as String?)?.trim() ?? '';
    final country = (res['country'] as String?)?.trim() ?? '';
    final addrLine = [name, city, state, country]
        .where((s) => s.isNotEmpty)
        .join(', ');
    if (addrLine.isNotEmpty) {
      setState(() {
        final emptyIdx =
            _addressCtrls.indexWhere((c) => c.text.trim().isEmpty);
        if (emptyIdx >= 0) {
          _addressCtrls[emptyIdx].text = addrLine;
        } else {
          _addressCtrls.add(TextEditingController(text: addrLine));
        }
        if (_hometownCtrl.text.trim().isEmpty && city.isNotEmpty) {
          _hometownCtrl.text = city;
        }
        if (widget.existing == null) {
          _pendingMapPins.add(res);
        }
      });
    } else if (widget.existing == null) {
      setState(() => _pendingMapPins.add(res));
    }
  }
}
