import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';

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
        icon: LucideIcons.palette,
        title: 'Appearance & Theme',
        subtitle:
            'Dark mode, AMOLED, dynamic colors, accent palette, corner style & app icon',
        keywords: 'theme dark light amoled dynamic color icon radius density',
        page: const SettingsAppearancePage(),
      ),
      (
        icon: LucideIcons.panel_bottom,
        title: 'Navigation Studio & Home Layout',
        subtitle:
            'Customise bottom bar, top shortcuts, modules, labels & home sections',
        keywords: 'navigation studio bar pill labels tabs order home sections',
        page: const NavigationStudioPage(),
      ),
      (
        icon: LucideIcons.sparkles,
        title: 'AI Assistant (BYOK)',
        subtitle: 'Gemini / OpenAI API key, model selection & connection test',
        keywords: 'ai gemini openai api key model assistant',
        page: const SettingsAiPage(),
      ),
      (
        icon: LucideIcons.globe,
        title: 'Time, Region & Units',
        subtitle: 'Timezone, display currency symbol & week start day',
        keywords: 'timezone currency rupee dollar week start',
        page: const SettingsRegionPage(),
      ),
      (
        icon: LucideIcons.lock,
        title: 'Privacy & Security',
        subtitle: 'App lock PIN, MithOS password & biometric unlock',
        keywords: 'privacy security pin password biometric lock',
        page: const SettingsPrivacyPage(),
      ),
      (
        icon: LucideIcons.cloud_upload,
        title: 'MithDB Cloud Sync, Backups & Updates',
        subtitle: 'NeonDB cloud sync, ZIP backups & GitHub APK updates',
        keywords: 'backup restore sync cloud update apk github release',
        page: const SettingsDataUpdatesPage(),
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
                prefixIcon: Icon(LucideIcons.search, size: 18),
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
