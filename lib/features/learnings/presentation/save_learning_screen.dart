import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/providers/module_providers.dart';
import '../../../core/services/timezone_service.dart';

class SaveLearningScreen extends ConsumerStatefulWidget {
  const SaveLearningScreen({
    super.key,
    this.initialUrl,
    this.existing,
    this.dateKey,
  });

  final String? initialUrl;
  final LearningResource? existing;
  final String? dateKey;

  @override
  ConsumerState<SaveLearningScreen> createState() => _SaveLearningScreenState();
}

class _SaveLearningScreenState extends ConsumerState<SaveLearningScreen> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _urlCtrl;
  late TextEditingController _titleCtrl;
  late TextEditingController _notesCtrl;
  late TextEditingController _categoryCtrl;
  late TextEditingController _tagsCtrl;
  late String _dateKey;
  String? _thumbnailUrl;
  LearningResource? _duplicateMatch;
  bool _fetchingMeta = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _urlCtrl = TextEditingController(text: e?.url ?? widget.initialUrl ?? '');
    _titleCtrl = TextEditingController(text: e?.title ?? '');
    _notesCtrl = TextEditingController(text: e?.notes ?? '');
    _categoryCtrl = TextEditingController(text: e?.category ?? 'General');
    _tagsCtrl = TextEditingController(
      text: e != null ? _decodeTags(e.tagsJson).join(', ') : '',
    );
    _dateKey = e?.dateKey ??
        widget.dateKey ??
