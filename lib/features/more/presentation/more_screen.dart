import 'package:flutter/material.dart';

import '../../data_management/presentation/data_management_screen.dart';
import '../../manage/presentation/manage_screen.dart';
import '../../search/presentation/global_search_screen.dart';
import 'account_sync_page.dart';
import 'modules_page.dart';
import 'settings_screen.dart';

class MoreScreen extends StatefulWidget {
  const MoreScreen({super.key});

  @override
  State<MoreScreen> createState() => _MoreScreenState();
}

class _MoreScreenState extends State<MoreScreen> {
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final allItems = [
      (
        icon: Icons.apps_rounded,
        title: 'All Modules',
        subtitle:
            'Home, Journal, Habits, Finance, People, Calendar, Tasks, Knowledge, Library, Focus & Insights',
        page: const ModulesPage(),
      ),
      (
        icon: Icons.account_circle_outlined,
        title: 'Account & Google Sync',
        subtitle:
            'Connect Google account & choose Two-Way or One-Way sync for Calendar, Contacts & Tasks',
        page: const AccountSyncPage(),
      ),
      (
        icon: Icons.tune_rounded,
        title: 'Manage & Presets',
        subtitle:
            'Central hub for Finance categories, Habits, Food, Clothing & Tags',
        page: const ManageScreen(),
      ),
      (
        icon: Icons.import_export_rounded,
        title: 'Data Management & Backups',
        subtitle: 'Import & export A–Z records (JSON, CSV, ICS, VCF, MD, TXT)',
        page: const DataManagementScreen(),
      ),
      (
        icon: Icons.search_rounded,
        title: 'Global Search',
        subtitle: 'Search across transactions, habits, journal, people & knowledge',
        page: const GlobalSearchScreen(),
      ),
      (
        icon: Icons.settings_rounded,
        title: 'Settings',
        subtitle:
            'Appearance, Navigation Studio, AI assistant, region, privacy & cloud sync',
        page: const SettingsScreen(),
      ),
    ];

    final q = _search.trim().toLowerCase();
    final items = q.isEmpty
        ? allItems
        : allItems
            .where((it) =>
                it.title.toLowerCase().contains(q) ||
                it.subtitle.toLowerCase().contains(q))
            .toList();

    return Scaffold(
      appBar: AppBar(title: const Text('More')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'Search modules & tools...',
                prefixIcon: Icon(Icons.search_rounded, size: 18),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _search = v),
            ),
          ),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 112),
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, i) {
                final item = items[i];
                return Card(
                  child: ListTile(
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    leading: CircleAvatar(
                      backgroundColor: cs.primaryContainer,
                      child: Icon(item.icon, color: cs.onPrimaryContainer),
                    ),
                    title: Text(item.title,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(item.subtitle),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => item.page),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
