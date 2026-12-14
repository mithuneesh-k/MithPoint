import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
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
  bool _syncingGoogle = false;

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(peopleRepositoryProvider);
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('People'),
        actions: [
          if (_syncingGoogle)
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
              ],
