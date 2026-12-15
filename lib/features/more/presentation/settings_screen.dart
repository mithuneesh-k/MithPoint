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
                          prefs.disabledJournalModules;
                    },
                  ),
              ],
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
          _SectionTitle('Backup & Restore (Offline ZIP)'),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.backup_rounded),
                  title: const Text('Create Backup'),
                  subtitle: Text(
                    prefs.lastBackupStatus != null
                        ? '${prefs.lastBackupStatus} (${prefs.lastBackupAt?.split('T').first ?? ''})'
                        : 'No backup created yet',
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
                ListTile(
                  leading: const Icon(Icons.restore_rounded),
                  title: const Text('Restore from Backup'),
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
