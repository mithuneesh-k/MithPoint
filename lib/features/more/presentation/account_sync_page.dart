import 'package:flutter/material.dart';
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

  static const _modes = <(String value, String label)>[
    ('two_way', 'Two-Way Sync'),
    ('pull_only', 'One-Way: Google -> MithPoint'),
    ('push_only', 'One-Way: MithPoint -> Google'),
    ('off', 'Off'),
  ];

  @override
  Widget build(BuildContext context) {
    final prefs = ref.watch(preferencesServiceProvider);
    final calRepo = ref.watch(calendarRepositoryProvider);
    final tasksRepo = ref.watch(googleTasksRepositoryProvider);
    final peopleRepo = ref.watch(peopleRepositoryProvider);
    final syncEnabled = prefs.googleSyncEnabled;

    return Scaffold(
      appBar: AppBar(title: const Text('Account & Google Sync')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
        children: [
          Card(
            child: SwitchListTile(
              secondary: const Icon(Icons.account_circle_outlined),
              title: const Text('Google Account Sync'),
              subtitle: Text(
                calRepo.currentUser?.email ??
                    (syncEnabled
                        ? 'Enabled — tap Sync All to connect'
                        : 'Paused'),
              ),
              value: syncEnabled,
              onChanged: (v) async {
                await prefs.setGoogleSyncEnabled(v);
                setState(() {});
              },
            ),
          ),
          const SizedBox(height: 14),
          if (syncEnabled) ...[
            Card(
              child: Column(
                children: [
                  _modeTile(
                    icon: Icons.people_outline_rounded,
                    title: 'Google Contacts',
                    value: prefs.contactsSyncMode,
                    onChanged: (m) async {
                      await prefs.setContactsSyncMode(m);
                      setState(() {});
                    },
                  ),
                  const Divider(height: 1),
                  const ListTile(
                    leading: Icon(Icons.calendar_month_outlined),
                    title: Text('Google Calendar'),
                    subtitle: Text('Paused — Calendar is spending & streaks only'),
                  ),
                  const Divider(height: 1),
                  const ListTile(
                    leading: Icon(Icons.task_alt_rounded),
                    title: Text('Google Tasks'),
                    subtitle: Text('Paused for now'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _busy
                  ? null
                  : () async {
                      setState(() {
                        _busy = true;
                        _status = 'Syncing Google Contacts...';
                      });
                      final msgs = <String>[];
                      if (prefs.contactsSyncMode != 'off') {
                        msgs.add(await peopleRepo.syncGoogleContacts());
                      } else {
                        msgs.add('Google Contacts sync is turned off.');
                      }
                      if (mounted) {
                        setState(() {
                          _busy = false;
                          _status = msgs.join('\n');
                        });
                      }
                    },
              icon: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.sync_rounded),
              label: Text(_busy ? 'Syncing...' : 'Sync Enabled Services Now'),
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

  Widget _modeTile({
    required IconData icon,
    required String title,
    required String value,
    required ValueChanged<String> onChanged,
  }) {
    return ListTile(
      leading: Icon(icon),
      title: Text(title),
      subtitle: Text(_modes.firstWhere((m) => m.$1 == value, orElse: () => _modes.first).$2),
      trailing: DropdownButton<String>(
        value: _modes.any((m) => m.$1 == value) ? value : 'two_way',
        underline: const SizedBox.shrink(),
        items: _modes
            .map((m) => DropdownMenuItem(value: m.$1, child: Text(m.$2)))
            .toList(),
        onChanged: (v) {
          if (v != null) onChanged(v);
        },
      ),
    );
  }
}
