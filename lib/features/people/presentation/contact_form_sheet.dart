import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/module_providers.dart';
import '../data/people_repository.dart';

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
  final List<TextEditingController> _phoneCtrls = [];
  final List<TextEditingController> _emailCtrls = [];
  final List<TextEditingController> _addressCtrls = [];
  late TextEditingController _bdayCtrl;
  late TextEditingController _orgCtrl;
  late TextEditingController _titleCtrl;
  late TextEditingController _relCatCtrl;
  late TextEditingController _notesCtrl;
  String? _photoPath;
  final Set<String> _selectedTagIds = {};
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameCtrl = TextEditingController(
        text: e?.fullName ?? widget.initialName ?? '');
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

    _bdayCtrl = TextEditingController(text: e?.birthday ?? '');
    _orgCtrl = TextEditingController(text: e?.organisation ?? '');
    _titleCtrl = TextEditingController(text: e?.jobTitle ?? '');
    _relCatCtrl = TextEditingController(text: e?.relationshipCategory ?? '');
    _notesCtrl = TextEditingController(text: e?.notes ?? '');
    _photoPath = e?.photoPath;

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
    for (final c in _phoneCtrls) {
      c.dispose();
    }
    for (final c in _emailCtrls) {
      c.dispose();
    }
    for (final c in _addressCtrls) {
      c.dispose();
    }
    _bdayCtrl.dispose();
    _orgCtrl.dispose();
    _titleCtrl.dispose();
    _relCatCtrl.dispose();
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
                          ? const Icon(Icons.add_a_photo_outlined)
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
              const SizedBox(height: 12),
              _buildMultiFieldSection(
                label: 'Phone',
                icon: Icons.phone_outlined,
                controllers: _phoneCtrls,
                keyboardType: TextInputType.phone,
                onAdd: () =>
                    setState(() => _phoneCtrls.add(TextEditingController())),
              ),
              const SizedBox(height: 10),
              _buildMultiFieldSection(
                label: 'Email',
                icon: Icons.email_outlined,
                controllers: _emailCtrls,
                keyboardType: TextInputType.emailAddress,
                onAdd: () =>
                    setState(() => _emailCtrls.add(TextEditingController())),
              ),
              const SizedBox(height: 10),
              _buildMultiFieldSection(
                label: 'Address',
                icon: Icons.location_on_outlined,
                controllers: _addressCtrls,
                keyboardType: TextInputType.streetAddress,
                onAdd: () =>
                    setState(() => _addressCtrls.add(TextEditingController())),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _orgCtrl,
                      decoration: const InputDecoration(
                          labelText: 'Organisation / College'),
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
                    child: TextFormField(
                      controller: _relCatCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Relationship Category',
                        hintText: 'Friend, Family, Classmate',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _bdayCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Birthday',
                        hintText: 'YYYY-MM-DD',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              StreamBuilder<List<ContactTag>>(
                stream: repo.watchAllTags(),
                builder: (context, snap) {
                  final tags = snap.data ?? const [];
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Text('Tags',
                              style: TextStyle(fontWeight: FontWeight.w600)),
                          const Spacer(),
                          TextButton.icon(
                            onPressed: () => _addTagDialog(context, repo),
                            icon: const Icon(Icons.add_rounded, size: 16),
                            label: const Text('New Tag'),
                          ),
                        ],
                      ),
                      Wrap(
                        spacing: 6,
                        children: tags.map((t) {
                          return FilterChip(
                            label: Text(t.name),
                            selected: _selectedTagIds.contains(t.id),
                            onSelected: (v) {
                              setState(() {
                                if (v) {
                                  _selectedTagIds.add(t.id);
                                } else {
                                  _selectedTagIds.remove(t.id);
                                }
                              });
                            },
                          );
                        }).toList(),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _notesCtrl,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(labelText: 'Personal Notes'),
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

  Future<void> _addTagDialog(BuildContext context, PeopleRepository repo) async {
    final ctrl = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New Contact Tag'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Tag Name'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              if (ctrl.text.trim().isEmpty) return;
              final id = await repo.getOrCreateTag(ctrl.text);
              setState(() => _selectedTagIds.add(id));
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Create'),
          ),
        ],
      ),
    );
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
                    icon: const Icon(Icons.close_rounded, size: 18),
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
            icon: const Icon(Icons.add_rounded, size: 16),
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

    final savedId = await ref.read(peopleRepositoryProvider).saveContact(
          id: widget.existing?.id,
          fullName: _nameCtrl.text,
          photoPath: _photoPath,
          phones: phones,
          emails: emails,
          addresses: addresses,
          birthday: _bdayCtrl.text,
          organisation: _orgCtrl.text,
          jobTitle: _titleCtrl.text,
          relationshipCategory: _relCatCtrl.text,
          notes: _notesCtrl.text,
          tagIds: _selectedTagIds.toList(),
        );
    if (mounted) Navigator.of(context).pop(savedId);
  }
}
