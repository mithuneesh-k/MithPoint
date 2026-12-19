import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/core_providers.dart';
import '../../../core/providers/module_providers.dart';
import '../../../core/services/notification_service.dart';
import '../../../core/services/timezone_service.dart';
import '../../calendar/presentation/calendar_screen.dart';
import '../../data_management/presentation/data_management_screen.dart';
import '../../finance/presentation/finance_management_sheets.dart';
import '../../habits/presentation/habits_screen.dart';
import '../../lifestyle/presentation/clothing_sheets.dart';
import '../../lifestyle/presentation/food_sheets.dart';
import '../../more/presentation/settings_screen.dart';
import '../../people/presentation/people_screen.dart';

class ManageScreen extends ConsumerWidget {
  const ManageScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Manage & Libraries')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          _SectionLabel('Finance', tt, cs),
          Card(
            child: Column(
              children: [
                _ManageTile(
                  icon: Icons.account_balance_wallet_outlined,
                  title: 'Accounts',
                  subtitle: 'Create, edit, archive & check balances',
                  onTap: () => _openSheet(context, const AccountsManagerSheet()),
                ),
                const Divider(height: 1),
                _ManageTile(
                  icon: Icons.category_outlined,
                  title: 'Categories & Subcategories',
                  subtitle: 'Income & expense icons, colors, hide & reorder',
                  onTap: () =>
                      _openSheet(context, const CategoriesManagerSheet()),
                ),
                const Divider(height: 1),
                _ManageTile(
                  icon: Icons.pie_chart_outline_rounded,
                  title: 'Budgets',
                  subtitle: 'Monthly & category spending limits',
                  onTap: () => _openSheet(context, const BudgetsManagerSheet()),
                ),
                const Divider(height: 1),
                _ManageTile(
                  icon: Icons.savings_outlined,
                  title: 'Savings Goals',
                  subtitle: 'Track target amounts & contributions',
                  onTap: () => _openSheet(context, const GoalsManagerSheet()),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _SectionLabel('Habits', tt, cs),
          Card(
            child: Column(
              children: [
                _ManageTile(
                  icon: Icons.check_circle_outline_rounded,
                  title: 'Habits, Schedules & Reminders',
                  subtitle: 'Add, edit, archive binary & measurable habits',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const HabitsScreen()),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _SectionLabel('Daily Essentials', tt, cs),
          Card(
            child: Column(
              children: [
                _ManageTile(
                  icon: Icons.restaurant_outlined,
                  title: 'Food Preset Library',
                  subtitle: 'Breakfast, lunch, dinner & snack presets',
                  onTap: () => _openPage(
                      context, 'Food Preset Library', const FoodLibrarySheet()),
                ),
                const Divider(height: 1),
                _ManageTile(
                  icon: Icons.checkroom_outlined,
                  title: 'Clothing Collections',
                  subtitle: 'Manage Tops & Bottoms wardrobe items',
                  onTap: () => _openPage(context, 'Clothing Collections',
                      const ClothingLibrarySheet()),
                ),
                const Divider(height: 1),
                _ManageTile(
                  icon: Icons.water_drop_outlined,
                  title: 'Water Target & Serving Sizes',
                  subtitle: 'Configure daily ml goal & quick-add buttons',
                  onTap: () => _configureWater(context, ref),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _SectionLabel('People', tt, cs),
          Card(
            child: Column(
              children: [
                _ManageTile(
                  icon: Icons.people_outline_rounded,
                  title: 'Contacts, Tags & Relationships',
                  subtitle: 'Personal CRM, VCF import & Google Contacts sync',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const PeopleScreen()),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _SectionLabel('General', tt, cs),
          Card(
            child: Column(
              children: [
                _ManageTile(
                  icon: Icons.tune_rounded,
                  title: 'Appearance, Timezone & Backups',
                  subtitle: 'Theme, journal auto-activity, app lock & JSON backup',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const SettingsScreen()),
                  ),
                ),
                const Divider(height: 1),
                _ManageTile(
                  icon: Icons.import_export_rounded,
                  title: 'Data Management (Import & Export)',
                  subtitle: 'Import & export A–Z data in JSON, CSV, ICS, VCF, MD & TXT',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                        builder: (_) => const DataManagementScreen()),
                  ),
                ),
                const Divider(height: 1),
                _ManageTile(
                  icon: Icons.event_outlined,
                  title: 'Google Calendar Integration',
                  subtitle: 'OAuth connection & agenda sync',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const CalendarScreen()),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _openSheet(BuildContext context, Widget sheet) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => sheet,
    );
  }

  void _openPage(BuildContext context, String title, Widget child) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(title: Text(title)),
          body: child,
        ),
      ),
    );
  }

  Future<void> _configureWater(BuildContext context, WidgetRef ref) async {
    final prefs = ref.read(preferencesServiceProvider);
    final habitsRepo = ref.read(habitsRepositoryProvider);
    final waterStatus = await habitsRepo
        .getWaterStatus(TimezoneService.instance.todayKey());
    if (!context.mounted) return;

    final targetCtrl =
        TextEditingController(text: '${waterStatus.targetMl}');
    final servingsCtrl = TextEditingController(
      text: prefs.waterServingSizes.join(', '),
    );
    final selectedHours = Set<int>.from(prefs.waterReminderHours);

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Water Target & Notifications'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: targetCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Daily Target (ml)',
                    hintText: 'e.g. 3000',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: servingsCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Quick-Add Serving Sizes (ml)',
                    hintText: 'e.g. 250, 500, 750',
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Custom Water Reminder Times',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [8, 10, 12, 14, 16, 18, 20, 22].map((h) {
                    final label = h > 12
                        ? '${h - 12} PM'
                        : h == 12
                            ? '12 PM'
                            : '$h AM';
                    return FilterChip(
                      label: Text(label, style: const TextStyle(fontSize: 11.5)),
                      selected: selectedHours.contains(h),
                      onSelected: (v) => setState(() {
                        if (v) {
                          selectedHours.add(h);
                        } else {
                          selectedHours.remove(h);
                        }
                      }),
                    );
                  }).toList(),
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
                final target = int.tryParse(targetCtrl.text.trim());
                if (target != null && target >= 250) {
                  await habitsRepo.setWaterTarget(target);
                }
                final servings = servingsCtrl.text
                    .split(',')
                    .map((s) => int.tryParse(s.trim()))
                    .whereType<int>()
                    .where((v) => v > 0)
                    .toList();
                if (servings.isNotEmpty) {
                  await prefs.setWaterServingSizes(servings);
                }
                final hoursList = selectedHours.toList()..sort();
                await prefs.setWaterReminderHours(hoursList);
                if (hoursList.isEmpty) {
                  await NotificationService.instance.cancelWaterReminders();
                } else {
                  await NotificationService.instance
                      .scheduleWaterReminders(hours: hoursList);
                }
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text, this.tt, this.cs);
  final String text;
  final TextTheme tt;
  final ColorScheme cs;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 6),
      child: Text(
        text,
        style: tt.titleSmall?.copyWith(
          color: cs.primary,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _ManageTile extends StatelessWidget {
  const _ManageTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ListTile(
      leading: CircleAvatar(
        radius: 18,
        backgroundColor: cs.primaryContainer.withValues(alpha: 0.7),
        child: Icon(icon, size: 18, color: cs.primary),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(subtitle, style: const TextStyle(fontSize: 12)),
      trailing: const Icon(Icons.chevron_right_rounded, size: 20),
      onTap: onTap,
    );
  }
}
