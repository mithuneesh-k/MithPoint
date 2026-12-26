import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/core_providers.dart';
import '../../../core/providers/module_providers.dart';

class NavigationStudioPage extends ConsumerWidget {
  const NavigationStudioPage({super.key});

  static const _topShortcutOptions = <(String id, String label, IconData icon)>[
    ('search', 'Global Search', LucideIcons.search),
    ('quick_capture', 'Quick Capture', LucideIcons.zap),
    ('people', 'People CRM', LucideIcons.users),
    ('calendar', 'Calendar', LucideIcons.calendar_days),
    ('ai', 'AI Assistant', LucideIcons.sparkles),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final registry = ref.watch(moduleRegistryProvider);
    final prefs = ref.watch(preferencesServiceProvider);
    final disabled = ref.watch(disabledModuleIdsProvider);
    final tabOrder = ref.watch(navTabOrderProvider);
    final topShortcuts = ref.watch(topBarShortcutsProvider);
    final customLabels = ref.watch(customModuleLabelsProvider);
    final defaultLanding = ref.watch(defaultLandingModuleProvider);
    final labelMode = ref.watch(navLabelModeProvider);
    final floating = ref.watch(navBarFloatingProvider);

    final allModules = registry.allModules;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Navigation Studio'),
        actions: [
          TextButton(
            onPressed: () async {
              await prefs.setNavTabOrder(
                  const ['home', 'finance', 'habits', 'journal']);
              await prefs.setTopBarShortcuts(
                  const ['search', 'quick_capture', 'people', 'calendar', 'ai']);
              await prefs.setDisabledModuleIds(const {'fitness'});
              await prefs.setCustomModuleLabels(const {});
              await prefs.setDefaultLandingModule('home');
              ref.read(navTabOrderProvider.notifier).state =
                  prefs.navTabOrder;
              ref.read(topBarShortcutsProvider.notifier).state =
                  prefs.topBarShortcuts;
              ref.read(disabledModuleIdsProvider.notifier).state =
                  prefs.disabledModuleIds;
              ref.read(customModuleLabelsProvider.notifier).state =
                  prefs.customModuleLabels;
              ref.read(defaultLandingModuleProvider.notifier).state =
                  prefs.defaultLandingModule;
            },
            child: const Text('Reset'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
        children: [
          const Text(
            'Live Bottom Bar Preview',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
          ),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  for (final id in tabOrder)
                    if (!disabled.contains(id) && registry.getModule(id) != null)
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(registry.getModule(id)!.selectedIcon),
                          if (labelMode != 'hide')
                            Text(
                              customLabels[id] ?? registry.getModule(id)!.name,
                              style: const TextStyle(fontSize: 11),
                            ),
                        ],
                      ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Appearance & Behavior',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
          ),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  title: const Text('Floating Pill Navigation Bar'),
                  value: floating,
                  onChanged: (v) async {
                    await prefs.setNavBarFloating(v);
                    ref.read(navBarFloatingProvider.notifier).state = v;
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  title: const Text('Navigation Label Mode'),
                  trailing: DropdownButton<String>(
                    value: labelMode,
                    items: const [
                      DropdownMenuItem(value: 'always', child: Text('Always')),
                      DropdownMenuItem(
                          value: 'selected', child: Text('Selected only')),
                      DropdownMenuItem(value: 'hide', child: Text('Icon only')),
                    ],
                    onChanged: (v) async {
                      if (v == null) return;
                      await prefs.setNavLabelMode(v);
                      ref.read(navLabelModeProvider.notifier).state = v;
                    },
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  title: const Text('Default Landing Module'),
                  trailing: DropdownButton<String>(
                    value: registry.getModule(defaultLanding) != null
                        ? defaultLanding
                        : 'home',
                    items: allModules
                        .where((m) => !disabled.contains(m.id))
                        .map((m) => DropdownMenuItem(
                              value: m.id,
                              child: Text(customLabels[m.id] ?? m.name),
                            ))
                        .toList(),
                    onChanged: (v) async {
                      if (v == null) return;
                      await prefs.setDefaultLandingModule(v);
                      ref.read(defaultLandingModuleProvider.notifier).state = v;
                    },
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Registered Modules & Bottom Bar',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
          ),
          const SizedBox(height: 6),
          Card(
            child: Column(
              children: [
                for (final m in allModules) ...[
                  SwitchListTile(
                    secondary: Icon(m.icon),
                    title: Text(
                      '${customLabels[m.id] ?? m.name}'
                      '${m.isExtension ? ' (Extension)' : ''}',
                    ),
                    subtitle: Text(m.description),
                    value: !disabled.contains(m.id),
                    onChanged: m.id == 'home'
                        ? null
                        : (enabled) async {
                            final next = Set<String>.from(disabled);
                            if (enabled) {
                              next.remove(m.id);
                            } else {
                              next.add(m.id);
                            }
                            await prefs.setDisabledModuleIds(next);
                            ref.read(disabledModuleIdsProvider.notifier).state =
                                next;
                          },
                  ),
                  if (!disabled.contains(m.id) && m.supportsBottomNav)
                    Padding(
                      padding: const EdgeInsets.only(
                          left: 72, right: 16, bottom: 8),
                      child: Row(
                        children: [
                          FilterChip(
                            label: const Text('In Bottom Bar'),
                            selected: tabOrder.contains(m.id),
                            onSelected: (inBar) async {
                              final next = List<String>.from(tabOrder);
                              if (inBar) {
                                if (!next.contains(m.id)) next.add(m.id);
                              } else if (next.length > 2) {
                                next.remove(m.id);
                              }
                              await prefs.setNavTabOrder(next);
                              ref.read(navTabOrderProvider.notifier).state =
                                  next;
                            },
                          ),
                          const SizedBox(width: 8),
                          TextButton(
                            onPressed: () => _renameLabelDialog(
                              context,
                              ref,
                              m.id,
                              customLabels[m.id] ?? m.name,
                            ),
                            child: const Text('Rename'),
                          ),
                        ],
                      ),
                    ),
                  const Divider(height: 1),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Top AppBar Shortcuts',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
          ),
          const SizedBox(height: 6),
          Card(
            child: Column(
              children: [
                for (final s in _topShortcutOptions)
                  CheckboxListTile(
                    secondary: Icon(s.$3),
                    title: Text(s.$2),
                    value: topShortcuts.contains(s.$1),
                    onChanged: (v) async {
                      final next = List<String>.from(topShortcuts);
                      if (v == true) {
                        if (!next.contains(s.$1)) next.add(s.$1);
                      } else {
                        next.remove(s.$1);
                      }
                      await prefs.setTopBarShortcuts(next);
                      ref.read(topBarShortcutsProvider.notifier).state = next;
                    },
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _renameLabelDialog(
    BuildContext context,
    WidgetRef ref,
    String moduleId,
    String currentLabel,
  ) async {
    final ctrl = TextEditingController(text: currentLabel);
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rename Navigation Label'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Display Label'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              final next = Map<String, String>.from(
                  ref.read(customModuleLabelsProvider));
              final val = ctrl.text.trim();
              if (val.isEmpty) {
                next.remove(moduleId);
              } else {
                next[moduleId] = val;
              }
              await ref
                  .read(preferencesServiceProvider)
                  .setCustomModuleLabels(next);
              ref.read(customModuleLabelsProvider.notifier).state = next;
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    ctrl.dispose();
  }
}
