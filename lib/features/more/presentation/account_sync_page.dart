import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/core_providers.dart';
import 'settings_screen.dart';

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
    final syncSvc = ref.watch(mithDbSyncServiceProvider);
    final lastSynced = syncSvc.lastSyncedAt;

    return Scaffold(
      appBar: AppBar(title: const Text('Account & MithDB Session')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
        children: [
          Card(
            child: ListTile(
              leading: const Icon(LucideIcons.shield_check),
              title: const Text('MithOS Password-Locked Account'),
              subtitle: Text(
                !syncSvc.isWeeklyPasswordVerifiedSync
                    ? 'Weekly password verification required before syncing.'
                    : 'Protected by MithOS password & weekly token verification.',
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(LucideIcons.database),
                  title: const Text('MithDB Server'),
                  subtitle: Text(syncSvc.baseUrl),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(LucideIcons.clock),
                  title: const Text('Last Synced'),
                  subtitle: Text(
                    lastSynced?.toLocal().toString().split('.').first ??
                        'Not synced yet',
                  ),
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
                      _status = 'Syncing with MithDB...';
                    });
                    final res = await syncSvc.syncNow(force: true);
                    if (mounted) {
                      setState(() {
                        _busy = false;
                        _status = res.message ?? res.state.name;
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
            label: Text(_busy ? 'Syncing...' : 'Sync MithDB Now'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const SettingsScreen()),
            ),
            icon: const Icon(LucideIcons.settings),
            label: const Text('Open Security & Sync Settings'),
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
      ),
    );
  }
}
