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
