import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/core_providers.dart';
import '../../../core/providers/module_providers.dart';

class AccountSyncPage extends ConsumerStatefulWidget {
  const AccountSyncPage({super.key});

  @override
  ConsumerState<AccountSyncPage> createState() => _AccountSyncPageState();
}

class _AccountSyncPageState extends ConsumerState<AccountSyncPage> {
  bool _busy = false;
  String? _status;

  @override
  Widget build(BuildContext context) {
    final prefs = ref.watch(preferencesServiceProvider);
    final peopleRepo = ref.watch(peopleRepositoryProvider);
    final syncEnabled = prefs.googleSyncEnabled;

    return Scaffold(
      appBar: AppBar(title: const Text('Account & Google Contacts')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
        children: [
          Card(
            child: SwitchListTile(
              secondary: const Icon(LucideIcons.contact),
              title: const Text('Google Contacts Import'),
              subtitle: const Text(
                'One-way add-only: new Google Contacts appear in MithOS. Edits and deletes never affect each other.',
              ),
              value: syncEnabled,
              onChanged: (v) async {
                await prefs.setGoogleSyncEnabled(v);
                setState(() {});
              },
            ),
          ),
          const SizedBox(height: 16),
          if (syncEnabled) ...[
            FilledButton.icon(
              onPressed: _busy
                  ? null
                  : () async {
                      setState(() {
                        _busy = true;
                        _status = 'Checking Google Contacts for new entries...';
                      });
                      final msg = await peopleRepo.syncGoogleContacts();
                      if (mounted) {
                        setState(() {
                          _busy = false;
                          _status = msg;
                        });
                      }
                    },
              icon: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(LucideIcons.refresh_ccw),
              label: Text(
                _busy ? 'Importing...' : 'Import New Google Contacts Now',
              ),
            ),
            if (_status != null) ...[
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Text(_status!, style: const TextStyle(fontSize: 13)),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}
