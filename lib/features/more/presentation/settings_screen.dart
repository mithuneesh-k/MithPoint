import 'package:flutter/material.dart';

import '../../manage/presentation/manage_screen.dart';
import 'navigation_studio_page.dart';
import 'settings_subpages.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final categories = [
      (
        icon: Icons.palette_outlined,
        title: 'Appearance & Theme',
        subtitle:
            'Dark mode, AMOLED, dynamic colors, accent palette, corner style & app icon',
        keywords: 'theme dark light amoled dynamic color icon radius density',
        page: const SettingsAppearancePage(),
      ),
      (
        icon: Icons.tune_rounded,
        title: 'Navigation Studio',
        subtitle:
            'Custom bottom bar, top shortcuts, module visibility & label rename',
        keywords:
            'navigation studio bottom bar top shortcuts modules extensions labels',
        page: const NavigationStudioPage(),
      ),
      (
        icon: Icons.dock_rounded,
        title: 'Navigation Bar & Home Layout',
        subtitle:
            'Floating pill bar, label mode, visible tabs, tab order & home sections',
        keywords: 'navigation bar pill labels tabs order home sections',
        page: const SettingsNavigationHomePage(),
      ),
      (
        icon: Icons.auto_awesome_rounded,
        title: 'AI Assistant (BYOK)',
        subtitle: 'Gemini / OpenAI API key, model selection & connection test',
        keywords: 'ai gemini openai api key model assistant',
        page: const SettingsAiPage(),
      ),
      (
        icon: Icons.public_rounded,
        title: 'Time, Region & Units',
        subtitle: 'Timezone, display currency symbol & week start day',
        keywords: 'timezone currency rupee dollar week start',
        page: const SettingsRegionPage(),
      ),
      (
        icon: Icons.menu_book_rounded,
        title: 'Journal & Activity Feed',
        subtitle: 'Toggle automatic finance, habit, focus & calendar cards',
        keywords: 'journal automatic activity finance habits focus calendar',
        page: const SettingsJournalPage(),
      ),
      (
        icon: Icons.lock_outline_rounded,
        title: 'Privacy & Security',
        subtitle: 'App lock PIN & biometric unlock',
        keywords: 'privacy security pin biometric lock',
        page: const SettingsPrivacyPage(),
      ),
      (
        icon: Icons.system_update_rounded,
        title: 'Data, Backups & Updates',
        subtitle: 'Check GitHub releases, import/export A–Z & ZIP backups',
        keywords: 'backup restore zip import export update apk github release',
        page: const SettingsDataUpdatesPage(),
      ),
      (
        icon: Icons.tune_rounded,
        title: 'Libraries & Presets',
        subtitle:
            'Finance categories, habits, food presets, wardrobe & contact tags',
        keywords:
            'libraries presets categories food clothing habits contacts tags',
        page: const ManageScreen(),
      ),
    ];

    final q = _search.trim().toLowerCase();
    final filtered = q.isEmpty
        ? categories
        : categories
            .where((c) =>
                c.title.toLowerCase().contains(q) ||
                c.subtitle.toLowerCase().contains(q) ||
                c.keywords.toLowerCase().contains(q))
            .toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'Search settings...',
                prefixIcon: Icon(Icons.search_rounded, size: 18),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _search = v),
            ),
          ),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 36),
              itemCount: filtered.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, i) {
                final item = filtered[i];
                return Card(
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 8),
                    leading: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: cs.primaryContainer.withValues(alpha: 0.7),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(item.icon, color: cs.primary),
                    ),
                    title: Text(
                      item.title,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      item.subtitle,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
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
