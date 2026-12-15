import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../../app/theme/mithpoint_theme.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/services/preferences_service.dart';
import '../../../core/services/timezone_service.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _busyBackup = false;

  @override
  Widget build(BuildContext context) {
    final prefs = ref.watch(preferencesServiceProvider);
    final themeMode = ref.watch(themeModeProvider);
    final dynamicColor = ref.watch(useDynamicColorProvider);
    final seedColor = ref.watch(seedColorProvider);
    final tzName = ref.watch(timezoneProvider);
    final disabledModules = ref.watch(disabledJournalModulesProvider);
    final homeSections = ref.watch(homeSectionsProvider);
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          _SectionTitle('Appearance (Material You)'),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.brightness_6_rounded),
                  title: const Text('Theme'),
                  trailing: DropdownButton<ThemeMode>(
                    value: themeMode,
                    underline: const SizedBox.shrink(),
                    items: const [
                      DropdownMenuItem(
                          value: ThemeMode.light, child: Text('Light')),
                      DropdownMenuItem(
                          value: ThemeMode.dark, child: Text('Dark')),
                      DropdownMenuItem(
                          value: ThemeMode.system, child: Text('System')),
                    ],
                    onChanged: (m) async {
                      if (m == null) return;
                      await prefs.setThemeMode(m);
                      ref.read(themeModeProvider.notifier).state = m;
                    },
                  ),
                ),
                SwitchListTile(
                  secondary: const Icon(Icons.wallpaper_rounded),
                  title: const Text('Dynamic Wallpaper Color'),
                  subtitle: const Text('Use Android system wallpaper colors'),
                  value: dynamicColor,
                  onChanged: (v) async {
                    await prefs.setUseDynamicColor(v);
                    ref.read(useDynamicColorProvider.notifier).state = v;
                  },
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                  child: Row(
                    children: [
                      const Text('Fallback Seed Color',
                          style: TextStyle(fontSize: 13)),
                      const Spacer(),
                      for (final hex in MithPointTheme.seedPalette)
                        GestureDetector(
                          onTap: () async {
                            await prefs.setSeedColorValue(hex);
                            ref.read(seedColorProvider.notifier).state = hex;
                          },
                          child: Container(
                            width: 26,
                            height: 26,
                            margin: const EdgeInsets.only(left: 6),
                            decoration: BoxDecoration(
                              color: Color(hex),
                              shape: BoxShape.circle,
                              border: seedColor == hex
                                  ? Border.all(color: cs.onSurface, width: 2.5)
                                  : null,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _SectionTitle('Time & Region'),
          Card(
            child: ListTile(
              leading: const Icon(Icons.public_rounded),
              title: const Text('Timezone'),
              subtitle: Text(tzName),
              trailing: DropdownButton<String>(
                value: TimezoneService.commonTimezones.contains(tzName)
                    ? tzName
                    : TimezoneService.defaultTimezone,
                underline: const SizedBox.shrink(),
                items: TimezoneService.commonTimezones
                    .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                    .toList(),
                onChanged: (v) async {
                  if (v == null) return;
                  await prefs.setTimezone(v);
                  ref.read(timezoneProvider.notifier).state = v;
                  ref.read(selectedDateKeyProvider.notifier).state =
                      TimezoneService.instance.todayKey();
                },
              ),
            ),
          ),
          const SizedBox(height: 16),
          _SectionTitle('Journal Automatic Activity'),
          Card(
            child: Column(
              children: [
                for (final item in const [
                  ('finance', 'Finance Transactions'),
                  ('habits', 'Habit Completions'),
                  ('tasks', 'Completed Tasks'),
                  ('focus', 'Focus Sessions'),
                  ('calendar', 'Google Calendar Events'),
                ])
                  SwitchListTile(
                    title: Text(item.$2),
                    value: !disabledModules.contains(item.$1),
                    onChanged: (enabled) async {
                      await prefs.setJournalModuleEnabled(item.$1, enabled);
                      ref.read(disabledJournalModulesProvider.notifier).state =
