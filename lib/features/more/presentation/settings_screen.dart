import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../../app/theme/mithpoint_theme.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/services/ai_service.dart';
import '../../../core/services/app_icon_service.dart';
import '../../../core/services/preferences_service.dart';
import '../../../core/services/timezone_service.dart';
import '../../ai/presentation/ai_assistant_sheet.dart';
import '../../data_management/presentation/data_management_screen.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _busyBackup = false;
  MithPointAppIcon _currentIcon = MithPointAppIcon.blue;
  AiProviderType _aiProvider = AiProviderType.gemini;
  final _aiKeyCtrl = TextEditingController();
  final _aiModelCtrl = TextEditingController();
  final _aiBaseUrlCtrl = TextEditingController();
  bool _aiHasKey = false;
  bool _aiTesting = false;

  @override
  void initState() {
    super.initState();
    AppIconService.instance.getCurrentIcon().then((icon) {
      if (mounted) setState(() => _currentIcon = icon);
    });
    ref.read(aiServiceProvider).loadConfig().then((cfg) {
      if (mounted) {
        setState(() {
          _aiProvider = cfg.provider;
          _aiModelCtrl.text = cfg.model;
          _aiBaseUrlCtrl.text = cfg.baseUrl;
          _aiHasKey = cfg.hasApiKey;
        });
      }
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
    final prefs = ref.watch(preferencesServiceProvider);
    final themeMode = ref.watch(themeModeProvider);
    final dynamicColor = ref.watch(useDynamicColorProvider);
    final seedColor = ref.watch(seedColorProvider);
    final amoledDark = ref.watch(amoledDarkProvider);
    final cardRadius = ref.watch(cardRadiusProvider);
    final compactDensity = ref.watch(compactDensityProvider);
    final currencySymbol = ref.watch(currencySymbolProvider);
    final weekStartDay = ref.watch(weekStartDayProvider);
    final tzName = ref.watch(timezoneProvider);
    final disabledModules = ref.watch(disabledJournalModulesProvider);
    final homeSections = ref.watch(homeSectionsProvider);
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings & Customization')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 36),
        children: [
          _SectionTitle('App Launcher Icon'),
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
                          if (mounted) {
                            setState(() => _currentIcon = iconOpt);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'App icon switched to ${iconOpt.label}. Your launcher may take a moment to refresh.',
                                ),
                              ),
                            );
                          }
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
          _SectionTitle('Appearance & Theme'),
          Card(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Theme Mode',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: SegmentedButton<ThemeMode>(
                          showSelectedIcon: false,
                          segments: const [
                            ButtonSegment(
                              value: ThemeMode.system,
                              label: Text('System'),
                              icon: Icon(Icons.brightness_auto_rounded, size: 16),
                            ),
                            ButtonSegment(
                              value: ThemeMode.light,
                              label: Text('Light'),
                              icon: Icon(Icons.light_mode_rounded, size: 16),
                            ),
                            ButtonSegment(
                              value: ThemeMode.dark,
                              label: Text('Dark'),
                              icon: Icon(Icons.dark_mode_rounded, size: 16),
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
                  secondary: const Icon(Icons.contrast_rounded),
                  title: const Text('AMOLED Pure Black'),
                  subtitle: const Text('True black surfaces in Dark mode'),
                  value: amoledDark,
                  onChanged: (v) async {
                    await prefs.setAmoledDark(v);
                    ref.read(amoledDarkProvider.notifier).state = v;
                  },
                ),
                SwitchListTile(
                  secondary: const Icon(Icons.wallpaper_rounded),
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
                                ref.read(seedColorProvider.notifier).state = hex;
                              },
                              child: Container(
                                width: 30,
                                height: 30,
                                decoration: BoxDecoration(
                                  color: Color(hex),
                                  shape: BoxShape.circle,
                                  border: seedColor == hex
                                      ? Border.all(
                                          color: cs.onSurface, width: 2.5)
                                      : null,
                                ),
                                child: seedColor == hex
                                    ? const Icon(Icons.check,
                                        size: 16, color: Colors.white)
                                    : null,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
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
                            ButtonSegment(value: 22.0, label: Text('Balanced')),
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
                  secondary: const Icon(Icons.density_small_rounded),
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
          const SizedBox(height: 16),
          _SectionTitle('Time, Region & Units'),
          Card(
            child: Column(
              children: [
                ListTile(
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
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.currency_rupee_rounded),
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
                  leading: const Icon(Icons.calendar_view_week_rounded),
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
                          prefs.disabledJournalModules;
                    },
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _SectionTitle('Navigation Bar Customization'),
          Builder(builder: (context) {
            final floatingNav = ref.watch(navBarFloatingProvider);
            final labelMode = ref.watch(navLabelModeProvider);
            final tabOrder = ref.watch(navTabOrderProvider);
            return Card(
              child: Column(
                children: [
                  SwitchListTile(
                    secondary: const Icon(Icons.dock_rounded),
                    title: const Text('Floating Pill Navigation Bar'),
                    subtitle: const Text(
                        'Jotsy-style floating rounded bottom bar'),
                    value: floatingNav,
                    onChanged: (v) async {
                      await prefs.setNavBarFloating(v);
                      ref.read(navBarFloatingProvider.notifier).state = v;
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
                            await prefs.setNavTabOrder(
                                PreferencesService.defaultNavTabs);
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
                ],
              ),
            );
          }),
          const SizedBox(height: 16),
          _SectionTitle('AI Assistant (Bring Your Own API Key)'),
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
                      prefixIcon: Icon(Icons.auto_awesome_rounded),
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
                      prefixIcon: const Icon(Icons.key_rounded),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _aiModelCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Model Name',
                      prefixIcon: Icon(Icons.memory_rounded),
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
                        prefixIcon: Icon(Icons.link_rounded),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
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
                                    if (mounted) {
                                      setState(() {
                                        _aiHasKey = cfg.hasApiKey;
                                        _aiKeyCtrl.clear();
                                      });
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        SnackBar(
                                            content: Text(
                                                'Connected! AI replied: $reply')),
                                      );
                                    }
                                  } catch (e) {
                                    if (mounted) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        SnackBar(content: Text('$e')),
                                      );
                                    }
                                  } finally {
                                    if (mounted) {
                                      setState(() => _aiTesting = false);
                                    }
                                  }
                                },
                          icon: const Icon(Icons.check_circle_outline_rounded,
                              size: 18),
                          label: Text(_aiTesting ? 'Testing...' : 'Save & Test'),
                        ),
                      ),
                      if (_aiHasKey) ...[
                        const SizedBox(width: 8),
                        OutlinedButton(
                          onPressed: () async {
                            await ref.read(aiServiceProvider).clearApiKey();
                            if (mounted) {
                              setState(() => _aiHasKey = false);
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                    content: Text('AI API key removed')),
                              );
                            }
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
          const SizedBox(height: 16),
          _SectionTitle('Home Screen Sections'),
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
          const SizedBox(height: 16),
          _SectionTitle('Privacy & Security'),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  secondary: const Icon(Icons.lock_outline_rounded),
                  title: const Text('App Lock'),
                  subtitle: const Text('Require PIN or biometric on launch'),
                  value: prefs.appLockEnabled,
                  onChanged: (v) async {
                    if (v) {
                      final pinSet = await _promptSetPin(context);
                      if (!pinSet) return;
                    }
                    await prefs.setAppLockEnabled(v);
                    setState(() {});
                  },
                ),
                if (prefs.appLockEnabled)
                  SwitchListTile(
                    secondary: const Icon(Icons.fingerprint_rounded),
                    title: const Text('Biometric Unlock'),
                    value: prefs.biometricEnabled,
                    onChanged: (v) async {
                      await prefs.setBiometricEnabled(v);
                      setState(() {});
                    },
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _SectionTitle('Data Management & Backups'),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.import_export_rounded),
                  title: const Text('Data Management (Import & Export A–Z)'),
                  subtitle: const Text('JSON, CSV, ICS, VCF, Markdown & Text'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                        builder: (_) => const DataManagementScreen()),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.backup_rounded),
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
                      : const Icon(Icons.chevron_right_rounded),
                  onTap: _busyBackup ? null : () => _createBackup(context),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.restore_rounded),
                  title: const Text('Restore from ZIP Backup'),
                  subtitle: const Text('Validates archive before restoring'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: _busyBackup ? null : () => _restoreBackup(context),
                ),
              ],
            ),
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
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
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
