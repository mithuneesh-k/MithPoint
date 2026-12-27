import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:share_plus/share_plus.dart';

import '../../../app/theme/mithpoint_theme.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/services/ai_service.dart';
import '../../../core/services/app_icon_service.dart';
import '../../../core/services/app_update_service.dart';
import '../../../core/services/mithdb_sync_service.dart';
import '../../../core/services/preferences_service.dart';
import '../../../core/services/timezone_service.dart';
import '../../ai/presentation/ai_assistant_sheet.dart';
import '../../data_management/presentation/data_management_screen.dart';

class SettingsSectionTitle extends StatelessWidget {
  const SettingsSectionTitle(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        text,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: Theme.of(context).colorScheme.primary,
            ),
      ),
    );
  }
}

/// 1. Appearance, Theme & App Launcher Icon
class SettingsAppearancePage extends ConsumerStatefulWidget {
  const SettingsAppearancePage({super.key});

  @override
  ConsumerState<SettingsAppearancePage> createState() =>
      _SettingsAppearancePageState();
}

class _SettingsAppearancePageState
    extends ConsumerState<SettingsAppearancePage> {
  MithPointAppIcon _currentIcon = MithPointAppIcon.blue;

  @override
  void initState() {
    super.initState();
    AppIconService.instance.getCurrentIcon().then((icon) {
      if (mounted) setState(() => _currentIcon = icon);
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final prefs = ref.watch(preferencesServiceProvider);
    final themeMode = ref.watch(themeModeProvider);
    final dynamicColor = ref.watch(useDynamicColorProvider);
    final seedColor = ref.watch(seedColorProvider);
    final amoledDark = ref.watch(amoledDarkProvider);
    final cardRadius = ref.watch(cardRadiusProvider);
    final compactDensity = ref.watch(compactDensityProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Appearance & Theme')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
        children: [
          const SettingsSectionTitle('App Launcher Icon'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: MithPointAppIcon.values.map((iconOpt) {
                  final selected = _currentIcon == iconOpt;
                  return Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () async {
                          await AppIconService.instance.setIcon(iconOpt);
                          if (!mounted) return;
                          setState(() => _currentIcon = iconOpt);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'App icon switched to ${iconOpt.label}. Launcher may take a moment to refresh.',
                              ),
                            ),
                          );
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              vertical: 12, horizontal: 8),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            color: selected
                                ? cs.primaryContainer.withValues(alpha: 0.45)
                                : Colors.transparent,
                            border: Border.all(
                              color: selected
                                  ? cs.primary
                                  : cs.outlineVariant.withValues(alpha: 0.4),
                              width: selected ? 2 : 1,
                            ),
                          ),
                          child: Column(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(14),
                                child: Image.asset(
                                  iconOpt.assetPath,
                                  width: 56,
                                  height: 56,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                iconOpt.label,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: selected
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: selected ? cs.primary : cs.onSurface,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
          const SizedBox(height: 16),
          const SettingsSectionTitle('Theme & Colors'),
          Card(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Theme Mode',
                          style: TextStyle(fontWeight: FontWeight.w600)),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: SegmentedButton<ThemeMode>(
                          showSelectedIcon: false,
                          segments: const [
                            ButtonSegment(
                              value: ThemeMode.system,
                              label: Text('System'),
                              icon: Icon(LucideIcons.sun_moon,
                                  size: 16),
                            ),
                            ButtonSegment(
                              value: ThemeMode.light,
                              label: Text('Light'),
                              icon: Icon(LucideIcons.sun, size: 16),
                            ),
                            ButtonSegment(
                              value: ThemeMode.dark,
                              label: Text('Dark'),
                              icon: Icon(LucideIcons.moon, size: 16),
                            ),
                          ],
                          selected: {themeMode},
                          onSelectionChanged: (s) async {
                            final m = s.first;
                            await prefs.setThemeMode(m);
                            ref.read(themeModeProvider.notifier).state = m;
                          },
                        ),
                      ),
                    ],
                  ),
                ),
                SwitchListTile(
                  secondary: const Icon(LucideIcons.contrast),
                  title: const Text('AMOLED Pure Black'),
                  subtitle: const Text('True black surfaces in Dark mode'),
                  value: amoledDark,
                  onChanged: (v) async {
                    await prefs.setAmoledDark(v);
                    ref.read(amoledDarkProvider.notifier).state = v;
                  },
                ),
                SwitchListTile(
                  secondary: const Icon(LucideIcons.wallpaper),
                  title: const Text('Dynamic Wallpaper Color'),
                  subtitle: const Text('Adapt colors to Android wallpaper'),
                  value: dynamicColor,
                  onChanged: (v) async {
                    await prefs.setUseDynamicColor(v);
                    ref.read(useDynamicColorProvider.notifier).state = v;
                  },
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Accent Color',
                          style: TextStyle(
                              fontSize: 13, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final hex in MithPointTheme.seedPalette)
                            GestureDetector(
                              onTap: () async {
                                await prefs.setSeedColorValue(hex);
                                ref.read(seedColorProvider.notifier).state =
                                    hex;
                              },
                              child: Container(
                                width: 32,
                                height: 32,
                                decoration: BoxDecoration(
                                  color: Color(hex),
                                  shape: BoxShape.circle,
                                  border: seedColor == hex
                                      ? Border.all(
                                          color: cs.onSurface, width: 2.5)
                                      : null,
                                ),
                                child: seedColor == hex
                                    ? const Icon(LucideIcons.check,
                                        size: 16, color: Colors.white)
                                    : null,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const SettingsSectionTitle('Surfaces & Density'),
          Card(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Card Corner Style',
                          style: TextStyle(
                              fontSize: 13, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: SegmentedButton<double>(
                          showSelectedIcon: false,
                          segments: const [
                            ButtonSegment(value: 14.0, label: Text('Sharp')),
                            ButtonSegment(
                                value: 22.0, label: Text('Balanced')),
                            ButtonSegment(value: 28.0, label: Text('Rounded')),
                          ],
                          selected: {cardRadius},
                          onSelectionChanged: (s) async {
                            final r = s.first;
                            await prefs.setCardRadius(r);
                            ref.read(cardRadiusProvider.notifier).state = r;
                          },
                        ),
                      ),
                    ],
                  ),
                ),
                SwitchListTile(
                  secondary: const Icon(LucideIcons.grip),
                  title: const Text('Compact Interface Density'),
                  subtitle: const Text('Fit more rows on screen'),
                  value: compactDensity,
                  onChanged: (v) async {
                    await prefs.setCompactDensity(v);
                    ref.read(compactDensityProvider.notifier).state = v;
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 2. Navigation Bar & Home Layout
class SettingsNavigationHomePage extends ConsumerWidget {
  const SettingsNavigationHomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(preferencesServiceProvider);
    final floatingNav = ref.watch(navBarFloatingProvider);
    final labelMode = ref.watch(navLabelModeProvider);
    final tabOrder = ref.watch(navTabOrderProvider);
    final journalFab = ref.watch(journalFabVisibleProvider);
    final homeSections = ref.watch(homeSectionsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Navigation & Home Layout')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
        children: [
          const SettingsSectionTitle('Navigation Bar'),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  secondary: const Icon(LucideIcons.panel_bottom),
                  title: const Text('Floating Pill Navigation Bar'),
                  subtitle:
                      const Text('Jotsy-style glossy floating bottom bar'),
                  value: floatingNav,
                  onChanged: (v) async {
                    await prefs.setNavBarFloating(v);
                    ref.read(navBarFloatingProvider.notifier).state = v;
                  },
                ),
                SwitchListTile(
                  secondary: const Icon(LucideIcons.notebook_pen),
                  title: const Text('Floating Today\'s Journal Button'),
                  subtitle: const Text(
                      'Separate floating button right next to the nav bar'),
                  value: journalFab,
                  onChanged: (v) async {
                    await prefs.setJournalFabVisible(v);
                    ref.read(journalFabVisibleProvider.notifier).state = v;
                  },
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Navigation Labels',
                          style: TextStyle(
                              fontSize: 13, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: SegmentedButton<String>(
                          showSelectedIcon: false,
                          segments: const [
                            ButtonSegment(
                                value: 'always', label: Text('Show All')),
                            ButtonSegment(
                                value: 'selected', label: Text('Selected')),
                            ButtonSegment(
                                value: 'hide', label: Text('Hide Labels')),
                          ],
                          selected: {labelMode},
                          onSelectionChanged: (s) async {
                            final m = s.first;
                            await prefs.setNavLabelMode(m);
                            ref.read(navLabelModeProvider.notifier).state = m;
                          },
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Visible Tabs (Home & More always shown)',
                          style: TextStyle(
                              fontSize: 12.5, fontWeight: FontWeight.w600),
                        ),
                      ),
                      TextButton(
                        onPressed: () async {
                          await prefs
                              .setNavTabOrder(PreferencesService.defaultNavTabs);
                          ref.read(navTabOrderProvider.notifier).state =
                              PreferencesService.defaultNavTabs;
                        },
                        child: const Text('Reset'),
                      ),
                    ],
                  ),
                ),
                for (final tab in const ['finance', 'habits', 'journal'])
                  SwitchListTile(
                    dense: true,
                    title: Text(tab[0].toUpperCase() + tab.substring(1)),
                    value: tabOrder.contains(tab),
                    onChanged: (v) async {
                      final next = List<String>.from(tabOrder);
                      if (v && !next.contains(tab)) {
                        final moreIdx = next.indexOf('more');
                        if (moreIdx >= 0) {
                          next.insert(moreIdx, tab);
                        } else {
                          next.add(tab);
                        }
                      } else if (!v) {
                        next.remove(tab);
                      }
                      await prefs.setNavTabOrder(next);
                      ref.read(navTabOrderProvider.notifier).state = next;
                    },
                  ),
                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Tab Order',
                        style: TextStyle(
                            fontSize: 12.5, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 4),
                      for (int i = 0; i < tabOrder.length; i++)
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            tabOrder[i][0].toUpperCase() +
                                tabOrder[i].substring(1),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: const Icon(LucideIcons.arrow_up,
                                    size: 18),
                                onPressed: i == 0
                                    ? null
                                    : () async {
                                        final next =
                                            List<String>.from(tabOrder);
                                        final item = next.removeAt(i);
                                        next.insert(i - 1, item);
                                        await prefs.setNavTabOrder(next);
                                        ref
                                            .read(navTabOrderProvider.notifier)
                                            .state = next;
                                      },
                              ),
                              IconButton(
                                icon: const Icon(LucideIcons.arrow_down,
                                    size: 18),
                                onPressed: i == tabOrder.length - 1
                                    ? null
                                    : () async {
                                        final next =
                                            List<String>.from(tabOrder);
                                        final item = next.removeAt(i);
                                        next.insert(i + 1, item);
                                        await prefs.setNavTabOrder(next);
                                        ref
                                            .read(navTabOrderProvider.notifier)
                                            .state = next;
                                      },
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const SettingsSectionTitle('Home Screen Sections'),
          Card(
            child: Column(
              children: [
                for (final sec in PreferencesService.defaultHomeSections)
                  SwitchListTile(
                    title: Text(sec[0].toUpperCase() + sec.substring(1)),
                    value: homeSections.contains(sec),
                    onChanged: (v) async {
                      final next = List<String>.from(homeSections);
                      if (v && !next.contains(sec)) {
                        next.add(sec);
                      } else if (!v) {
                        next.remove(sec);
                      }
                      await prefs.setHomeSections(next);
                      ref.read(homeSectionsProvider.notifier).state = next;
                    },
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 3. AI Assistant (BYOK)
class SettingsAiPage extends ConsumerStatefulWidget {
  const SettingsAiPage({super.key});

  @override
  ConsumerState<SettingsAiPage> createState() => _SettingsAiPageState();
}

class _SettingsAiPageState extends ConsumerState<SettingsAiPage> {
  AiProviderType _aiProvider = AiProviderType.gemini;
  final _aiKeyCtrl = TextEditingController();
  final _aiModelCtrl = TextEditingController();
  final _aiBaseUrlCtrl = TextEditingController();
  bool _aiHasKey = false;
  bool _aiTesting = false;

  @override
  void initState() {
    super.initState();
    ref.read(aiServiceProvider).loadConfig().then((cfg) {
      if (!mounted) return;
      setState(() {
        _aiProvider = cfg.provider;
        _aiModelCtrl.text = cfg.model;
        _aiBaseUrlCtrl.text = cfg.baseUrl;
        _aiHasKey = cfg.hasApiKey;
      });
    });
  }

  @override
  void dispose() {
    _aiKeyCtrl.dispose();
    _aiModelCtrl.dispose();
    _aiBaseUrlCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Mitty (AI Assistant)')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
        children: [
          const SettingsSectionTitle('Bring Your Own API Key'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DropdownButtonFormField<AiProviderType>(
                    value: _aiProvider,
                    decoration: const InputDecoration(
                      labelText: 'AI Provider',
                      prefixIcon: Icon(LucideIcons.sparkles),
                    ),
                    items: AiProviderType.values
                        .map((p) =>
                            DropdownMenuItem(value: p, child: Text(p.label)))
                        .toList(),
                    onChanged: (p) {
                      if (p == null) return;
                      setState(() {
                        _aiProvider = p;
                        _aiModelCtrl.text = p.defaultModel;
                      });
                    },
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _aiKeyCtrl,
                    obscureText: true,
                    decoration: InputDecoration(
                      labelText: _aiHasKey
                          ? 'API Key (Saved securely — enter to replace)'
                          : 'Paste Your API Key',
                      prefixIcon: const Icon(LucideIcons.key_round),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _aiModelCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Model Name',
                      prefixIcon: Icon(LucideIcons.cpu),
                    ),
                  ),
                  if (_aiProvider == AiProviderType.openai) ...[
                    const SizedBox(height: 10),
                    TextField(
                      controller: _aiBaseUrlCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Custom Base URL (Optional)',
                        hintText:
                            'https://api.openai.com/v1/chat/completions',
                        prefixIcon: Icon(LucideIcons.link),
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _aiTesting
                              ? null
                              : () async {
                                  setState(() => _aiTesting = true);
                                  final svc = ref.read(aiServiceProvider);
                                  try {
                                    await svc.saveConfig(
                                      provider: _aiProvider,
                                      apiKey: _aiKeyCtrl.text,
                                      model: _aiModelCtrl.text,
                                      baseUrl: _aiBaseUrlCtrl.text,
                                    );
                                    final cfg = await svc.loadConfig();
                                    final reply = await svc.testConnection();
                                    if (!mounted) return;
                                    setState(() {
                                      _aiHasKey = cfg.hasApiKey;
                                      _aiKeyCtrl.clear();
                                    });
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                          content: Text('Connected: $reply')),
                                    );
                                  } catch (e) {
                                    if (!mounted) return;
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text('$e')),
                                    );
                                  } finally {
                                    if (mounted) {
                                      setState(() => _aiTesting = false);
                                    }
                                  }
                                },
                          icon: const Icon(LucideIcons.circle_check,
                              size: 18),
                          label: Text(_aiTesting ? 'Testing...' : 'Save & Test'),
                        ),
                      ),
                      if (_aiHasKey) ...[
                        const SizedBox(width: 8),
                        OutlinedButton(
                          onPressed: () async {
                            await ref.read(aiServiceProvider).clearApiKey();
                            if (!mounted) return;
                            setState(() => _aiHasKey = false);
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text('AI API key removed')),
                            );
                          },
                          child: const Text('Clear'),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 4. Time, Region & Units
class SettingsRegionPage extends ConsumerWidget {
  const SettingsRegionPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(preferencesServiceProvider);
    final currencySymbol = ref.watch(currencySymbolProvider);
    final weekStartDay = ref.watch(weekStartDayProvider);
    final tzName = ref.watch(timezoneProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Time, Region & Units')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
        children: [
          const SettingsSectionTitle('Localization'),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(LucideIcons.globe),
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
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(LucideIcons.indian_rupee),
                  title: const Text('Display Currency'),
                  trailing: DropdownButton<String>(
                    value: currencySymbol,
                    underline: const SizedBox.shrink(),
                    items: const [
                      DropdownMenuItem(value: '₹', child: Text('₹ (INR)')),
                      DropdownMenuItem(value: '\$', child: Text('\$ (USD)')),
                      DropdownMenuItem(value: '€', child: Text('€ (EUR)')),
                      DropdownMenuItem(value: '£', child: Text('£ (GBP)')),
                      DropdownMenuItem(value: '¥', child: Text('¥ (JPY)')),
                    ],
                    onChanged: (v) async {
                      if (v == null) return;
                      await prefs.setCurrencySymbol(v);
                      ref.read(currencySymbolProvider.notifier).state = v;
                    },
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(LucideIcons.calendar_range),
                  title: const Text('Week Starts On'),
                  trailing: DropdownButton<int>(
                    value: weekStartDay,
                    underline: const SizedBox.shrink(),
                    items: const [
                      DropdownMenuItem(value: 1, child: Text('Monday')),
                      DropdownMenuItem(value: 7, child: Text('Sunday')),
                      DropdownMenuItem(value: 6, child: Text('Saturday')),
                    ],
                    onChanged: (v) async {
                      if (v == null) return;
                      await prefs.setWeekStartDay(v);
                      ref.read(weekStartDayProvider.notifier).state = v;
                    },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 5. Journal & Automatic Activity
class SettingsJournalPage extends ConsumerWidget {
  const SettingsJournalPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(preferencesServiceProvider);
    final disabledModules = ref.watch(disabledJournalModulesProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Journal & Activity Feed')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
        children: [
          const SettingsSectionTitle('Automatic Daily Activity'),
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
                          prefs.disabledJournalModules;
                    },
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 6. Privacy & Security
class SettingsPrivacyPage extends ConsumerStatefulWidget {
  const SettingsPrivacyPage({super.key});

  @override
  ConsumerState<SettingsPrivacyPage> createState() =>
      _SettingsPrivacyPageState();
}

class _SettingsPrivacyPageState extends ConsumerState<SettingsPrivacyPage> {
  bool _linkedBio = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(() async {
      final sec = ref.read(securityServiceProvider);
      final prefs = ref.read(preferencesServiceProvider);
      final linked = await sec.isBiometricLinked();
      if (mounted) {
        setState(() => _linkedBio = prefs.biometricEnabled && linked);
      }
    });
  }

  Future<void> _linkBiometricsWithDbPassword(BuildContext context) async {
    final sec = ref.read(securityServiceProvider);
    final prefs = ref.read(preferencesServiceProvider);
    final syncSvc = ref.read(mithDbSyncServiceProvider);

    final canBio = await sec.canUseBiometrics();
    if (!canBio) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
                'No fingerprint or face biometrics enrolled on this device yet.'),
          ),
        );
      }
      return;
    }

    if (!context.mounted) return;
    final pwCtrl = TextEditingController();
    final pw = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Link Biometrics to MithDB'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Enter your main MithDB database password to link biometrics. Note: MithPoint will still require your MithDB password once every week.',
              style: TextStyle(fontSize: 12.5),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: pwCtrl,
              obscureText: true,
              autofocus: true,
              decoration:
                  const InputDecoration(labelText: 'Main MithDB Password'),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, pwCtrl.text.trim()),
            child: const Text('Verify & Link'),
          ),
        ],
      ),
    );
    pwCtrl.dispose();
    if (pw == null || pw.isEmpty) return;

    final authRes = await syncSvc.authenticateWithPasswordDetailed(pw);
    var pwValid = authRes.ok;
    if (pwValid) {
      await sec.cachePassword(pw);
    } else if (!authRes.serverRejected) {
      pwValid = await sec.verifyOfflinePassword(pw);
    }
    if (!pwValid) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(authRes.error ?? 'Incorrect MithDB database password.'),
          ),
        );
      }
      return;
    }

    final bioOk = await sec.authenticateBiometric();
    if (!bioOk) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Biometric scan cancelled or failed. Not linked.')),
        );
      }
      return;
    }

    await sec.setBiometricLinked(true);
    await prefs.setBiometricEnabled(true);
    if (mounted) {
      setState(() => _linkedBio = true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Biometrics linked cleanly with MithDB password!')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final prefs = ref.watch(preferencesServiceProvider);
    final syncSvc = ref.watch(mithDbSyncServiceProvider);
    final cs = Theme.of(context).colorScheme;
    final weekOk = syncSvc.isWeeklyPasswordVerifiedSync;

    return Scaffold(
      appBar: AppBar(title: const Text('Privacy & Security')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Icon(
                    weekOk ? LucideIcons.shield_check : LucideIcons.key_round,
                    color: weekOk ? const Color(0xFF16A34A) : cs.error,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          weekOk
                              ? 'Weekly MithDB Access Active'
                              : 'Weekly DB Password Required',
                          style: const TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 14),
                        ),
                        Text(
                          'Week starting ${syncSvc.currentWeekKey} • Re-verifies every Monday',
                          style: TextStyle(
                              fontSize: 12, color: cs.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: () async {
                      await syncSvc.invalidateWeeklySession();
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                              content: Text(
                                  'Weekly session cleared. Re-enter DB password on next lock.')),
                        );
                        setState(() {});
                      }
                    },
                    child: const Text('Lock Now'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          const SettingsSectionTitle('MithOS Security Gate'),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  secondary: const Icon(LucideIcons.lock),
                  title: const Text('App Lock on Launch'),
                  subtitle: const Text(
                      'Lock after backgrounding; weekly DB password always enforced'),
                  value: prefs.appLockEnabled,
                  onChanged: (v) async {
                    await prefs.setAppLockEnabled(v);
                    setState(() {});
                  },
                ),
                const Divider(height: 1),
                SwitchListTile(
                  secondary: const Icon(LucideIcons.fingerprint_pattern),
                  title: const Text('Biometric Unlock (Linked to DB)'),
                  subtitle: Text(_linkedBio
                      ? 'Linked to MithDB password (within active weekly check)'
                      : 'Tap to verify MithDB password and enroll device biometrics'),
                  value: _linkedBio,
                  onChanged: (v) async {
                    if (v) {
                      await _linkBiometricsWithDbPassword(context);
                    } else {
                      await ref
                          .read(securityServiceProvider)
                          .setBiometricLinked(false);
                      await prefs.setBiometricEnabled(false);
                      if (mounted) setState(() => _linkedBio = false);
                    }
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(LucideIcons.circle_question_mark),
                  title: const Text('Personal Security Questions'),
                  subtitle: const Text(
                      'Secondary daily verification during already-unlocked week'),
                  trailing: const Icon(LucideIcons.chevron_right),
                  onTap: () => _configureSecurityQuestions(context),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(LucideIcons.hash),
                  title: const Text('Set / Change Quick PIN'),
                  subtitle: const Text('Optional 4–6 digit offline PIN'),
                  trailing: const Icon(LucideIcons.chevron_right),
                  onTap: () => _promptSetPin(context),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _configureSecurityQuestions(BuildContext context) async {
    final sec = ref.read(securityServiceProvider);
    final existing = await sec.getSecurityQuestions();
    if (!context.mounted) return;
    final q1Ctrl = TextEditingController(text: existing.question1);
    final a1Ctrl = TextEditingController();
    final q2Ctrl = TextEditingController(text: existing.question2);
    final a2Ctrl = TextEditingController();

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Personal Security Questions'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: q1Ctrl,
                decoration: const InputDecoration(labelText: 'Question 1'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: a1Ctrl,
                decoration: const InputDecoration(labelText: 'Answer 1'),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: q2Ctrl,
                decoration: const InputDecoration(labelText: 'Question 2'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: a2Ctrl,
                decoration: const InputDecoration(labelText: 'Answer 2'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              if (q1Ctrl.text.trim().isEmpty ||
                  a1Ctrl.text.trim().isEmpty ||
                  q2Ctrl.text.trim().isEmpty ||
                  a2Ctrl.text.trim().isEmpty) {
                return;
              }
              await sec.setSecurityQuestions(
                question1: q1Ctrl.text,
                answer1: a1Ctrl.text,
                question2: q2Ctrl.text,
                answer2: a2Ctrl.text,
              );
              if (ctx.mounted) {
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                      content: Text('Personal security questions saved')),
                );
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Future<bool> _promptSetPin(BuildContext context) async {
    final pinCtrl = TextEditingController();
    final sec = ref.read(securityServiceProvider);
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Set App PIN'),
        content: TextField(
          controller: pinCtrl,
          keyboardType: TextInputType.number,
          obscureText: true,
          maxLength: 6,
          decoration: const InputDecoration(labelText: '4–6 digit PIN'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              if (pinCtrl.text.trim().length < 4) return;
              await sec.setPin(pinCtrl.text.trim());
              if (ctx.mounted) Navigator.pop(ctx, true);
            },
            child: const Text('Save PIN'),
          ),
        ],
      ),
    );
    return result ?? false;
  }
}

/// 7. Data, Backups & App Updates
class SettingsDataUpdatesPage extends ConsumerStatefulWidget {
  const SettingsDataUpdatesPage({super.key});

  @override
  ConsumerState<SettingsDataUpdatesPage> createState() =>
      _SettingsDataUpdatesPageState();
}

class _SettingsDataUpdatesPageState
    extends ConsumerState<SettingsDataUpdatesPage> {
  bool _busyBackup = false;
  bool _busySync = false;
  bool _checkingUpdate = false;
  bool _hasMithDbSession = false;
  String? _syncStatusMsg;

  @override
  void initState() {
    super.initState();
    Future.microtask(_refreshSyncSession);
  }

  Future<void> _refreshSyncSession() async {
    final has = await ref.read(mithDbSyncServiceProvider).hasSession();
    if (mounted) setState(() => _hasMithDbSession = has);
  }

  @override
  Widget build(BuildContext context) {
    final prefs = ref.watch(preferencesServiceProvider);
    final syncSvc = ref.watch(mithDbSyncServiceProvider);
    final lastSynced = syncSvc.lastSyncedAt;
    return Scaffold(
      appBar: AppBar(title: const Text('Data, Backups & Updates')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
        children: [
          const SettingsSectionTitle('MithDB Cloud Sync'),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: Icon(
                    _hasMithDbSession
                        ? LucideIcons.cloud_check
                        : LucideIcons.lock,
                    color: _hasMithDbSession ? Colors.green : null,
                  ),
                  title: Text(
                    _hasMithDbSession
                        ? 'MithDB Unlocked (${syncSvc.connectedEmail ?? 'MithOS'})'
                        : 'Unlock MithDB with MithOS Password',
                  ),
                  subtitle: Text(
                    _syncStatusMsg ??
                        (lastSynced != null
                            ? 'Last synced: ${lastSynced.toLocal().toString().split('.').first} • Weekly lock active'
                            : 'Required once per week (resets every Monday)'),
                  ),
                  trailing: _busySync
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(LucideIcons.chevron_right),
                  onTap: _busySync
                      ? null
                      : () => _hasMithDbSession
                          ? _runCloudSync(force: true)
                          : _connectMithDbPassword(),
                ),
                if (_hasMithDbSession) ...[
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(LucideIcons.refresh_ccw),
                    title: const Text('Sync Now'),
                    subtitle: Text(syncSvc.baseUrl),
                    onTap: _busySync ? null : () => _runCloudSync(force: true),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(LucideIcons.key_round),
                    title: const Text('Set / Change MithOS Password'),
                    subtitle: const Text('Shared across MithPoint & MithHQ'),
                    onTap: _busySync ? null : _setMithDbPassword,
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(LucideIcons.log_out),
                    title: const Text('Disconnect MithDB Session'),
                    onTap: _busySync ? null : _disconnectMithDb,
                  ),
                ],
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(LucideIcons.globe),
                  title: const Text('MithHQ Web Client'),
                  subtitle: const Text('Synced 1:1 with MithPoint via MithDB'),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(LucideIcons.server),
                  title: const Text('MithDB Server URL'),
                  subtitle: Text(syncSvc.baseUrl),
                  trailing: const Icon(LucideIcons.pencil, size: 18),
                  onTap: _editSyncUrl,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const SettingsSectionTitle('App Updates'),
          Card(
            child: ListTile(
              leading: const Icon(LucideIcons.download),
              title: const Text('Check for MithPoint Updates'),
              subtitle: const Text(
                  'Checks GitHub Releases & installs APK in-app'),
              trailing: _checkingUpdate
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(LucideIcons.chevron_right),
              onTap: _checkingUpdate ? null : _checkUpdate,
            ),
          ),
          const SizedBox(height: 16),
          const SettingsSectionTitle('Data Management & Backups'),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(LucideIcons.arrow_up_down),
                  title: const Text('Data Management (Import & Export A–Z)'),
                  subtitle: const Text('JSON, CSV, ICS, VCF, Markdown & Text'),
                  trailing: const Icon(LucideIcons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                        builder: (_) => const DataManagementScreen()),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(LucideIcons.database_backup),
                  title: const Text('Create Offline ZIP Backup'),
                  subtitle: Text(
                    prefs.lastBackupStatus != null
                        ? '${prefs.lastBackupStatus} (${prefs.lastBackupAt?.split('T').first ?? ''})'
                        : 'Full SQLite + attachments archive',
                  ),
                  trailing: _busyBackup
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(LucideIcons.chevron_right),
                  onTap: _busyBackup ? null : () => _createBackup(context),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(LucideIcons.rotate_ccw),
                  title: const Text('Restore from ZIP Backup'),
                  subtitle: const Text('Validates archive before restoring'),
                  trailing: const Icon(LucideIcons.chevron_right),
                  onTap: _busyBackup ? null : () => _restoreBackup(context),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _checkUpdate() async {
    setState(() => _checkingUpdate = true);
    try {
      final info = await AppUpdateService.instance.checkForUpdate();
      if (!mounted) return;
      if (info == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('You are on the latest version!')),
        );
      } else {
        await AppUpdateService.showUpdateDialog(context, info);
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Update check failed: $e')),
      );
    } finally {
      if (mounted) setState(() => _checkingUpdate = false);
    }
  }

  Future<void> _createBackup(BuildContext context) async {
    setState(() => _busyBackup = true);
    try {
      final res = await ref.read(backupServiceProvider).createBackupZip();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(
                  'Backup created (${(res.sizeBytes / 1024).toStringAsFixed(1)} KB)')),
        );
      }
      await Share.shareXFiles([XFile(res.filePath)],
          text: 'MithPoint Backup Archive');
    } finally {
      if (mounted) setState(() => _busyBackup = false);
    }
  }

  Future<void> _restoreBackup(BuildContext context) async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['zip'],
    );
    if (picked == null || picked.files.single.path == null) return;

    final path = picked.files.single.path!;
    final backupSvc = ref.read(backupServiceProvider);
    final validation = await backupSvc.validateBackupZip(path);
    if (!context.mounted) return;

    if (!validation.isValid) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(validation.message)),
      );
      return;
    }

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Confirm Restore'),
        content: Text(
          '${validation.message}\nAttachments: ${validation.attachmentCount}\n\nRestoring will replace current local data.',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Restore'),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    setState(() => _busyBackup = true);
    try {
      await backupSvc.restoreFromBackupZip(path);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Backup restored! Restart MithPoint to reload DB.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busyBackup = false);
    }
  }

  Future<void> _connectMithDbGoogle() async {
    setState(() {
      _busySync = true;
      _syncStatusMsg = 'Signing in with Google & waking server...';
    });
    try {
      final googleSignIn = GoogleSignIn(
        serverClientId: MithDbSyncService.googleServerClientId,
        scopes: const ['email'],
      );
      final account = await googleSignIn.signIn();
      if (account == null) {
        if (mounted) setState(() => _syncStatusMsg = 'Sign-in cancelled.');
        return;
      }
      final syncSvc = ref.read(mithDbSyncServiceProvider);
      await syncSvc.wakeServer();
      final ok = await syncSvc.authenticateWithGoogle(account);
      if (!ok) {
        if (mounted) {
          setState(() => _syncStatusMsg =
              'Auth failed — verify ALLOWED_EMAIL & GOOGLE_CLIENT_IDS on Render.');
        }
        return;
      }
      await _refreshSyncSession();
      await _runCloudSync(force: true);
    } catch (e) {
      if (mounted) setState(() => _syncStatusMsg = 'Connection error: $e');
    } finally {
      if (mounted) setState(() => _busySync = false);
    }
  }

  Future<void> _runCloudSync({bool force = false}) async {
    setState(() {
      _busySync = true;
      _syncStatusMsg = 'Syncing deltas with MithDB...';
    });
    try {
      final res =
          await ref.read(mithDbSyncServiceProvider).syncNow(force: force);
      if (mounted) {
        setState(() => _syncStatusMsg = res.message ?? res.state.name);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(res.message ?? 'Sync finished.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busySync = false);
    }
  }

  Future<void> _disconnectMithDb() async {
    await ref.read(mithDbSyncServiceProvider).signOut();
    await _refreshSyncSession();
    if (mounted) {
      setState(() => _syncStatusMsg = 'Disconnected from MithDB.');
    }
  }

  Future<void> _connectMithDbPassword() async {
    final ctrl = TextEditingController();
    final pw = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Unlock MithDB'),
        content: TextField(
          controller: ctrl,
          obscureText: true,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Password'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('Unlock'),
          ),
        ],
      ),
    );
    if (pw == null || pw.isEmpty) return;

    setState(() {
      _busySync = true;
      _syncStatusMsg = 'Verifying password with MithDB...';
    });
    try {
      final ok = await ref
          .read(mithDbSyncServiceProvider)
          .authenticateWithPassword(pw);
      if (!ok) {
        if (mounted) {
          setState(() {
            _busySync = false;
            _syncStatusMsg = 'Invalid password or server unreachable.';
          });
        }
        return;
      }
      await _refreshSyncSession();
      await _runCloudSync(force: true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busySync = false;
          _syncStatusMsg = 'Auth error: $e';
        });
      }
    }
  }

  Future<void> _setMithDbPassword() async {
    final ctrl = TextEditingController();
    final pw = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Set MithOS Password'),
        content: TextField(
          controller: ctrl,
          obscureText: true,
          autofocus: true,
          decoration:
              const InputDecoration(hintText: 'New password (min 6 chars)'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (pw == null || pw.length < 6) return;
    final ok =
        await ref.read(mithDbSyncServiceProvider).setUniversalPassword(pw);
    if (mounted) {
      setState(() {
        _syncStatusMsg = ok
            ? 'Password saved to MithDB (shared with MithHQ).'
            : 'Failed to save password.';
      });
    }
  }

  Future<void> _editSyncUrl() async {
    final syncSvc = ref.read(mithDbSyncServiceProvider);
    final ctrl = TextEditingController(text: syncSvc.baseUrl);
    final saved = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('MithDB Server URL'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(
            hintText: 'https://mithos-backend.onrender.com',
          ),
          keyboardType: TextInputType.url,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (saved == null || saved.isEmpty) return;
    await syncSvc.setBaseUrl(saved);
    if (mounted) setState(() {});
  }
}
