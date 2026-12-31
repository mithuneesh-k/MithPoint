import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';

import '../../data_management/presentation/data_management_screen.dart';
import '../../manage/presentation/manage_screen.dart';
import '../../map/presentation/world_map_screen.dart';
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
        icon: LucideIcons.layout_grid,
        title: 'All Modules',
        subtitle:
            'Home, Journal, Habits, Finance, People, Calendar, Tasks, Knowledge, Library, Focus & Insights',
        page: const ModulesPage(),
      ),
      (
        icon: LucideIcons.globe,
        title: 'World Map & Places',
        subtitle:
            'Pin places, explore Travel & Happiness spots, and see People by city/region',
        page: const WorldMapScreen(),
      ),
      (
        icon: LucideIcons.circle_user,
        title: 'Account & MithDB Session',
        subtitle:
            'MithOS password protection, weekly unlock check & cloud sync status',
        page: const AccountSyncPage(),
      ),
      (
        icon: LucideIcons.sliders_horizontal,
        title: 'Manage & Presets',
        subtitle:
            'Central hub for Finance categories, Habits, Food, Clothing & Tags',
        page: const ManageScreen(),
      ),
      (
        icon: LucideIcons.arrow_up_down,
        title: 'Data Management & Backups',
        subtitle: 'Import & export A–Z records (JSON, CSV, ICS, VCF, MD, TXT)',
        page: const DataManagementScreen(),
      ),
      (
        icon: LucideIcons.search,
        title: 'Global Search',
        subtitle: 'Search across transactions, habits, journal, people & knowledge',
        page: const GlobalSearchScreen(),
      ),
      (
        icon: LucideIcons.settings,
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
                prefixIcon: Icon(LucideIcons.search, size: 18),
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
                    trailing: const Icon(LucideIcons.chevron_right),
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
