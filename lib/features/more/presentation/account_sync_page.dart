import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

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
  bool _loadingLogs = false;
  List<Map<String, dynamic>> _accessLogs = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadAccessLogs());
  }

  Future<void> _loadAccessLogs() async {
    final syncSvc = ref.read(mithDbSyncServiceProvider);
    final token =
        ref.read(sharedPreferencesProvider).getString('mithdb_jwt_token');
    if (token == null || token.isEmpty) return;
    if (mounted) setState(() => _loadingLogs = true);
    try {
      final resp = await http
          .get(
            Uri.parse('${syncSvc.baseUrl}/v1/auth/access-logs?limit=30'),
            headers: {'Authorization': 'Bearer $token'},
          )
          .timeout(const Duration(seconds: 12));
      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        final raw = (data['logs'] as List?) ?? const [];
        if (mounted) {
          setState(() {
            _accessLogs = raw.cast<Map<String, dynamic>>();
          });
        }
      }
    } catch (_) {
      // ignore offline errors
    } finally {
      if (mounted) setState(() => _loadingLogs = false);
    }
  }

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
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Row(
                        children: [
                          Icon(LucideIcons.shield_check, size: 17),
                          SizedBox(width: 8),
                          Text(
                            'DB Access & Login History',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                            ),
                          ),
                        ],
                      ),
                      TextButton(
                        onPressed: _loadingLogs ? null : _loadAccessLogs,
                        child: Text(_loadingLogs ? 'Loading...' : 'Refresh'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  if (_accessLogs.isEmpty)
                    Text(
                      _loadingLogs
                          ? 'Fetching recent MithDB access logs...'
                          : 'No login/DB access records fetched yet.',
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    )
                  else
                    for (final log in _accessLogs) ...[
                      const Divider(height: 12),
                      Builder(builder: (_) {
                        final client = '${log['client'] ?? 'default'}';
                        final appLabel = client == 'mithhq'
                            ? 'MithHQ (Web)'
                            : client == 'mithpoint'
                                ? 'MithPoint (Android)'
                                : client;
                        final dt = DateTime.tryParse('${log['created_at'] ?? ''}')
                            ?.toLocal();
                        final when = dt != null
                            ? '${dt.day.toString().padLeft(2, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.year} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}'
                            : '${log['created_at'] ?? ''}';
                        final ip = '${log['ip_address'] ?? ''}';
                        final loc = '${log['location_hint'] ?? ''}';
                        final st = '${log['status'] ?? 'success'}';
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  '$appLabel · ${log['auth_method'] ?? 'password'}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12.5,
                                  ),
                                ),
                                Text(
                                  st,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 11.5,
                                    color: st == 'success'
                                        ? Colors.green.shade700
                                        : st == 'failed'
                                            ? Colors.red.shade700
                                            : Colors.orange.shade700,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '$when${ip.isNotEmpty ? ' · IP $ip' : ''}${loc.isNotEmpty ? ' · $loc' : ''}',
                              style: TextStyle(
                                fontSize: 11,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                            ),
                          ],
                        );
                      }),
                    ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
