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
  late TextEditingController _phonesCtrl;
  late TextEditingController _emailsCtrl;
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
    _phonesCtrl = TextEditingController(
      text: e != null
          ? PeopleRepository.decodeStringList(e.phonesJson).join(', ')
          : '',
    );
    _emailsCtrl = TextEditingController(
      text: e != null
          ? PeopleRepository.decodeStringList(e.emailsJson).join(', ')
          : '',
    );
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
    _phonesCtrl.dispose();
    _emailsCtrl.dispose();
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
              TextFormField(
                controller: _phonesCtrl,
                decoration: const InputDecoration(
                  labelText: 'Phone Numbers (comma-separated)',
                ),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _emailsCtrl,
                decoration: const InputDecoration(
                  labelText: 'Email Addresses (comma-separated)',
                ),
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

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final phones = _phonesCtrl.text
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    final emails = _emailsCtrl.text
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();

    final savedId = await ref.read(peopleRepositoryProvider).saveContact(
          id: widget.existing?.id,
          fullName: _nameCtrl.text,
          photoPath: _photoPath,
          phones: phones,
          emails: emails,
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
